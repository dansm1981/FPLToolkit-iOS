import SwiftUI

// MARK: - This round

/// A match with its two clubs side by side, or one above the other at the largest text sizes.
struct LMSMatchPicker: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let match: LMS.Picking.Match
    let choice: LMS.Choice?
    let onChoose: @MainActor (LMS.Picking.Side) -> Void

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: ToolkitSpace.sm))
            : AnyLayout(HStackLayout(spacing: ToolkitSpace.sm))
        VStack(spacing: ToolkitSpace.sm) {
            Text(match.time)
                .font(.caption)
                .foregroundStyle(ToolkitColor.secondaryText)
                .frame(maxWidth: .infinity)
            layout {
                button(match.home)
                button(match.away)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(ToolkitSpace.md)
        .toolkitCard()
    }

    private func button(_ side: LMS.Picking.Side) -> some View {
        let chosen = choice == LMS.Choice(clubId: side.clubId, fixtureId: match.fixtureId)
        let on = chosen || (choice == nil && side.saved)
        return Button { onChoose(side) } label: {
            VStack(spacing: 2) {
                Text(side.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(side.available ? ToolkitColor.primaryText : ToolkitColor.secondaryText)
                Text(chosen ? "Chosen" : side.note)
                    .font(.caption)
                    .foregroundStyle(ToolkitColor.secondaryText)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, ToolkitSpace.sm)
            .padding(.vertical, ToolkitSpace.sm)
            .frame(maxWidth: .infinity, minHeight: 56, maxHeight: .infinity)
            .background(on ? ToolkitColor.goldTag : side.available ? ToolkitColor.raised : .clear,
                        in: RoundedRectangle(cornerRadius: ToolkitRadius.pill))
            .overlay(RoundedRectangle(cornerRadius: ToolkitRadius.pill)
                .strokeBorder(on ? ToolkitColor.accent : ToolkitColor.border, lineWidth: on ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(LMSClubButtonStyle())
        .disabled(!side.available)
        .accessibilityLabel("\(side.name), \(side.note). \(side.line)")
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Leaves a used club at full strength: the plain style fades disabled text, and "Used R1" has to be read.
private struct LMSClubButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// After the deadline: the pick that counts, and why it's that one.
struct LMSSelectionCard: View {
    let selection: LMS.Selection

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.xs) {
                Text("Your selection")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ToolkitColor.secondaryText)
                if let name = selection.name {
                    Text(name)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(ToolkitColor.primaryText)
                }
                if let line = selection.line { GameNote(line) }
                if let result = selection.result {
                    Text(result)
                        .font(.subheadline)
                        .foregroundStyle(ToolkitColor.primaryText)
                }
                GameNote(selection.why)
            }
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityElement(children: .combine)
        }
    }
}

struct LMSMatchesSection: View {
    let matches: LMS.Matches

    var body: some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            SectionLabel(text: matches.title)
            GameNote(matches.note)
            CardGroup {
                ForEach(Array(matches.rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { RowDivider() }
                    LMSMatchRow(row: row)
                }
            }
            if let footnote = matches.footnote { GameNote(footnote) }
        }
    }
}

/// One line for a match, or its clubs above and below the score at the largest text sizes, where a
/// club's name doesn't fit in half the width.
private struct LMSMatchRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let row: LMS.Matches.Row

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(spacing: 2))
            : AnyLayout(HStackLayout(spacing: ToolkitSpace.sm))
        layout {
            Text(row.home)
                .multilineTextAlignment(stacked ? .center : .trailing)
                .frame(maxWidth: .infinity, alignment: stacked ? .center : .trailing)
            VStack(spacing: 0) {
                Text(row.score).fontWeight(.semibold).monospacedDigit()
                if let note = row.note {
                    Text(note).font(.caption2).foregroundStyle(ToolkitColor.secondaryText)
                }
            }
            .fixedSize()
            Text(row.away)
                .multilineTextAlignment(stacked ? .center : .leading)
                .frame(maxWidth: .infinity, alignment: stacked ? .center : .leading)
        }
        .font(.subheadline)
        .foregroundStyle(ToolkitColor.primaryText)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, ToolkitSpace.md)
        .padding(.vertical, ToolkitSpace.md)
        .accessibilityElement(children: .combine)
    }
}

struct LMSUpdates: View {
    let updates: [LMS.Update]

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                ForEach(Array(updates.enumerated()), id: \.offset) { _, update in
                    LMSTextRow(title: nil, text: update.text, detail: update.at)
                }
            }
        }
    }
}

/// A heading, a sentence and when, in one spoken line. Any part may be missing.
private struct LMSTextRow: View {
    @Environment(\.nameMask) private var mask
    let title: String?
    let text: String
    var detail: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let title {
                Text(mask(title))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ToolkitColor.primaryText)
            }
            Text(mask(text))
                .font(.subheadline)
                .foregroundStyle(title == nil ? ToolkitColor.primaryText : ToolkitColor.secondaryText)
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(ToolkitColor.secondaryText)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Standings

