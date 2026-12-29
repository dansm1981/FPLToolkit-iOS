import SwiftUI

/// Every match of the next gameweek as the betting market sees it: win, draw and win, each club's
/// clean sheet, and the likeliest scorers. Chances only, never prices or bookmakers.
struct MatchOddsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var table = ResearchTable<Odds>()
    /// Pushed rather than presented: this screen can itself be inside a sheet.
    @State private var pushedPlayer: PlayerRef?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                ResearchTableView(table: table, caption: "Loading match odds…", retry: { Task { await load() } }) { odds in
                    content(odds)
                }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .refreshable { await table.refresh() }
        .toolkitScreen()
        .navigationTitle("Match odds")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $pushedPlayer) { PlayerDetailView(playerId: $0.id, context: $0.context) }
        .task { await load() }
    }

    private func load() async { await table.load(appModel.liveRepository.odds()) }

    @ViewBuilder
    private func content(_ odds: Odds) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
            Text("\(odds.label) for GW\(odds.gameweek)")
                .font(.headline)
                .foregroundStyle(ToolkitColor.primaryText)
                .fixedSize(horizontal: false, vertical: true)
            if odds.available {
                ForEach(odds.fixtures) { fixture in
                    MatchOddsCard(fixture: fixture, odds: odds) { pushedPlayer = PlayerRef(id: $0) }
                }
                EliteNote(text: note(odds))
            } else {
                EliteNote(text: "Odds for GW\(odds.gameweek) arrive 48 hours before the deadline, then refresh every 6 hours.")
            }
        }
    }

    private func note(_ odds: Odds) -> String {
        var text = "Chances from bookmakers' odds. Match and clean-sheet chances have the margin removed; scorer chances are approximate. For FPL decisions only."
        if let fetched = odds.fetchedAt { text += " Checked \(Format.ago(fetched))." }
        return text
    }
}

private struct MatchOddsCard: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dynamicTypeSize) private var typeSize
    let fixture: Odds.Fixture
    let odds: Odds
    let onPlayer: (Int) -> Void

    private struct Scorer: Identifiable {
        let player: PlayerSummary
        let value: Double
        let previous: Double?
        var id: Int { player.id }
    }

    private func club(_ id: Int?) -> String { id.flatMap { appModel.club($0)?.name } ?? "To be confirmed" }

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(club(fixture.homeClubId)) v \(club(fixture.awayClubId))")
                        .font(.headline)
                        .foregroundStyle(ToolkitColor.primaryText)
                    if let kickoff = fixture.kickoff {
                        Text(Format.deadline(kickoff)).font(.footnote).foregroundStyle(ToolkitColor.secondaryText)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                if let result = fixture.result {
                    VStack(alignment: .leading, spacing: 6) {
                        chance("\(club(fixture.homeClubId)) win", result.home, from: fixture.previous?.result?.home)
                        chance("Draw", result.draw, from: fixture.previous?.result?.draw)
                        chance("\(club(fixture.awayClubId)) win", result.away, from: fixture.previous?.result?.away)
                    }
                }
                if fixture.cleanSheet.home != nil || fixture.cleanSheet.away != nil {
                    VStack(alignment: .leading, spacing: 6) {
                        subtitle("Clean sheet")
                        if let home = fixture.cleanSheet.home {
                            chance(club(fixture.homeClubId), home, from: fixture.previous?.cleanSheet.home, spoken: "clean sheet")
                        }
                        if let away = fixture.cleanSheet.away {
                            chance(club(fixture.awayClubId), away, from: fixture.previous?.cleanSheet.away, spoken: "clean sheet")
                        }
                    }
                }
                if !scorers.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        subtitle("Likeliest scorers")
                        ForEach(scorers) { scorer in
                            Button { onPlayer(scorer.id) } label: {
                                chance(scorer.player.webName, scorer.value, from: scorer.previous, spoken: "to score")
                                    .frame(minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Opens the player")
                        }
                    }
                }
                if fixture.result == nil && fixture.cleanSheet.home == nil && fixture.cleanSheet.away == nil && scorers.isEmpty {
                    Text("Not priced yet.").font(.subheadline).foregroundStyle(ToolkitColor.secondaryText)
                }
            }
        }
    }

    private var scorers: [Scorer] {
        (fixture.topScorerIds ?? []).compactMap { id in
            guard let player = odds.playerSummaries?[String(id)], let row = odds.player(id), let value = row.scorer else { return nil }
            return Scorer(player: player, value: value, previous: row.previousScorer)
        }
    }

    private func subtitle(_ text: String) -> some View {
        Text(text).font(.caption.weight(.semibold)).foregroundStyle(ToolkitColor.secondaryText)
    }

    @ViewBuilder
    private func figures(_ value: Double, _ move: String?) -> some View {
        if let move {
            Text(move).font(.caption.monospacedDigit()).foregroundStyle(ToolkitColor.secondaryText).fixedSize()
        }
        Text(OddsChance.percent(value))
            .font(.subheadline.weight(.semibold).monospacedDigit())
            .foregroundStyle(ToolkitColor.primaryText)
            .fixedSize()
    }

    private func chance(_ title: String, _ value: Double, from previous: Double?, spoken: String? = nil) -> some View {
        let move = OddsChance.movement(from: previous, to: value)
        let name = Text(title)
            .font(.subheadline)
            .foregroundStyle(ToolkitColor.primaryText)
            .fixedSize(horizontal: false, vertical: true)
        let row = HStack(alignment: .firstTextBaseline, spacing: ToolkitSpace.sm) {
            name
            Spacer(minLength: ToolkitSpace.sm)
            figures(value, move)
        }
        return Group {
            if typeSize.isAccessibilitySize {
                // A name that doesn't fit beside its chance goes above it, rather than breaking up.
                ViewThatFits(in: .horizontal) {
                    row
                    VStack(alignment: .leading, spacing: 0) {
                        name
                        HStack(alignment: .firstTextBaseline, spacing: ToolkitSpace.sm) { figures(value, move) }
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
            } else {
                row
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([title, spoken, OddsChance.percent(value), move.map(OddsChance.spokenMovement)]
            .compactMap { $0 }.joined(separator: ", "))
    }
}
