import SwiftUI

// What the games' screens share: Football Blackjack and Last Man Standing.

enum Game {
    case blackjack, lastManStanding

    var whyAccount: String {
        switch self {
        case .blackjack:
            "Football Blackjack uses your FPL Toolkit account, so your hands are the same here and on the website."
        case .lastManStanding:
            "Last Man Standing uses your FPL Toolkit account, so your picks are the same here and on the website."
        }
    }

    var title: String {
        switch self {
        case .blackjack: "Football Blackjack"
        case .lastManStanding: "Last Man Standing"
        }
    }

    /// Beside each rule; decorative.
    var symbol: String {
        switch self {
        case .blackjack: "suit.spade.fill"
        case .lastManStanding: "circle.fill"
        }
    }
}

/// A game's screen that couldn't load. No account is its own state, not an error to retry.
struct GameFailureView: View {
    let game: Game
    let error: APIError
    let retry: () -> Void

    var body: some View {
        if error.code == .signInRequired {
            GameSignInCard(game: game, onSignedIn: retry)
        } else {
            ResearchErrorView(copy: ErrorCopy(error), retry: retry)
        }
    }
}

/// Shown where an account is needed, with the way to one.
struct GameSignInCard: View {
    @Environment(AppModel.self) private var appModel
    let game: Game
    let onSignedIn: () -> Void
    @State private var signingIn = false

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                Text("Your leagues need an account")
                    .font(.headline)
                    .foregroundStyle(ToolkitColor.primaryText)
                Text(game.whyAccount)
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
struct GameNotice: View {
    @Environment(\.nameMask) private var mask
    let tone: GameTone
    let text: String

    var body: some View {
        Text(mask(text))
            .font(.footnote)
            .foregroundStyle(tone.foreground)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 13)
            .padding(.vertical, 11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(tone.fill, in: RoundedRectangle(cornerRadius: 11))
    }
}

struct GameMessageCard: View {
    @Environment(\.nameMask) private var mask
    let title: String
    var text: String?

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.xs) {
                Text(mask(title))
                    .font(.headline)
                    .foregroundStyle(ToolkitColor.primaryText)
                if let text { GameNote(text) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Quiet supporting text.
struct GameNote: View {
    @Environment(\.nameMask) private var mask
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(mask(text))
            .font(.subheadline)
            .foregroundStyle(ToolkitColor.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The rules as sentences, with anything the organiser added.
struct GameRulesList: View {
    let game: Game
    /// For a report: the league's id, or its name on an invite.
    let league: String
    let sentences: [String]
    var assisted: String?
    let description: String?
    let prizeNote: String?
    let prizeDisclaimer: String

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                ForEach(sentences, id: \.self) { sentence in
                    HStack(alignment: .firstTextBaseline, spacing: ToolkitSpace.sm) {
                        Image(systemName: game.symbol)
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
                GameReportButton(title: "Report this league", game: game, league: league)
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

/// A labelled text box in the app's style.
struct GameField: View {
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

/// How a line from the server reads at a glance; its words always say it too.
enum GameTone: String, FallbackDecodable {
    case good, warn, bad, info
    static let fallback = Self.info

    var foreground: Color {
        switch self {
        case .good: ToolkitColor.positive
        case .warn: ToolkitColor.warning
        case .bad: ToolkitColor.error
        case .info: ToolkitColor.information
        }
    }
    var fill: Color {
        switch self {
        case .good: ToolkitColor.positiveFill
        case .warn: ToolkitColor.warningFill
        case .bad: ToolkitColor.errorFill
        case .info: ToolkitColor.informationFill
        }
    }
}
