import SwiftUI

// Names and notes in the games are written by other people, so they can be reported, and a person's
// name blocked (App Review 1.2). The server refuses the worst words; organisers remove members.

/// Names this iPhone has blocked, league by league: two leagues can each have a Sam.
@MainActor
@Observable
final class BlockedNames {
    private(set) var byLeague: [String: Set<String>]
    private let defaults: UserDefaults
    private static let key = "games.blockedNames"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        byLeague = defaults.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([String: Set<String>].self, from: $0) } ?? [:]
    }

    func names(in league: String) -> Set<String> { byLeague[league] ?? [] }

    func set(_ name: String, in league: String, blocked: Bool) {
        var names = names(in: league)
        if blocked { names.insert(name) } else { names.remove(name) }
        byLeague[league] = names.isEmpty ? nil : names
        defaults.set(try? JSONEncoder().encode(byLeague), forKey: Self.key)
    }

    func reset() {
        byLeague = [:]
        defaults.removeObject(forKey: Self.key)
    }
}

/// Blocked names in this league, for any text that might carry one.
struct NameMask: Equatable {
    static let replacement = "Blocked player"
    var names: Set<String> = []

    func callAsFunction(_ text: String) -> String {
        // The longest first, so "Sam B" isn't left as "Blocked player B".
        names.sorted { $0.count > $1.count }.reduce(text) { text, name in
            let whole = "(?<![\\p{L}\\p{N}])\(NSRegularExpression.escapedPattern(for: name))(?![\\p{L}\\p{N}])"
            return text.replacingOccurrences(of: whole, with: Self.replacement, options: .regularExpression)
        }
    }
}

extension EnvironmentValues {
    @Entry var nameMask = NameMask()
}

/// Opens an email to us about something someone wrote. Without a mail app, shows the address.
struct GameReportButton: View {
    nonisolated static let address = "info@fpltoolkit.co.uk"

    @Environment(\.openURL) private var openURL
    let title: String
    let game: Game
    /// The league's id, or its name on an invite.
    let league: String
    var name: String?
    @State private var noMail = false

    var body: some View {
        Button {
            guard let url else { return }
            openURL(url) { opened in noMail = !opened }
        } label: {
            Label(title, systemImage: "flag")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ToolkitColor.link)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Writes an email to FPL Toolkit")
        .alert("Email us to report this", isPresented: $noMail) {
            Button("OK") {}
        } message: {
            Text("Write to \(Self.address) with the league's name and what's wrong.")
        }
    }

    private var url: URL? { Self.url(game: game, league: league, name: name) }

    nonisolated static func url(game: Game, league: String, name: String?) -> URL? {
        var parts = URLComponents()
        parts.scheme = "mailto"
        parts.path = address
        let about = name.map { "Name: \($0)\n" } ?? ""
        parts.queryItems = [
            URLQueryItem(name: "subject", value: "Report: \(game.title)"),
            URLQueryItem(name: "body", value: "League: \(league)\n\(about)\nWhat's wrong:\n"),
        ]
        return parts.url
    }
}

/// Under someone else's row, once it's open.
struct GamePersonActions: View {
    @Environment(AppModel.self) private var appModel
    let game: Game
    let leagueId: String
    let name: String

    var body: some View {
        let blocked = appModel.blockedNames.names(in: leagueId).contains(name)
        FlowLayout(spacing: ToolkitSpace.lg) {
            GameReportButton(title: "Report name", game: game, league: leagueId, name: name)
            Button {
                appModel.blockedNames.set(name, in: leagueId, blocked: !blocked)
            } label: {
                Label(blocked ? "Unblock name" : "Block name", systemImage: blocked ? "eye" : "eye.slash")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ToolkitColor.link)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(blocked ? "Shows this name again" : "Hides this name on this iPhone")
        }
    }
}
