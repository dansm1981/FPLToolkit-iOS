import SwiftUI

/// Football Blackjack: your leagues, joining one, making one, and the example league.
struct BlackjackHomeView: View {
    @Environment(AppModel.self) private var appModel
    @State private var inviteText = ""
    @State private var opened: BlackjackLeagueView.Source?
    @State private var invite: InviteSource?
    @State private var creating = false

    enum InviteSource: Identifiable {
        case text(String)
        case sealed(String)
        var id: String {
            switch self {
            case .text(let text): "text-\(text)"
            case .sealed(let sealed): "sealed-\(sealed)"
            }
        }
    }

    private var store: BlackjackStore { appModel.blackjack }
    private var signedOut: Bool { store.error?.code == .signInRequired }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                GameNote("Pick four Premier League players for the season. All four must score, the highest total up to 21 goals wins, and 22 is bust.")
                if let pending = store.pending {
                    CardGroup {
                        LinkRow(title: "Finish joining \(pending.league)", detail: "You opened this invite but haven't joined.",
                                systemImage: "envelope.open") {
                            invite = .sealed(pending.sealed)
                        }
                    }
                }
                leagues
                join
                CardGroup {
                    if !signedOut {
                        LinkRow(title: "Create a league", detail: "Name it, share one link, and we count the goals.",
                                systemImage: "plus") { creating = true }
                        RowDivider()
                    }
                    LinkRow(title: "See an example league", detail: "Made-up people and players. Nothing is saved.",
                            systemImage: "eye") { opened = .example }
                }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .toolkitScreen()
        .navigationTitle("Football Blackjack")
        .navigationBarTitleDisplayMode(.inline)
        // Also on coming back from a league, where a hand may have gone in.
        .onAppear { Task { await store.load() } }
        .refreshable { await store.load() }
        .navigationDestination(item: $opened) { BlackjackLeagueView(source: $0) }
        .sheet(item: $invite) { source in
            BlackjackInviteView(source: source) { opened = .league($0) }
        }
        .sheet(isPresented: $creating) {
            BlackjackCreateView { opened = .league($0) }
        }
    }

    @ViewBuilder
    private var leagues: some View {
        if let leagues = store.leagues {
            if let error = store.error { ErrorBanner(copy: ErrorCopy(error)) }
            if leagues.active.isEmpty && leagues.past.isEmpty {
                GameMessageCard(title: "No leagues yet", text: "Join one with a code from a friend, or create your own.")
            }
            group("Your leagues", leagues.active)
            group("Past leagues", leagues.past)
        } else if let error = store.error {
            GameFailureView(game: .blackjack, error: error) { Task { await store.load() } }
        } else {
            SkeletonCards(caption: "Loading your leagues…", count: 1)
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ cards: [Blackjack.Card]) -> some View {
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                SectionLabel(text: title)
                CardGroup {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                        if index > 0 { RowDivider() }
                        Button { opened = .league(card.id) } label: { BlackjackLeagueRow(card: card) }
                            .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var join: some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            SectionLabel(text: "Join a league")
            ToolkitCard {
                VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                    GameField(label: "Invite code or link", prompt: "ABCD-EFGH", text: $inviteText)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit(openInvite)
                    Button("See the league", action: openInvite)
                        .buttonStyle(ToolkitSecondaryButtonStyle())
                        .disabled(inviteText.trimmed.isEmpty)
                }
            }
        }
    }

    private func openInvite() {
        let text = inviteText.trimmed
        guard !text.isEmpty else { return }
        invite = .text(text)
    }
}

private struct BlackjackLeagueRow: View {
    @Environment(AppModel.self) private var appModel
    let card: Blackjack.Card

    var body: some View {
        HStack(spacing: ToolkitSpace.md) {
            VStack(alignment: .leading, spacing: 3) {
                Text(card.name)
                    .font(.headline)
                    .foregroundStyle(ToolkitColor.primaryText)
                FactLine(card.detail)
                // A finished league names its winners.
                FactLine(NameMask(names: appModel.blockedNames.names(in: card.id))(card.line))
                if let note = card.note { Text(note).foregroundStyle(ToolkitColor.link) }
                if let entry = card.entry {
                    Text(entry)
                        .fontWeight(card.needsHand ? .semibold : .regular)
                        .foregroundStyle(card.needsHand ? ToolkitColor.warning : ToolkitColor.secondaryText)
                }
                if let deadline = card.deadline { Text(deadline) }
            }
            .font(.footnote)
            .foregroundStyle(ToolkitColor.secondaryText)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ToolkitColor.secondaryText)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 15)
        .padding(.vertical, ToolkitSpace.md)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
