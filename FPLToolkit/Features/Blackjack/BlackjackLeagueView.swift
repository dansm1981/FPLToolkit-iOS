import SwiftUI

/// One Blackjack league: your hands, the table, this week and the rules. The server decides what
/// each part says and when anyone's picks may be seen.
struct BlackjackLeagueView: View {
    enum Source: Hashable, Identifiable {
        case league(String)
        case example
        var id: Self { self }
    }

    enum Tab: String, CaseIterable, Identifiable {
        case hands = "My hands", table = "Full league", week = "This week", rules = "Rules"
        var id: String { rawValue }
    }

    @Environment(AppModel.self) private var appModel
    @Environment(\.scenePhase) private var scenePhase
    let source: Source

    @State private var league: Blackjack.League?
    @State private var loadError: APIError?
    @State private var tab: Tab = .hands
    /// An earlier season; nil is the current one.
    @State private var season: String?
    @State private var acting = false
    @State private var actionError: APIError?
    @State private var picking: PickTarget?
    @State private var managing = false

    struct PickTarget: Identifiable, Hashable {
        let handNo: Int
        var id: Int { handNo }
    }

    private var repository: BlackjackRepository { appModel.blackjack.repository }
    /// None for the example, whose people are made up.
    private var leagueId: String? {
        if case .league(let id) = source { id } else { nil }
    }
    private var mask: NameMask { NameMask(names: leagueId.map(appModel.blockedNames.names) ?? []) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                if let league {
                    header(league)
                    tabBar
                    content(league)
                } else if let loadError {
                    GameFailureView(game: .blackjack, error: loadError) { Task { await load() } }
                } else {
                    SkeletonCards(caption: "Opening the league…", count: 3)
                }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .environment(\.nameMask, mask)
        .toolkitScreen()
        .navigationTitle(league?.name ?? "Football Blackjack")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .task(id: RefreshKey(season: season, active: scenePhase == .active)) { await keepFresh() }
        .refreshable { await load() }
        .navigationDestination(item: $picking) { target in
            if case .league(let id) = source {
                BlackjackPickerView(leagueId: id, handNo: target.handNo) { await load() }
            }
        }
        .navigationDestination(isPresented: $managing) {
            if case .league(let id) = source { BlackjackManageView(leagueId: id) { await load() } }
        }
    }

    private struct RefreshKey: Hashable {
        let season: String?
        let active: Bool
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let league {
            if league.seasons.count > 1 {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("Season", selection: seasonBinding(league)) {
                            ForEach(league.seasons) { Text($0.name).tag($0.id) }
                        }
                    } label: {
                        Label("Seasons", systemImage: "calendar")
                    }
                }
            }
            if league.canManage, source != .example {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(league.manageLabel) { managing = true }
                }
            }
        }
    }

    private func seasonBinding(_ league: Blackjack.League) -> Binding<String> {
        Binding(get: { league.editionId }, set: { season = $0 })
    }

    @ViewBuilder
    private func header(_ league: Blackjack.League) -> some View {
        HStack(alignment: .top, spacing: ToolkitSpace.md) {
            RoundedRectangle(cornerRadius: 2)
                .fill(league.accent.color)
                .frame(width: 4)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                GameNote(league.subtitle)
                if let headline = league.headline {
                    Text(mask(headline.text))
                        .font(.title3.weight(.bold))
                        .foregroundStyle(ToolkitColor.primaryText)
                    if let detail = headline.detail { GameNote(detail) }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        if source == .example {
            GameNotice(tone: .info, text: "This is an example. The people, clubs, players and goals are made up.")
        }
        if let past = league.past { GameNotice(tone: .info, text: past) }
        ForEach(league.notices, id: \.self) { GameNotice(tone: $0.tone, text: $0.text) }
        // A refresh that failed: what's below is the last answer, so say so.
        if let loadError {
            InlineNotice(text: "\(ErrorCopy(loadError).title). This is what we last loaded.")
        }
        if let actionError { ErrorBanner(copy: ErrorCopy(actionError)) }
        if let offer = league.coAdminOffer {
            AttentionCard {
                VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                    GameNote(offer)
                    Button("Accept") { act(.coAdmin(accept: true)) }
                        .buttonStyle(ToolkitPrimaryButtonStyle())
                    Button("No thanks") { act(.coAdmin(accept: false)) }
                        .buttonStyle(ToolkitSecondaryButtonStyle())
                }
                .disabled(acting)
            }
        }
    }

    private var tabBar: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ToolkitSpace.sm) {
                    ForEach(Tab.allCases) { t in
                        Button { tab = t } label: {
                            Text(t.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(t == tab ? ToolkitColor.onAccent : ToolkitColor.primaryText)
                                .padding(.horizontal, ToolkitSpace.md)
                                .frame(minHeight: 44)
                                .background(t == tab ? ToolkitColor.accent : ToolkitColor.surface, in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(t == tab ? .isSelected : [])
                        .id(t)
                    }
                }
            }
            // The four don't fit on one line, so bring the chosen one fully into view.
            .onChange(of: tab) { withAnimation { proxy.scrollTo(tab, anchor: .center) } }
        }
    }

    @ViewBuilder
    private func content(_ league: Blackjack.League) -> some View {
        switch tab {
        case .hands:
            BlackjackHandsSection(league: league, acting: acting, onPick: { picking = PickTarget(handNo: $0) }, onAct: act)
        case .table:
            BlackjackTableSection(leagueId: leagueId, played: league.played, message: league.tableMessage)
        case .week:
            BlackjackWeekSection(mine: league.week, everyone: league.weekEveryone)
        case .rules:
            BlackjackRulesSection(league: league, acting: acting, canChangeEmails: source != .example, onAct: act)
        }
    }

    /// Loads now, then again as often as the server asks, while the screen and the app are open.
    private func keepFresh() async {
        guard scenePhase == .active else { return }
        while !Task.isCancelled {
            await load()
            // The example never changes.
            if source == .example && league != nil { return }
            try? await Task.sleep(for: .seconds(max(10, league?.refreshAfter ?? 60)))
        }
    }

    private func load() async {
        let wanted = season
        do {
            let found: Blackjack.League
            switch source {
            case .league(let id): found = try await repository.league(id, season: wanted)
            case .example: found = try await repository.example()
            }
            guard wanted == season else { return }
            league = found
            loadError = nil
        } catch let error as APIError {
            guard wanted == season else { return }
            // Not your league any more, or signed out: don't leave it on screen.
            if error.code == .signInRequired || error.code == .leagueNotFound { league = nil }
            loadError = error
        } catch {}
    }

    private func act(_ action: Blackjack.LeagueAction) {
        guard case .league(let id) = source, !acting else { return }
        acting = true
        actionError = nil
        Task {
            defer { acting = false }
            do {
                league = try await repository.act(id, action)
            } catch let error as APIError {
                actionError = error
            } catch {}
        }
    }
}

