import SwiftUI

/// One Last Man Standing league: this round and your pick, who's still in, what has happened and
/// the rules. The server decides what each part says and when anyone's pick may be seen.
struct LMSLeagueView: View {
    enum Tab: CaseIterable, Identifiable {
        case round, standings, history, rules
        var id: Self { self }
    }

    @Environment(AppModel.self) private var appModel
    @Environment(\.scenePhase) private var scenePhase
    let leagueId: String

    @State private var league: LMS.League?
    @State private var loadError: APIError?
    @State private var tab: Tab = .round
    /// An earlier competition; nil is the current one.
    @State private var competition: String?
    /// Goes up when a change is sent and again when it lands, so an answer asked for in between
    /// isn't shown over it.
    @State private var changes = 0
    @State private var acting = false
    @State private var actionError: APIError?

    @State private var choice: LMS.Choice?
    /// Choosing again, with a pick already saved.
    @State private var changing = false
    /// One per choice, so a retry after a lost answer isn't a second pick.
    @State private var requestKey = UUID()
    @State private var pickError: ErrorCopy?

    private var repository: LMSRepository { appModel.lms.repository }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                if let league {
                    header(league)
                    tabBar(league)
                    content(league)
                } else if let loadError {
                    GameFailureView(game: .lastManStanding, error: loadError) { Task { await load() } }
                } else {
                    SkeletonCards(caption: "Opening the league…", count: 3)
                }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .environment(\.nameMask, NameMask(names: appModel.blockedNames.names(in: leagueId)))
        .toolkitScreen()
        .navigationTitle(league?.name ?? "Last Man Standing")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if tab == .round, let picking = league?.picking, listing(picking) { saveBar(picking) }
        }
        .task(id: RefreshKey(competition: competition, active: scenePhase == .active)) { await keepFresh() }
        .refreshable { await load() }
    }

    private struct RefreshKey: Hashable {
        let competition: String?
        let active: Bool
    }

    // MARK: Header and tabs

    @ViewBuilder
    private func header(_ league: LMS.League) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            GameNote(league.subtitle)
            if let standing = league.standing {
                Text(standing)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(ToolkitColor.primaryText)
            }
            if let deadline = league.deadline { GameNote(deadline) }
        }
        .fixedSize(horizontal: false, vertical: true)
        ForEach(league.notices, id: \.self) { GameNotice(tone: $0.tone, text: $0.text) }
        if league.past {
            Button("Back to the current competition") {
                competition = nil
                tab = .round
            }
            .buttonStyle(ToolkitSecondaryButtonStyle())
        }
        // A refresh that failed: what's below is the last answer, so say so.
        if let loadError {
            InlineNotice(text: "\(ErrorCopy(loadError).title). This is what we last loaded.")
        }
        if let actionError { ErrorBanner(copy: ErrorCopy(actionError)) }
        if !league.updates.isEmpty { LMSUpdates(updates: league.updates) }
    }

    private func label(_ tab: Tab, _ league: LMS.League) -> String {
        switch tab {
        case .round: league.roundLabel
        case .standings: "Standings"
        case .history: "History"
        case .rules: "Rules"
        }
    }

    private func tabBar(_ league: LMS.League) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: ToolkitSpace.sm) {
                    ForEach(Tab.allCases) { t in
                        Button { tab = t } label: {
                            Text(label(t, league))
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
            .onChange(of: tab) { withAnimation { proxy.scrollTo(tab, anchor: .center) } }
        }
    }

    @ViewBuilder
    private func content(_ league: LMS.League) -> some View {
        switch tab {
        case .round: round(league)
        case .standings: LMSStandingsSection(leagueId: leagueId, standings: league.standings)
        case .history:
            LMSHistorySection(league: league) {
                competition = $0
                tab = .standings
            }
        case .rules: LMSRulesSection(leagueId: leagueId, rules: league.rules)
        }
    }

    // MARK: This round

    @ViewBuilder
    private func round(_ league: LMS.League) -> some View {
        if let message = league.message { GameMessageCard(title: message.title, text: message.text) }
        if let enter = league.enter {
            GameMessageCard(title: enter.title, text: enter.text)
            Button("Join and pick") { act(.enter) }
                .buttonStyle(ToolkitPrimaryButtonStyle())
                .disabled(acting)
        }
        if let picking = league.picking { self.picking(picking) }
        if let selection = league.selection { LMSSelectionCard(selection: selection) }
        if let matches = league.matches { LMSMatchesSection(matches: matches) }
        if let emails = league.emails {
            ToolkitCard {
                VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                    Toggle("Email reminders", isOn: Binding(get: { emails.on }, set: { act(.emails($0)) }))
                        .font(.subheadline)
                        .foregroundStyle(ToolkitColor.primaryText)
                        .disabled(acting)
                    GameNote(emails.hint)
                }
            }
        }
        if let manage = league.manage, let url = URL(string: manage.url) {
            CardGroup {
                Link(destination: url) {
                    LinkRowLabel(title: "Manage on fpltoolkit.co.uk", detail: manage.text, systemImage: "safari")
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// The matches are listed until a pick is saved, and again while changing it.
    private func listing(_ picking: LMS.Picking) -> Bool { picking.saved == nil || changing }

    @ViewBuilder
    private func picking(_ picking: LMS.Picking) -> some View {
        ForEach(picking.notes, id: \.self) { GameNotice(tone: $0.tone, text: $0.text) }
        if let saved = picking.saved {
            ToolkitCard {
                VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(saved.name) saved")
                                .font(.headline)
                                .foregroundStyle(ToolkitColor.primaryText)
                            GameNote(saved.line)
                        }
                    } icon: {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(ToolkitColor.positive)
                            .accessibilityHidden(true)
                    }
                    .accessibilityElement(children: .combine)
                    if !changing {
                        Button("Change pick") {
                            changing = true
                            pickError = nil
                        }
                        .buttonStyle(ToolkitSecondaryButtonStyle())
                    }
                }
            }
        }
        if listing(picking) {
            ForEach(picking.days) { day in
                VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                    SectionLabel(text: day.title)
                    ForEach(day.matches) { match in
                        LMSMatchPicker(match: match, choice: choice) { choose($0, in: match) }
                    }
                }
                .disabled(acting)
            }
            GameNote(picking.footnote)
        } else if let pickError {
            ErrorBanner(copy: pickError)
        }
    }

    private func saveBar(_ picking: LMS.Picking) -> some View {
        let side = choice.flatMap { picking.side(for: $0) }
        return VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            if let pickError {
                InlineNotice(text: pickError.message)
            }
            if let side {
                Text("\(Text(side.name).fontWeight(.semibold).foregroundStyle(ToolkitColor.primaryText))  \(side.line)")
                    .font(.footnote)
                    .foregroundStyle(ToolkitColor.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: ToolkitSpace.sm) {
                if picking.saved != nil {
                    Button("Keep my pick") {
                        changing = false
                        choice = nil
                        pickError = nil
                    }
                    .buttonStyle(ToolkitSecondaryButtonStyle())
                    .disabled(acting)
                }
                Button(acting ? "Saving…" : side.map { "Save \($0.name)" } ?? "Choose a team") {
                    if let choice, let side { save(choice, name: side.name, picking) }
                }
                .buttonStyle(ToolkitPrimaryButtonStyle())
                .disabled(acting || side == nil)
            }
            Text(picking.deadline)
                .font(.caption)
                .foregroundStyle(ToolkitColor.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, ToolkitSpace.page)
        .padding(.vertical, ToolkitSpace.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ToolkitColor.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Divider().overlay(ToolkitColor.border) }
    }

    private func choose(_ side: LMS.Picking.Side, in match: LMS.Picking.Match) {
        // Tapping the saved club is choosing to keep it.
        choice = side.saved ? nil : LMS.Choice(clubId: side.clubId, fixtureId: match.fixtureId)
        requestKey = UUID()
        pickError = nil
    }

    private func save(_ choice: LMS.Choice, name: String, _ picking: LMS.Picking) {
        guard !acting else { return }
        acting = true
        changes += 1
        pickError = nil
        let body = LMS.PickBody(roundId: picking.roundId, clubId: choice.clubId, fixtureId: choice.fixtureId,
                                revision: picking.revision, requestKey: requestKey.uuidString.lowercased())
        Task {
            defer { acting = false }
            do {
                league = try await repository.pick(leagueId, body)
                changes += 1
                saved(name)
            } catch let error as APIError {
                // Whatever went wrong, look at what's really saved before saying anything.
                await load()
                switch error.code {
                case .pickConflict:
                    self.choice = nil
                    changing = false
                    pickError = ErrorCopy(error)
                case .gameRefused, .leagueNotFound, .signInRequired:
                    pickError = ErrorCopy(error)
                default:
                    let kept = league?.picking?.saved
                    if loadError == nil, kept?.clubId == choice.clubId, kept?.fixtureId == choice.fixtureId {
                        saved(name)
                    } else {
                        let now = kept.map { "\($0.name) is still the last pick we know is saved." } ?? "No pick is saved yet, as far as we know."
                        pickError = ErrorCopy(title: "We couldn't confirm \(name)",
                                              message: "We couldn't confirm \(name). \(now) Try again.", canRetry: true)
                    }
                }
            } catch {}
        }
    }

    private func saved(_ name: String) {
        choice = nil
        changing = false
        AccessibilityNotification.Announcement("\(name) saved").post()
    }

    // MARK: Loading

    /// Loads now, then again as often as the server asks, while the screen and the app are open.
    private func keepFresh() async {
        guard scenePhase == .active else { return }
        while !Task.isCancelled {
            await load()
            try? await Task.sleep(for: .seconds(max(10, league?.refreshAfter ?? 60)))
        }
    }

    private func load() async {
        let wanted = competition
        let asked = changes
        do {
            let found = try await repository.league(leagueId, competition: wanted)
            guard wanted == competition, asked == changes else { return }
            // A new round starts a new choice.
            if found.picking?.roundId != league?.picking?.roundId {
                choice = nil
                changing = false
                pickError = nil
            }
            league = found
            loadError = nil
        } catch let error as APIError {
            guard wanted == competition, asked == changes else { return }
            // Not your league any more, or signed out: don't leave it on screen.
            if error.code == .signInRequired || error.code == .leagueNotFound { league = nil }
            loadError = error
        } catch {}
    }

    private func act(_ action: LMS.LeagueAction) {
        guard !acting else { return }
        acting = true
        changes += 1
        actionError = nil
        Task {
            defer { acting = false }
            do {
                league = try await repository.act(leagueId, action)
                changes += 1
            } catch let error as APIError {
                actionError = error
            } catch {}
        }
    }
}
