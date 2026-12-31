import SwiftUI

/// Everyone's hands, once entries have closed. In the server's order; tap one for its players.
struct BlackjackTableSection: View {
    /// None for the example, whose people are made up.
    let leagueId: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    /// One width for every band's label, so the bars start level at any text size.
    @ScaledMetric(relativeTo: .subheadline) private var bandLabelWidth: CGFloat = 52
    let played: Blackjack.Played?
    let message: String?
    @State private var opened: Set<String> = []
    @State private var showingAllPicked = false

    var body: some View {
        if let played {
            VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                GameNote(played.asOf)
                table(played)
                SectionLabel(text: "The league so far")
                FigureGrid(items: played.figures.map { .init(label: $0.label, value: $0.value) })
                spread(played)
                picked(played)
                Text(played.note)
                    .font(.footnote)
                    .foregroundStyle(ToolkitColor.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else if let message {
            GameMessageCard(title: "Hands are hidden", text: message)
        }
    }

    private func table(_ played: Blackjack.Played) -> some View {
        // Lazy: a league can have hundreds of hands.
        LazyVStack(spacing: 0) {
            ForEach(Array(played.rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { RowDivider() }
                let isOpen = opened.contains(row.id)
                Button {
                    if isOpen { opened.remove(row.id) } else { opened.insert(row.id) }
                } label: {
                    BlackjackTableRow(row: row, isOpen: isOpen)
                }
                .buttonStyle(.plain)
                .accessibilityHint(isOpen ? "Hides the players" : "Shows the players")
                if isOpen {
                    VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                        BlackjackHandDetail(row: row)
                        if let leagueId, !row.mine {
                            GamePersonActions(game: .blackjack, leagueId: leagueId, name: row.person ?? row.name)
                        }
                    }
                    .padding(.horizontal, 15)
                    .padding(.bottom, ToolkitSpace.md)
                }
            }
        }
        .toolkitCard()
        .clipShape(RoundedRectangle(cornerRadius: ToolkitRadius.card))
    }

    private func spread(_ played: Blackjack.Played) -> some View {
        let most = max(1, played.spread.map(\.hands).max() ?? 1)
        return VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            SectionLabel(text: "Hands by goals")
            ToolkitCard {
                VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                    ForEach(played.spread) { band in
                        HStack(spacing: ToolkitSpace.md) {
                            Text(band.label)
                                .frame(minWidth: bandLabelWidth, alignment: .leading)
                                .fixedSize()
                            ProgressLine(fraction: Double(band.hands) / Double(most))
                            Text("\(band.hands)")
                                .frame(minWidth: 24, alignment: .trailing)
                        }
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(ToolkitColor.primaryText)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(band.label) goals: \(band.hands) \(band.hands == 1 ? "hand" : "hands")")
                    }
                }
            }
        }
    }

    private func picked(_ played: Blackjack.Played) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            SectionLabel(text: "Most picked")
            CardGroup {
                let shown = showingAllPicked ? played.picked : Array(played.picked.prefix(10))
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, player in
                    if index > 0 { RowDivider() }
                    let share = "\(player.hands) \(player.hands == 1 ? "hand" : "hands") · \(player.share)%"
                    // At the large sizes the share goes under the name, which would otherwise break mid-word.
                    let stacks = typeSize.stacksRows
                    NameFigureRow {
                        Text(player.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ToolkitColor.primaryText)
                    } details: {
                        FactLine([player.team, player.goals.map { "\($0) \($0 == 1 ? "goal" : "goals")" }, stacks ? share : nil]
                            .compactMap { $0 }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(ToolkitColor.secondaryText)
                    } figure: {
                        if !stacks {
                            Text(share)
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(ToolkitColor.primaryText)
                        }
                    }
                    .padding(.horizontal, 15)
                    .padding(.vertical, ToolkitSpace.sm)
                    .accessibilityElement(children: .combine)
                }
                if played.picked.count > 10 {
                    RowDivider()
                    Button { showingAllPicked.toggle() } label: {
                        Text(showingAllPicked ? "Show fewer" : "Show all \(played.picked.count)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ToolkitColor.link)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

private struct BlackjackTableRow: View {
    @Environment(\.nameMask) private var mask
    @Environment(\.dynamicTypeSize) private var typeSize
    let row: Blackjack.Played.Row
    let isOpen: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: ToolkitSpace.md) {
            Text(row.rank.map(String.init) ?? "–")
                .font(.headline.monospacedDigit())
                .foregroundStyle(ToolkitColor.secondaryText)
                .frame(minWidth: 24, alignment: .leading)
                .accessibilityLabel(row.rankLabel)
            NameFigureRow {
                Text(row.mine ? row.name : mask(row.name))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(row.mine ? ToolkitColor.accent : ToolkitColor.primaryText)
            } details: {
                FlowLayout(spacing: 6, lineSpacing: 4) {
                    BlackjackStatusTag(row: row)
                    if row.mine { Tag(text: "You") }
                    if let forecast { Text(forecast).font(.caption).foregroundStyle(ToolkitColor.secondaryText).padding(.vertical, 5) }
                }
            } figure: {
                Text(row.total.map(String.init) ?? "–")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(ToolkitColor.primaryText)
                    .accessibilityLabel(row.total.map { "\($0) goals" } ?? "Total being checked")
            }
            Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ToolkitColor.secondaryText)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, ToolkitSpace.md)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var forecast: String? {
        guard let projected = row.projected, let risk = row.bustRisk else { return nil }
        return "Projected \(projected) · bust risk \(risk)%"
    }
}

/// When your players are on, and what their next goal would do.
struct BlackjackWeekSection: View {
    @Environment(\.nameMask) private var mask
    let mine: Blackjack.Week
    /// Set when the whole league's players can be shown too.
    let everyone: Blackjack.Week?
    @State private var showingEveryone = false

    var body: some View {
        let week = showingEveryone ? everyone ?? mine : mine
        VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
            if everyone != nil {
                FlowLayout(spacing: ToolkitSpace.sm) {
                    chip("My hands", active: !showingEveryone) { showingEveryone = false }
                    chip("Everyone", active: showingEveryone) { showingEveryone = true }
                }
            }
            SectionHeader(title: week.title)
            if let message = week.message { GameNote(message) }
            ForEach(week.matches) { match in
                ToolkitCard {
                    VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(match.title)
                                .font(.headline)
                                .foregroundStyle(ToolkitColor.primaryText)
                            Text(match.state)
                                .font(.footnote)
                                .foregroundStyle(match.live ? ToolkitColor.information : ToolkitColor.secondaryText)
                        }
                        .accessibilityElement(children: .combine)
                        ForEach(match.players) { player in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(player.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(ToolkitColor.primaryText)
                                Text(player.detail)
                                if let story = player.story { Text(mask(story)).foregroundStyle(ToolkitColor.primaryText) }
                                if let field = player.field { Text(field) }
                            }
                            .font(.footnote)
                            .foregroundStyle(ToolkitColor.secondaryText)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let blanks = week.blanks { GameNote("No match this week: \(blanks)") }
            if let footnote = week.footnote {
                Text(footnote)
                    .font(.footnote)
                    .foregroundStyle(ToolkitColor.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func chip(_ text: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) { FilterChipLabel(text: text, active: active, menu: false) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(active ? .isSelected : [])
    }
}