// MARK: - My hands

private struct BlackjackHandsSection: View {
    let league: Blackjack.League
    let acting: Bool
    let onPick: @MainActor (Int) -> Void
    let onAct: @MainActor (Blackjack.LeagueAction) -> Void
    @State private var withdrawing: Blackjack.Entering.Hand?

    var body: some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
            if let message = league.message { GameMessageCard(title: message.title, text: message.text) }
            if league.phase == .sittingOut {
                Button("Enter a hand") { onAct(.enter) }
                    .buttonStyle(ToolkitPrimaryButtonStyle())
                    .disabled(acting)
            }
            if let entering = league.entering { self.entering(entering) }
            ForEach(league.closedHands) { hand in
                ToolkitCard {
                    VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                        title(hand.title)
                        BlackjackPickLines(picks: hand.picks)
                    }
                }
            }
            if let played = league.played {
                let mine = played.rows.filter(\.mine)
                if mine.isEmpty {
                    GameMessageCard(title: "You don't have a hand here", text: "See how everyone's doing under Full league.")
                }
                ForEach(mine) { row in
                    ToolkitCard { BlackjackHandDetail(row: row, title: row.title) }
                }
            }
            if !league.updates.isEmpty {
                VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                    SectionLabel(text: "Updates")
                    BlackjackUpdates(updates: league.updates)
                }
            }
        }
        .alert(
            "Withdraw \(withdrawing?.title.lowercased() ?? "this hand")?",
            isPresented: Binding(get: { withdrawing != nil }, set: { if !$0 { withdrawing = nil } }),
            presenting: withdrawing
        ) { hand in
            Button("Withdraw", role: .destructive) { onAct(.withdraw(handId: hand.id)) }
            Button("Keep it", role: .cancel) {}
        } message: { _ in
            Text("It won't count. You can enter again until entries close.")
        }
    }

    @ViewBuilder
    private func entering(_ entering: Blackjack.Entering) -> some View {
        GameNote(entering.rules)
        if let sealed = entering.sealed { GameNotice(tone: .info, text: sealed) }
        ForEach(entering.hands) { hand in
            ToolkitCard {
                VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                    HStack(alignment: .firstTextBaseline) {
                        title(hand.title)
                        Spacer(minLength: ToolkitSpace.sm)
                        Tag(text: hand.state,
                            foreground: hand.accepted ? ToolkitColor.positive : ToolkitColor.warning,
                            fill: hand.accepted ? ToolkitColor.positiveFill : ToolkitColor.warningFill)
                    }
                    if !hand.picks.isEmpty { BlackjackPickLines(picks: hand.picks) }
                    GameNote(hand.detail)
                    if let warning = hand.warning { InlineNotice(text: warning) }
                    if entering.sealed == nil {
                        Button(hand.accepted ? "Change picks" : "Finish this hand") { onPick(hand.handNo) }
                            .buttonStyle(ToolkitSecondaryButtonStyle())
                        if hand.accepted {
                            Button(role: .destructive) { withdrawing = hand } label: {
                                Text("Withdraw this hand")
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ToolkitColor.error)
                        }
                    }
                }
                .disabled(acting)
            }
        }
        if let next = entering.nextHandNo {
            if entering.hands.isEmpty {
                Button("Pick your four") { onPick(next) }
                    .buttonStyle(ToolkitPrimaryButtonStyle())
            } else {
                Button("Add another hand") { onPick(next) }
                    .buttonStyle(ToolkitSecondaryButtonStyle())
            }
        }
        if let progress = entering.progress { GameNote(progress) }
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(ToolkitColor.primaryText)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A hand in play: its total, status, four players and what it needs.
struct BlackjackHandDetail: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dynamicTypeSize) private var typeSize
    let row: Blackjack.Played.Row
    /// Left out where the row above already says it.
    var title: String?

    var body: some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.md) {
            if let title {
                NameFigureRow(alignment: .top) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(ToolkitColor.primaryText)
                        .accessibilityAddTraits(.isHeader)
                } details: {
                    Text(row.rankLabel)
                        .font(.footnote)
                        .foregroundStyle(ToolkitColor.secondaryText)
                } figure: {
                    Text(row.total.map(String.init) ?? "–")
                        .font(.title.weight(.bold).monospacedDigit())
                        .foregroundStyle(ToolkitColor.primaryText)
                        .accessibilityLabel(row.total.map { "\($0) goals" } ?? "Total being checked")
                }
                VStack(alignment: .leading, spacing: ToolkitSpace.xs) {
                    BlackjackStatusTag(row: row)
                    Text(row.statusMeaning)
                        .font(.footnote)
                        .foregroundStyle(ToolkitColor.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(row.picks) { pick in
                NameFigureRow {
                    Text("\(pick.name)  \(Text(pick.team).font(.caption).foregroundStyle(ToolkitColor.secondaryText))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ToolkitColor.primaryText)
                } details: {
                    // At the large sizes the goals go under the name, or they'd leave it no room.
                    if typeSize.stacksRows { goals(pick) }
                    if let detail = pick.detail {
                        FactLine(detail)
                            .font(.caption)
                            .foregroundStyle(ToolkitColor.secondaryText)
                    }
                } figure: {
                    if !typeSize.stacksRows { goals(pick) }
                }
                .accessibilityElement(children: .combine)
            }
            if let story = row.story { GameNote(story) }
        }
    }

    private func goals(_ pick: Blackjack.Played.Scorer) -> some View {
        HStack(spacing: 6) {
            if let live = pick.live {
                Tag(text: live, foreground: ToolkitColor.information, fill: ToolkitColor.informationFill)
            }
            Text(pick.goalsLabel)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(ToolkitColor.primaryText)
        }
    }
}

struct BlackjackStatusTag: View {
    let row: Blackjack.Played.Row
    var body: some View {
        Tag(text: row.status, foreground: row.tone.foreground, fill: row.tone.fill)
    }
}

struct BlackjackUpdates: View {
    @Environment(\.nameMask) private var mask
    let updates: [Blackjack.Update]

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                ForEach(Array(updates.enumerated()), id: \.offset) { _, update in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(mask(update.text))
                            .font(.subheadline)
                            .foregroundStyle(ToolkitColor.primaryText)
                        Text(update.at)
                            .font(.caption)
                            .foregroundStyle(ToolkitColor.secondaryText)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

// MARK: - Rules

private struct BlackjackRulesSection: View {
    let league: Blackjack.League
    let acting: Bool
    let canChangeEmails: Bool
    let onAct: @MainActor (Blackjack.LeagueAction) -> Void

    var body: some View {
        let rules = league.rules
        VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
            GameNote(rules.summary)
            GameRulesList(game: .blackjack, league: league.id, sentences: rules.sentences, assisted: rules.assisted, description: rules.description,
                               prizeNote: rules.prizeNote, prizeDisclaimer: rules.prizeDisclaimer)
            SectionLabel(text: "What each status means")
            ToolkitCard {
                VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                    ForEach(rules.statuses) { status in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(status.label)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(ToolkitColor.primaryText)
                            Text(status.meaning)
                                .font(.footnote)
                                .foregroundStyle(ToolkitColor.secondaryText)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            if canChangeEmails && league.past == nil {
                ToolkitCard {
                    Toggle("Email me about this league", isOn: Binding(
                        get: { rules.emails }, set: { onAct(.emails($0)) }))
                        .font(.subheadline)
                        .foregroundStyle(ToolkitColor.primaryText)
                        .disabled(acting)
                }
            }
            let results = league.seasons.filter { $0.result != nil }
            if !results.isEmpty {
                SectionLabel(text: "Results")
                ToolkitCard {
                    VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                        ForEach(results) { season in
                            GameNote("\(season.name): \(season.result ?? "")")
                        }
                    }
                }
            }
        }
    }
}
