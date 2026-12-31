import SwiftUI

/// An invite: what the league is and its rules first, then your name and Join.
struct BlackjackInviteView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    let source: BlackjackHomeView.InviteSource
    /// The league to open once you're in.
    let onOpen: @MainActor (String) -> Void

    @State private var invite: Blackjack.Invite?
    @State private var loadError: APIError?
    @State private var alias = ""
    /// Off unless you ask for them, as on the website.
    @State private var emails = false
    @State private var joining = false
    @State private var joinError: APIError?

    private var store: BlackjackStore { appModel.blackjack }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                    if let invite {
                        content(invite)
                    } else if let loadError {
                        failure(loadError)
                    } else {
                        SkeletonCards(caption: "Opening the invite…", count: 2)
                    }
                }
                .padding(.horizontal, ToolkitSpace.page)
                .padding(.bottom, ToolkitSpace.section)
            }
            .toolkitScreen()
            .navigationTitle("Invite")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            .task { await load() }
        }
        .interactiveDismissDisabled(joining)
    }

    @ViewBuilder
    private func failure(_ error: APIError) -> some View {
        // A refused code won't work the second time; anything else might.
        if ErrorCopy(error).canRetry {
            GameFailureView(game: .blackjack, error: error) { Task { await load() } }
        } else {
            GameMessageCard(title: "We couldn't open that invite", text: ErrorCopy(error).message)
        }
    }

    @ViewBuilder
    private func content(_ invite: Blackjack.Invite) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.xs) {
            Text(invite.name)
                .font(.title2.weight(.bold))
                .foregroundStyle(ToolkitColor.primaryText)
                .accessibilityAddTraits(.isHeader)
            GameNote(invite.subtitle)
            GameNote(invite.deadline)
        }
        if let id = invite.leagueId {
            Button("Open the league") { open(id) }
                .buttonStyle(ToolkitPrimaryButtonStyle())
        } else if invite.open {
            join(invite)
        }
        SectionLabel(text: "The rules")
        GameRulesList(game: .blackjack, league: invite.name, sentences: invite.sentences, assisted: invite.assisted, description: invite.description,
                           prizeNote: invite.prizeNote, prizeDisclaimer: invite.prizeDisclaimer)
    }

    @ViewBuilder
    private func join(_ invite: Blackjack.Invite) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                GameField(label: "Your name in this league", prompt: "What the others call you", text: $alias)
                    .textContentType(.nickname)
                Toggle("Email me about this league", isOn: $emails)
                    .font(.subheadline)
                    .foregroundStyle(ToolkitColor.primaryText)
                Text("Optional. When picks open, a reminder if you haven't entered, and the result.")
                    .font(.footnote)
                    .foregroundStyle(ToolkitColor.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                if let joinError, joinError.code != .signInRequired {
                    ErrorBanner(copy: ErrorCopy(joinError))
                }
                Button(joining ? "Joining…" : "Join the league") { Task { await send(invite) } }
                    .buttonStyle(ToolkitPrimaryButtonStyle())
                    .disabled(joining || alias.trimmed.isEmpty)
            }
        }
        if joinError?.code == .signInRequired {
            GameSignInCard(game: .blackjack) { self.joinError = nil }
            GameNote("We've kept this invite. It works for two hours.")
        }
    }

    private func load() async {
        loadError = nil
        do {
            let found: Blackjack.Invite
            switch source {
            case .text(let text): found = try await store.repository.openInvite(text)
            case .sealed(let sealed): found = try await store.repository.reopenInvite(sealed)
            }
            if alias.isEmpty { alias = found.suggestedAlias ?? "" }
            invite = found
            if found.open && found.leagueId == nil { store.keep(found) } else { store.clearPending() }
        } catch let error as APIError {
            // A saved invite that no longer opens (too old, or replaced) is finished with.
            if case .sealed = source, error.code == .gameRefused { store.clearPending() }
            loadError = error
        } catch {}
    }

    private func send(_ invite: Blackjack.Invite) async {
        joining = true
        joinError = nil
        defer { joining = false }
        do {
            let id = try await store.repository.join(
                .init(invite: invite.invite, alias: alias.trimmed, emailReminders: emails))
            store.clearPending()
            open(id)
        } catch let error as APIError {
            joinError = error
        } catch {}
    }

    private func open(_ id: String) {
        dismiss()
        onOpen(id)
    }
}
