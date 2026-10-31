import SwiftUI

/// The website's /team-news as data (happy-backend-pal#97, its docs/mobile-team-news-api.md): what
/// the press conferences said, club by club, beside FPL's own flags, and what each claim did to the
/// projections. Every word is the server's. (#95's first shape used the website's snake_case keys;
/// #97 renamed them on 14 Oct and the app kept decoding the old ones, so the screen failed with
/// "We couldn't read the response" until 31 Oct.)
struct TeamNewsPage: Decodable, Sendable {
    struct Claim: Decodable, Sendable, Hashable, Identifiable {
        let id: String
        /// out, doubt, fit, training, rested, suspended or departed.
        let claim: String
        /// stated (the report said it) or implied (the reader inferred it; the rules act gently).
        let basis: String?
        let label: String
        /// bad, warn, good or default.
        let tone: String
        let quote: String?
        let sourceName: String?
        let sourceUrl: String?
        let observedAt: String
        let effect: String
    }
    struct Player: Decodable, Sendable, Hashable, Identifiable {
        let playerId: Int
        let webName: String
        /// 1 to 4: GK, DEF, MID, FWD.
        let position: Int?
        /// Tenths of £m, as FPL stores it.
        let nowCost: Int?
        /// Overall ownership, %.
        let ownedPct: Double?
        /// FPL's own flag: a, d, i, s or u.
        let fplStatus: String?
        let fplChance: Int?
        let fplNews: String?
        let fplEffect: String
        /// Newest first; empty for a player FPL flags that no report mentioned.
        let claims: [Claim]
        var id: Int { playerId }
    }
    struct Club: Decodable, Sendable, Hashable, Identifiable {
        let clubId: Int
        let name: String
        let shortName: String
        /// Players a report mentioned this week, and players FPL flags that no report did.
        let reported: Int
        let flagged: Int
        let players: [Player]
        var id: Int { clubId }
    }
    struct Counts: Decodable, Sendable, Hashable {
        let claims: Int
        let reported: Int
        let flagged: Int
        let clubs: Int
    }
    struct Source: Decodable, Sendable, Hashable {
        let name: String
        let articles: Int
        let claims: Int
    }
    let gameweek: Int?
    let deadline: String?
    /// When the reader last read an article; null when nothing was read this week.
    let readAt: String?
    let counts: Counts
    let sources: [Source]
    let clubs: [Club]
}

