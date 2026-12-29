import SwiftUI

/// "Review my team" for one plan (the website's /review): a written review of the next deadline
/// over figures the server worked out, questions about the plan, and what happened afterwards.
/// Nothing is written until the manager has agreed to their plan being sent to the AI model.
struct TeamReviewView: View {
    let draftName: String
    @State private var model: ReviewModel
    @State private var question = ""
    @State private var followUp = ""
    @AppStorage(ReviewConsent.key) private var agreed = false

    init(draftId: String, draftName: String, session: DeviceSession) {
        self.draftName = draftName
        _model = State(initialValue: ReviewModel(draftId: draftId, repository: ReviewRepository(session: session)))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.xl) {
                if let status = model.status {
                    if let error = model.loadError { ErrorBanner(copy: error) }
                    if !agreed { consent }
                    reviewSection(status)
                    if agreed || !status.asks.isEmpty { askSection(status) }
                    if agreed { withdraw }
                } else if let error = model.loadError {
                    ErrorStateView(copy: error) { Task { await model.load() } }
                } else {
                    SkeletonCards(caption: "Loading your review…", count: 2)
                }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .scrollDismissesKeyboard(.interactively)
        .refreshable { await model.load() }
        .toolkitScreen()
        .navigationTitle("Review my team")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load() }
    }

    // MARK: Permission

    private var consent: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                Label(ReviewConsent.title, systemImage: "sparkles")
                    .font(.headline)
                    .foregroundStyle(ToolkitColor.primaryText)
                    .accessibilityAddTraits(.isHeader)
                Text(ReviewConsent.message)
                    .font(.subheadline)
                    .foregroundStyle(ToolkitColor.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                Link("Privacy policy", destination: URL(string: "https://www.fpltoolkit.co.uk/app/privacy")!)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ToolkitColor.link)
                    .frame(minHeight: 44)
                Button("Allow and continue") { agreed = true }
                    .buttonStyle(ToolkitPrimaryButtonStyle())
            }
        }
    }

    private var withdraw: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Written by Claude, made by Anthropic, from this plan and our forecasts. It can be wrong.")
                .fixedSize(horizontal: false, vertical: true)
            Button { agreed = false } label: {
                Text("Stop sending my plans").frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(ToolkitColor.link)
        }
        .font(.footnote)
        .foregroundStyle(ToolkitColor.secondaryText)
    }

    // MARK: Review

    @ViewBuilder
    private func reviewSection(_ status: ReviewStatus) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
            if agreed {
                VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                    Button {
                        Task { await model.runReview() }
                    } label: {
                        if model.work == .review {
                            HStack(spacing: ToolkitSpace.sm) {
                                ProgressView()
                                Text("Writing your review…")
                            }
                        } else {
                            Text(status.review == nil ? "Review \(draftName) for GW\(status.gameweek)" : "Review again")
                        }
                    }
                    .buttonStyle(ToolkitPrimaryButtonStyle())
                    .disabled(model.work != nil || status.allowance?.left == 0)
                    Text(Self.left(status.allowance, "review", gw: status.gameweek))
                        .font(.footnote)
                        .foregroundStyle(ToolkitColor.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.failedWork == .review, let error = model.workError { ErrorBanner(copy: error) }
                }
            }
            if let review = status.review {
                TeamReviewBody(status: status, review: review)
                followUps(status, review: review)
            } else {
                EliteNote(text: "No review yet for GW\(status.gameweek). It covers your captain, lineup and bench, the transfers worth a look, and the case for doing nothing.")
            }
        }
    }

    @ViewBuilder
    private func followUps(_ status: ReviewStatus, review: TeamReview) -> some View {
        let answered = status.followUps.filter { $0.answer != nil }
        if agreed || !answered.isEmpty {
            VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                SectionHeader(title: "Ask about this review")
                ForEach(answered) { item in
                    if let answer = item.answer {
                        AnswerCard(question: item.question, answer: answer.answer, caveats: answer.caveats,
                                   note: answer.needsNewAnalysis ? "A full answer needs a new review." : nil)
                    }
                }
                if agreed {
                    if status.followUpsLeft > 0 {
                        if let suggestions = status.suggestedQuestions, !suggestions.isEmpty {
                            FlowLayout(spacing: 8, lineSpacing: 8) {
                                ForEach(suggestions, id: \.self) { text in
                                    suggestion(text, busy: false) { Task { _ = await model.followUp(text) } }
                                }
                            }
                        }
                        QuestionField(prompt: "Ask about this review", text: $followUp, sending: model.work == .followUp,
                                      disabled: model.work != nil) {
                            let text = followUp
                            Task { if await model.followUp(text), followUp == text { followUp = "" } }
                        }
                    }
                    EliteNote(text: status.followUpsLeft > 0
                              ? "\(status.followUpsLeft) follow-up\(status.followUpsLeft == 1 ? "" : "s") left on this review."
                              : "This review's follow-ups are used.")
                    if model.failedWork == .followUp, let error = model.workError { ErrorBanner(copy: error) }
                }
            }
        }
    }

    // MARK: Ask

    private func askSection(_ status: ReviewStatus) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            SectionHeader(title: "Ask about your plan")
            if agreed {
                if status.askAllowance?.left != 0 {
                    FlowLayout(spacing: 8, lineSpacing: 8) {
                        ForEach(status.presets) { preset in
                            suggestion(preset.label, busy: model.work == .ask(preset: preset.key)) {
                                Task { await model.ask(preset) }
                            }
                        }
                    }
                    QuestionField(prompt: "Who's worth it under £6m?", text: $question, sending: model.work == .ask(preset: nil),
                                  disabled: model.work != nil) {
                        let text = question
                        Task { if await model.ask(text), question == text { question = "" } }
                    }
                }
                EliteNote(text: Self.left(status.askAllowance, "question", gw: status.gameweek))
                if case .some(.ask) = model.failedWork, let error = model.workError { ErrorBanner(copy: error) }
            }
            ForEach(status.asks) { AskCard(ask: $0) }
        }
    }

    private func suggestion(_ text: String, busy: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if busy { ProgressView() }
                Text(text)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(ToolkitColor.primaryText)
            .padding(.horizontal, ToolkitSpace.md)
            .padding(.vertical, ToolkitSpace.sm)
            .frame(minHeight: 44)
            .background(ToolkitColor.raised, in: RoundedRectangle(cornerRadius: ToolkitRadius.button))
        }
        .buttonStyle(.plain)
        .disabled(model.work != nil)
    }

    /// "1 free review left for GW18." The server counts them.
    nonisolated static func left(_ allowance: ReviewAllowance?, _ noun: String, gw: Int) -> String {
        guard let allowance else { return "Save this plan to start." }
        guard allowance.left > 0 else {
            return "This gameweek's free \(noun)\(allowance.limit == 1 ? " is" : "s are") used."
        }
        return "\(allowance.left) free \(noun)\(allowance.left == 1 ? "" : "s") left for GW\(gw)."
    }
}

/// A typed question with its send button.
private struct QuestionField: View {
    /// The server's limit.
    static let maxLength = 400
    let prompt: String
    @Binding var text: String
    let sending: Bool
    let disabled: Bool
    let send: () -> Void

    var body: some View {
        HStack(alignment: .bottom, spacing: ToolkitSpace.sm) {
            TextField(prompt, text: $text, axis: .vertical)
                .lineLimit(1...5)
                .padding(ToolkitSpace.md)
                .background(ToolkitColor.surface, in: RoundedRectangle(cornerRadius: ToolkitRadius.button))
                .overlay(RoundedRectangle(cornerRadius: ToolkitRadius.button).strokeBorder(ToolkitColor.border))
                .onChange(of: text) { _, new in
                    if new.count > Self.maxLength { text = String(new.prefix(Self.maxLength)) }
                }
            Button(action: send) {
                Group {
                    if sending { ProgressView() } else { Image(systemName: "arrow.up.circle.fill").font(.title) }
                }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(ToolkitColor.accent)
            .disabled(disabled || text.trimmingCharacters(in: .whitespacesAndNewlines).count < 3)
            .accessibilityLabel(sending ? "Writing the answer" : "Send question")
        }
    }
}
