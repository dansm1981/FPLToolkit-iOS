import SwiftUI

/// A Blackjack screen that couldn't load. No account is its own state, not an error to retry.
struct BlackjackFailureView: View {
    let error: APIError
    let retry: () -> Void

    var body: some View {
        if error.code == .signInRequired {
            BlackjackSignInCard(onSignedIn: retry)
        } else {
            ResearchErrorView(copy: ErrorCopy(error), retry: retry)
        }
    }
}

/// Shown where an account is needed, with the way to one.
struct BlackjackSignInCard: View {
    @Environment(AppModel.self) private var appModel
    let onSignedIn: () -> Void
    @State private var signingIn = false

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                Text("Your leagues need an account")
                    .font(.headline)
                    .foregroundStyle(ToolkitColor.primaryText)
                Text("Football Blackjack uses your FPL Toolkit account, so your hands are the same here and on the website.")
                    .font(.subheadline)
                    .foregroundStyle(ToolkitColor.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if appModel.signInOptions != nil {
                    Button("Sign in") { signingIn = true }
                        .buttonStyle(ToolkitPrimaryButtonStyle())
                }
            }
        }
        .sheet(isPresented: $signingIn) { SignInView(onSignedIn: onSignedIn) }
    }
}

/// A line the server wants you to see, in its tone.
struct BlackjackNotice: View {
    let tone: Blackjack.Tone
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(tone.foreground)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tone.fill, in: RoundedRectangle(cornerRadius: 11))
    }
}

struct BlackjackMessageCard: View {
    let title: String
    var text: String?

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.xs) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(ToolkitColor.primaryText)
                if let text { BlackjackNote(text) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Quiet supporting text.
struct BlackjackNote: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(ToolkitColor.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The rules as sentences, with anything the organiser added.
struct BlackjackRulesList: View {
    let sentences: [String]
    let assisted: String?
    let description: String?
    let prizeNote: String?
    let prizeDisclaimer: String

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                ForEach(sentences, id: \.self) { sentence in
                    HStack(alignment: .firstTextBaseline, spacing: ToolkitSpace.sm) {
                        Image(systemName: "suit.spade.fill")
                            .font(.caption2)
                            .foregroundStyle(ToolkitColor.accent)
                            .accessibilityHidden(true)
                        line(sentence)
                    }
                }
                if let assisted { line(assisted) }
                if let description { line(description) }
                if let prizeNote {
                    line("Prize: \(prizeNote)")
                    Text(prizeDisclaimer)
                        .font(.footnote)
                        .foregroundStyle(ToolkitColor.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(ToolkitColor.primaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The four players of a hand before the season starts.
struct BlackjackPickLines: View {
    let picks: [Blackjack.Pick]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(picks) { pick in
                HStack(alignment: .firstTextBaseline, spacing: ToolkitSpace.sm) {
                    Text(pick.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ToolkitColor.primaryText)
                    Text(pick.team)
                        .font(.caption)
                        .foregroundStyle(ToolkitColor.secondaryText)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// A labelled text box in the app's style.
struct BlackjackField: View {
    let label: String
    var prompt = ""
    var axis: Axis = .horizontal
    @Binding var text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ToolkitColor.primaryText)
                .accessibilityHidden(true)
            TextField(prompt, text: $text, axis: axis)
                .font(.body)
                .foregroundStyle(ToolkitColor.primaryText)
                .padding(.horizontal, ToolkitSpace.md)
                .padding(.vertical, ToolkitSpace.sm)
                .frame(minHeight: 48)
                .background(ToolkitColor.raised, in: RoundedRectangle(cornerRadius: ToolkitRadius.pill))
                .overlay(RoundedRectangle(cornerRadius: ToolkitRadius.pill).strokeBorder(ToolkitColor.border))
                .accessibilityLabel(label)
        }
    }
}

extension String {
    /// Without spaces and line breaks at the ends.
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