struct TeamNewsView: View {
    @State private var page: TeamNewsPage?
    @State private var failed: ErrorCopy?
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                if let page {
                    content(page)
                } else if let failed {
                    ErrorStateView(copy: failed) { Task { await load() } }
                } else {
                    SkeletonCards(caption: "Reading the team news…")
                }
            }
            .padding(.horizontal, 18)
            .padding(.bottom, ToolkitSpace.section)
        }
        .refreshable { await load() }
        .task { if page == nil { await load() } }
        .toolkitScreen()
        .navigationTitle("Team news")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func load() async {
        do {
            page = try await APIClient.configured.get("team-news", as: TeamNewsPage.self).envelope.data
            failed = nil
        } catch let error as APIError {
            if page == nil { failed = ErrorCopy(error) }
        } catch {}
    }

    @ViewBuilder private func content(_ p: TeamNewsPage) -> some View {
        Text(TeamNewsText.summary(p))
            .font(.subheadline)
            .foregroundStyle(ToolkitColor.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
        if p.counts.claims == 0 {
            Text("Press conferences are read on Thursday and Friday afternoons before each deadline. FPL's own flags are below until then.")
                .font(.subheadline)
                .foregroundStyle(ToolkitColor.primaryText)
                .fixedSize(horizontal: false, vertical: true)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(ToolkitColor.informationFill, in: RoundedRectangle(cornerRadius: ToolkitRadius.card))
        }
        ForEach(p.clubs) { club in
            SectionHeader(title: club.name)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(club.players.enumerated()), id: \.element.id) { index, player in
                    if index > 0 { Divider().overlay(ToolkitColor.border) }
                    playerRow(player)
                }
            }
            .padding(.horizontal, 15)
            .background(ToolkitColor.surface, in: RoundedRectangle(cornerRadius: ToolkitRadius.card))
        }
        if let sources = TeamNewsText.sources(p) {
            Text(sources)
                .font(.footnote)
                .foregroundStyle(ToolkitColor.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func playerRow(_ player: TeamNewsPage.Player) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(player.webName)
                .font(.headline)
                .foregroundStyle(ToolkitColor.primaryText)
            let line = TeamNewsText.playerLine(player)
            if !line.isEmpty {
                Text(line)
                    .font(.footnote)
                    .foregroundStyle(ToolkitColor.secondaryText)
            }
            ForEach(player.claims) { claim in
                VStack(alignment: .leading, spacing: 3) {
                    Tag(text: claim.label, foreground: TeamNewsText.colour(claim.tone), fill: TeamNewsText.fill(claim.tone))
                    if let quote = claim.quote {
                        Text("“\(quote)”")
                            .font(.subheadline)
                            .foregroundStyle(ToolkitColor.primaryText)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text([claim.sourceName, TeamNewsText.when(claim.observedAt), claim.basis == "implied" ? "implied by the report" : nil]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(ToolkitColor.secondaryText)
                    Text(claim.effect)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ToolkitColor.primaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    if let url = claim.sourceUrl.flatMap(URL.init(string:)) {
                        Button("Read the report") { openURL(url) }
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(ToolkitColor.link)
                            .frame(minHeight: 44, alignment: .leading)
                    }
                }
            }
            if let news = player.fplNews, !news.isEmpty {
                Text("FPL: \(news)")
                    .font(.footnote)
                    .foregroundStyle(ToolkitColor.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if player.claims.isEmpty {
                Text(player.fplEffect)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ToolkitColor.primaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

enum TeamNewsText {
    /// "9 Oct, 14:32" from the database's timestamp (with or without fractional seconds).
    static func when(_ iso: String) -> String {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        let trimmed = iso.replacingOccurrences(of: #"\.(\d{3})\d+"#, with: ".$1", options: .regularExpression)
        guard let date = f.date(from: trimmed) ?? plain.date(from: iso) else { return iso }
        return date.formatted(.dateTime.day().month(.abbreviated).hour().minute())
    }

    /// "GW6 · 14 claims about 11 players · 23 flagged by FPL"
    static func summary(_ p: TeamNewsPage) -> String {
        var parts: [String] = []
        if let gw = p.gameweek { parts.append("GW\(gw)") }
        let c = p.counts
        parts.append("\(c.claims) \(c.claims == 1 ? "claim" : "claims") about \(c.reported) \(c.reported == 1 ? "player" : "players")")
        parts.append("\(c.flagged) flagged by FPL")
        return parts.joined(separator: " · ")
    }

    /// "MID · £9.5m · 7.1% owned" under a player's name; the price is exact (tenths of £m).
    static func playerLine(_ p: TeamNewsPage.Player) -> String {
        var parts: [String] = []
        if let pos = p.position, (1...4).contains(pos) { parts.append(["GK", "DEF", "MID", "FWD"][pos - 1]) }
        if let cost = p.nowCost { parts.append(String(format: "£%.1fm", Double(cost) / 10)) }
        if let owned = p.ownedPct { parts.append(String(format: "%.1f%% owned", owned)) }
        return parts.joined(separator: " · ")
    }

    /// "Read from theguardian.com, skysports.com and bbc.co.uk."; nil with no sources.
    static func sources(_ p: TeamNewsPage) -> String? {
        let names = p.sources.map(\.name)
        guard !names.isEmpty else { return nil }
        let list = names.count == 1 ? names[0] : names.dropLast().joined(separator: ", ") + " and " + names[names.count - 1]
        return "Read from \(list)."
    }

    static func colour(_ tone: String) -> Color {
        switch tone {
        case "bad": ToolkitColor.error
        case "warn": ToolkitColor.warning
        case "good": ToolkitColor.positive
        default: ToolkitColor.secondaryText
        }
    }

    static func fill(_ tone: String) -> Color {
        switch tone {
        case "bad": ToolkitColor.errorFill
        case "warn": ToolkitColor.warningFill
        case "good": ToolkitColor.positiveFill
        default: ToolkitColor.raised
        }
    }
}