struct LMSStandingsSection: View {
    private enum Filter: String, CaseIterable, Identifiable {
        case all = "All", stillIn = "Still in", out = "Out"
        var id: Self { self }

        func shows(_ row: LMS.Standings.Row) -> Bool {
            switch self {
            case .all: true
            case .stillIn: row.stillIn
            case .out: row.out
            }
        }
    }

    let leagueId: String
    let standings: LMS.Standings
    @State private var filter: Filter = .all

    var body: some View {
        let rows = standings.rows.filter(filter.shows)
        VStack(alignment: .leading, spacing: ToolkitSpace.md) {
            FlowLayout(spacing: ToolkitSpace.sm) {
                ForEach(Filter.allCases) { f in
                    Button { filter = f } label: {
                        FilterChipLabel(text: "\(f.rawValue) (\(standings.rows.count(where: f.shows)))",
                                        active: f == filter, menu: false)
                            // The whole 44 points, not only the 36 of the capsule.
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(f == filter ? .isSelected : [])
                }
            }
            GameNote(standings.note)
            if rows.isEmpty {
                GameNote(standings.rows.isEmpty ? "Nobody has entered yet." : "No players here.")
            } else {
                CardGroup {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if index > 0 { RowDivider() }
                        LMSStandingRow(leagueId: leagueId, row: row)
                    }
                }
            }
        }
    }
}

/// A player; opening the row shows every round.
private struct LMSStandingRow: View {
    @Environment(\.nameMask) private var mask
    let leagueId: String
    let row: LMS.Standings.Row
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button { open.toggle() } label: {
                HStack(spacing: ToolkitSpace.md) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(row.mine ? "\(row.name) (you)" : mask(row.name))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ToolkitColor.primaryText)
                        FactLine(row.status)
                            .font(.footnote)
                            .foregroundStyle(ToolkitColor.secondaryText)
                        if let pick = row.pick {
                            FactLine(pick)
                                .font(.footnote)
                                .foregroundStyle(ToolkitColor.primaryText)
                        }
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ToolkitColor.secondaryText)
                        .rotationEffect(.degrees(open ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 15)
                .padding(.vertical, ToolkitSpace.md)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            .accessibilityHint("Shows every round")
            if open {
                VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                    LMSEntryHistory(entryId: row.entryId)
                    if !row.mine {
                        GamePersonActions(game: .lastManStanding, leagueId: leagueId, name: row.name)
                    }
                }
                .padding(.horizontal, 15)
                .padding(.bottom, ToolkitSpace.md)
            }
        }
        .background(row.mine ? ToolkitColor.goldTag : .clear)
    }
}

/// One player's rounds, loaded when they're asked for.
private struct LMSEntryHistory: View {
    @Environment(AppModel.self) private var appModel
    let entryId: String
    @State private var rounds: [LMS.Round]?
    @State private var error: APIError?

    var body: some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.md) {
            if let rounds {
                if rounds.isEmpty { GameNote("No rounds to show yet.") }
                ForEach(rounds) { LMSTextRow(title: $0.title, text: $0.text) }
            } else if let error {
                GameNote(ErrorCopy(error).message)
            } else {
                GameNote("Loading rounds…")
            }
        }
        .task {
            do {
                rounds = try await appModel.lms.repository.history(entry: entryId).rounds
                error = nil
            } catch let error as APIError {
                self.error = error
            } catch {}
        }
    }
}

// MARK: - History

struct LMSHistorySection: View {
    @Environment(\.nameMask) private var mask
    let league: LMS.League
    /// Another competition in this league.
    let onOpen: @MainActor (String) -> Void

    var body: some View {
        if let entryId = league.myEntryId {
            section("My rounds") { ToolkitCard { LMSEntryHistory(entryId: entryId) } }
        }
        section("Rounds") {
            ToolkitCard {
                VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                    if league.rounds.isEmpty { GameNote("No rounds to show yet.") }
                    ForEach(league.rounds) { LMSTextRow(title: $0.title, text: $0.text) }
                }
            }
        }
        if !league.allUpdates.isEmpty {
            section("Updates") { LMSUpdates(updates: league.allUpdates) }
        }
        if !league.competitions.isEmpty {
            section("Other competitions in this league") {
                CardGroup {
                    ForEach(Array(league.competitions.enumerated()), id: \.element.id) { index, other in
                        if index > 0 { RowDivider() }
                        LinkRow(title: other.name, detail: mask(other.detail)) { onOpen(other.id) }
                    }
                }
            }
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            SectionLabel(text: title)
            content()
        }
    }
}

// MARK: - Rules

struct LMSRulesSection: View {
    let leagueId: String
    let rules: LMS.Rules

    var body: some View {
        GameNote(rules.summary)
        GameRulesList(game: .lastManStanding, league: leagueId, sentences: rules.sentences, description: rules.description,
                      prizeNote: rules.prizeNote, prizeDisclaimer: rules.prizeDisclaimer)
        ForEach(rules.groups) { group in
            VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                SectionLabel(text: group.title)
                ToolkitCard {
                    VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                        ForEach(group.items, id: \.self) { GameNote($0) }
                    }
                }
            }
        }
    }
}
