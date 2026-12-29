import SwiftUI

/// A saved review: how it stands now, the write-up with the figures behind each part, and what
/// happened once the points are in. The figures are the server's.
struct TeamReviewBody: View {
    let status: ReviewStatus
    let review: TeamReview

    var body: some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
            standing
            if let text = review.narration {
                VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                    Text(text.headline)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(ToolkitColor.primaryText)
                        .accessibilityAddTraits(.isHeader)
                    ReviewText(text.summary)
                    if let outlook = review.findings?.outlook {
                        EliteNote(text: Self.outlook(outlook, gw: review.gameweek))
                    }
                }
            }
            if let recap = status.recap { recapCard(recap) }
            captain
            lineup
            transfers
            hold
            limits
        }
    }

    private var standing: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let state = status.state {
                Label(state.label, systemImage: Self.symbol(state.tone))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(state.tone == .ok ? ToolkitColor.positive : state.tone == .warn ? ToolkitColor.warning : ToolkitColor.secondaryText)
            }
            EliteNote(text: "\(review.draftName) · GW\(review.gameweek) · reviewed \(Format.ago(review.createdAt))")
            ForEach(status.changes, id: \.self) { ReviewBullet($0.detail) }
        }
    }

    private static func symbol(_ tone: ReviewState.Tone) -> String {
        switch tone {
        case .ok: "checkmark.circle"
        case .warn: "exclamationmark.triangle"
        case .info: "clock"
        }
    }

    nonisolated static func outlook(_ o: ReviewFindings.Outlook, gw: Int) -> String {
        let best = String(format: "%.1f", o.expectedBest)
        guard o.expectedBest != o.expectedCurrent else { return "Expected GW\(gw) points: \(best)." }
        return "Expected GW\(gw) points: \(best) with the best eleven and captain, \(String(format: "%.1f", o.expectedCurrent)) as set."
    }

    private func names(_ ids: [Int]) -> String { ids.map(status.name).joined(separator: ", ") }

    // MARK: Parts

    private var captain: some View {
        ReviewCard(title: "Captain and vice") {
            if let text = review.narration { ReviewText(text.captaincy) }
            if let c = review.findings?.captaincy {
                ForEach(c.ranking.prefix(5)) { row in
                    let role = row.id == c.currentCaptain ? "captain now" : row.id == c.currentVice ? "vice now" : nil
                    let haul = row.haul.map { "\(Int(($0 * 100).rounded()))% chance of 10+" }
                    ReviewFigure(title: status.name(row.id), detail: [role, haul].compactMap { $0 }.joined(separator: " · "),
                                 value: "\(String(format: "%.1f", row.mean)) pts")
                }
            }
        }
    }

    private var lineup: some View {
        ReviewCard(title: "Lineup and bench") {
            if let text = review.narration { ReviewText(text.lineup) }
            if let l = review.findings?.lineup {
                ReviewFact("Best eleven\(l.bestFormation.isEmpty ? "" : " (\(l.bestFormation))")", names(l.bestXi))
                if !l.ins.isEmpty {
                    ReviewFact("Change", "\(names(l.ins)) in for \(names(l.outs)), +\(String(format: "%.1f", l.gain)) expected")
                }
                if !l.benchOrder.isEmpty { ReviewFact("Bench order", names(l.benchOrder)) }
            }
            ForEach(review.findings?.availability ?? [], id: \.self) { a in
                let chance = a.chance.map { "\(Int($0.rounded()))% chance of playing" }
                ReviewFact("\(status.name(a.playerId)) (\(a.starter ? "starter" : "bench"))",
                           [chance, a.news].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". "))
            }
        }
    }

    private var transfers: some View {
        ReviewCard(title: "Transfers worth a look") {
            if let text = review.narration { ReviewText(text.transfers) }
            if let t = review.findings?.transfers {
                if t.options.isEmpty { ReviewText("No single move beat keeping the player within budget.") }
                ForEach(t.options, id: \.self) { o in
                    let span: String? = o.gainHorizon == nil ? nil : "over the coming gameweeks"
                    let bank: String? = o.bankAfter.map { "\(Format.price($0)) left" }
                    ReviewFigure(title: "\(status.name(o.out)) to \(status.name(o.in))",
                                 detail: [span, bank].compactMap { $0 }.joined(separator: " · "),
                                 value: "\(LeagueLeverageSection.signed(o.gainHorizon ?? o.gainGw)) pts")
                }
                EliteNote(text: "\(t.freeTransfers.map { "\($0) free transfer\($0 == 1 ? "" : "s")" } ?? "Free transfers unknown"); each extra costs \(t.hitPoints) points. \(t.searchNote)")
            }
        }
    }

    @ViewBuilder
    private var hold: some View {
        if let text = review.narration {
            ReviewCard(title: "The case for doing nothing") {
                ReviewText(text.holdCase)
                if !text.watch.isEmpty {
                    Text("What would change the call").font(.subheadline.weight(.semibold)).foregroundStyle(ToolkitColor.primaryText)
                    ForEach(text.watch, id: \.self) { ReviewBullet($0) }
                }
            }
        }
    }

    @ViewBuilder
    private var limits: some View {
        let lines = (review.narration?.caveats ?? []) + (review.findings?.limitations ?? [])
        if !lines.isEmpty || !review.unverifiedNumbers.isEmpty {
            ReviewCard(title: "Assumptions and limits") {
                ForEach(Array(lines.enumerated()), id: \.offset) { ReviewBullet($0.element) }
                if !review.unverifiedNumbers.isEmpty {
                    InlineNotice(text: "Some figures in the write-up couldn't be matched to the evidence (\(review.unverifiedNumbers.joined(separator: ", "))). Trust the figures listed under each part.")
                }
            }
        }
    }

    private func recapCard(_ recap: ReviewRecap) -> some View {
        ReviewCard(title: "What happened in GW\(recap.gameweek)\(recap.isFinal ? "" : " (provisional)")") {
            ReviewFigure(title: "As you set it", detail: "", value: recap.asSet.map { "\(LeagueLeverageSection.plain($0)) pts" } ?? "–")
            if let points = recap.asRecommended {
                ReviewFigure(title: "With the review's eleven and captain", detail: "", value: "\(LeagueLeverageSection.plain(points)) pts")
            }
            ForEach(status.recapLines ?? [], id: \.self) { ReviewBullet($0) }
            if !recap.pending.isEmpty { EliteNote(text: "No points yet for \(names(recap.pending)).") }
            ForEach(recap.notes, id: \.self) { EliteNote(text: $0) }
        }
    }
}

