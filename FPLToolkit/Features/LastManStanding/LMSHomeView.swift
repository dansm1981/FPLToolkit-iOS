import SwiftUI

/// Last Man Standing: your leagues, and joining one. Making and running a league stay on the
/// website.
struct LMSHomeView: View {
    @Environment(AppModel.self) private var appModel
    @State private var inviteText = ""
    @State private var opened: LeagueRef?
    @State private var invite: InviteSource?

    struct LeagueRef: Identifiable, Hashable { let id: String }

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

    private var store: LMSStore { appModel.lms }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                GameNote("Pick one Premier League team to win each round. A draw or defeat costs a life, you can't use a team twice, and the last player left wins.")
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
                if let url = websiteURL {
                    CardGroup {
                        Link(destination: url) {
                            LinkRowLabel(title: "Start your own league", detail: "Set one up on fpltoolkit.co.uk, then play here.",
                                         systemImage: "safari")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .toolkitScreen()
        .navigationTitle("Last Man Standing")
        .navigationBarTitleDisplayMode(.inline)
        // Also on coming back from a league, where a pick may have gone in.
        .onAppear { Task { await store.load() } }
        .refreshable { await store.load() }
        .navigationDestination(item: $opened) { LMSLeagueView(leagueId: $0.id) }
        .sheet(item: $invite) { source in
            LMSInviteView(source: source) { opened = LeagueRef(id: $0) }
        }
    }

    private var websiteURL: URL? {
        URL(string: appModel.bootstrap?.value.config.webBaseUrl ?? "https://www.fpltoolkit.co.uk")?
            .appending(path: "last-man-standing")
    }

    @ViewBuilder
    private var leagues: some View {
        if let leagues = store.leagues {
            if let error = store.error { ErrorBanner(copy: ErrorCopy(error)) }
            if leagues.active.isEmpty && leagues.past.isEmpty {
                GameMessageCard(title: "No leagues yet", text: "Join one with the code or link your organiser sent you.")
            }
            group("Your leagues", leagues.active)
            group("Past competitions", leagues.past)
        } else if let error = store.error {
            GameFailureView(game: .lastManStanding, error: error) { Task { await store.load() } }
        } else {
            SkeletonCards(caption: "Loading your leagues…", count: 1)
        }
    }

    @ViewBuilder
    private func group(_ title: String, _ cards: [LMS.Card]) -> some View {
        if !cards.isEmpty {
            VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                SectionLabel(text: title)
                CardGroup {
                    ForEach(Array(cards.enumerated()), id: \.element.id) { index, card in
                        if index > 0 { RowDivider() }
                        Button { opened = LeagueRef(id: card.id) } label: { LMSLeagueRow(card: card) }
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

private struct LMSLeagueRow: View {
    @Environment(AppModel.self) private var appModel
    let card: LMS.Card

    var body: some View {
        HStack(spacing: ToolkitSpace.md) {
            VStack(alignment: .leading, spacing: 3) {
                Text(card.name)
                    .font(.headline)
                    .foregroundStyle(ToolkitColor.primaryText)
                FactLine(card.detail)
                // A finished league names its winners.
                FactLine(NameMask(names: appModel.blockedNames.names(in: card.id))(card.line))
                if let entry = card.entry { Text(entry) }
                if let deadline = card.deadline { Text(deadline) }
                if card.needsPick {
                    Text("Make your pick")
                        .fontWeight(.semibold)
                        .foregroundStyle(ToolkitColor.warning)
                }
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