/// One question about a plan: the answer, and the rows it was worked out from.
struct AskCard: View {
    let ask: ReviewAsk

    var body: some View {
        AnswerCard(question: ask.question, answer: ask.answer?.answer ?? "There's no answer to this one.",
                   caveats: ask.answer?.caveats ?? [], note: ask.taskText) {
            if let results = ask.results {
                ForEach(results.players.prefix(8)) { row in
                    ReviewFigure(title: row.name, detail: "\(row.team) · \(Format.price(row.price))", value: Self.points(row))
                }
                ForEach((results.options ?? []).prefix(8), id: \.self) { move in
                    ReviewFigure(title: "\(move.outName) to \(move.inName)",
                                 detail: move.bankAfter.map { "\(Format.price($0)) left" } ?? "",
                                 value: "\(LeagueLeverageSection.signed(move.gainHorizon ?? move.gainGw)) pts")
                }
            }
            EliteNote(text: "\(ask.draftName) · \(Format.ago(ask.createdAt))")
        }
    }

    /// "24.1 pts over 5 GWs", or the gameweek's alone.
    nonisolated static func points(_ row: ReviewAsk.Results.Row) -> String {
        if let mean = row.horizonMean, let weeks = row.horizonWeeks, weeks > 1 {
            return "\(String(format: "%.1f", mean)) pts over \(weeks) GWs"
        }
        return "\(String(format: "%.1f", row.gwMean)) pts"
    }
}

struct AnswerCard<Rows: View>: View {
    let question: String
    let answer: String
    let caveats: [String]
    var note: String?
    @ViewBuilder var rows: () -> Rows

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                Text(question)
                    .font(.headline)
                    .foregroundStyle(ToolkitColor.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                ReviewText(answer)
                if let note { EliteNote(text: note) }
                rows()
                ForEach(caveats, id: \.self) { ReviewBullet($0) }
            }
        }
    }
}

extension AnswerCard where Rows == EmptyView {
    init(question: String, answer: String, caveats: [String], note: String?) {
        self.init(question: question, answer: answer, caveats: caveats, note: note) { EmptyView() }
    }
}

// MARK: - Pieces

private struct ReviewCard<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            SectionLabel(text: title)
            ToolkitCard {
                VStack(alignment: .leading, spacing: ToolkitSpace.md) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

private struct ReviewText: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(ToolkitColor.primaryText)
            .fixedSize(horizontal: false, vertical: true)
            .textSelection(.enabled)
    }
}

private struct ReviewBullet: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ToolkitSpace.sm) {
            Text("•").accessibilityHidden(true)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote)
        .foregroundStyle(ToolkitColor.secondaryText)
    }
}

private struct ReviewFact: View {
    let title: String
    let detail: String
    init(_ title: String, _ detail: String) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(ToolkitColor.primaryText)
            if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(ToolkitColor.secondaryText) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

private struct ReviewFigure: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let detail: String
    let value: String

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                // "22.4 pts over 5 GWs" is wider than the card beside a name: it goes under it.
                VStack(alignment: .leading, spacing: 2) {
                    name
                    figure
                    details
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                NameFigureRow { name } details: { details } figure: { figure }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(ToolkitColor.primaryText)
    }

    @ViewBuilder
    private var details: some View {
        if !detail.isEmpty { FactLine(detail).font(.footnote).foregroundStyle(ToolkitColor.secondaryText) }
    }

    private var figure: some View {
        Text(value).font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(ToolkitColor.primaryText)
    }
}
