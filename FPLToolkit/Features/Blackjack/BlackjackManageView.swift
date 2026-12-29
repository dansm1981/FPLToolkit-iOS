import SwiftUI

/// The organiser's screen: sharing the invite, who still has to enter, people, the result and the
/// league's details. Nobody's picks appear here before the deadline.
struct BlackjackManageView: View {
    @Environment(AppModel.self) private var appModel
    let leagueId: String
    let onChanged: @MainActor () async -> Void

    @State private var manage: Blackjack.Manage?
    @State private var loadError: APIError?
    @State private var actionError: APIError?
    @State private var acting = false
    @State private var confirming: Confirmation?
    @State private var editing = false
    @State private var removing: Removal?
    @State private var reason = ""

    /// A change that needs a second tap.
    struct Confirmation: Identifiable {
        let title: String
        let message: String
        let button: String
        var destructive = true
        let action: Blackjack.ManageAction
        var id: String { title }
    }

    /// Taking someone out, which needs a reason.
    struct Removal: Identifiable {
        let member: Blackjack.Manage.Member
        let action: Blackjack.Manage.MemberAction
        var id: String { member.id }
        var blocking: Bool { action == .block }
    }

    private var repository: BlackjackRepository { appModel.blackjack.repository }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                if let manage {
                    if let actionError { ErrorBanner(copy: ErrorCopy(actionError)) }
                    content(manage)
                        .disabled(acting)
                } else if let loadError {
                    BlackjackFailureView(error: loadError) { Task { await load() } }
                } else {
                    SkeletonCards(caption: "Opening the organiser's screen…", count: 3)
                }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .toolkitScreen()
        .navigationTitle("Manage")
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .alert(
            confirming?.title ?? "",
            isPresented: Binding(get: { confirming != nil }, set: { if !$0 { confirming = nil } }),
            presenting: confirming
        ) { item in
            Button(item.button, role: item.destructive ? .destructive : nil) { Task { await act(item.action) } }
            Button(item.destructive ? "Keep it" : "Not now", role: .cancel) {}
        } message: { item in
            Text(item.message)
        }
        .alert(
            removing.map { "\($0.blocking ? "Block" : "Remove") \($0.member.name)?" } ?? "",
            isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
            presenting: removing
        ) { item in
            TextField("Reason", text: $reason)
            Button(item.blocking ? "Block" : "Remove", role: .destructive) {
                Task { await act(.member(item.member.id, item.action, reason: reason.trimmed)) }
            }
            .disabled(reason.trimmed.isEmpty)
            Button("Keep", role: .cancel) {}
        } message: { item in
            Text(item.blocking
                ? "Their hands come out and they can't rejoin. The reason is kept in the league's list of changes."
                : "Their hands come out. They can rejoin with a live invite. The reason is kept in the league's list of changes.")
        }
        .sheet(isPresented: $editing) {
            if let details = manage?.details {
                BlackjackDetailsSheet(leagueId: leagueId, details: details) { saved in
                    manage = saved
                    await onChanged()
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ manage: Blackjack.Manage) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.xs) {
            Text(manage.name)
                .font(.title2.weight(.bold))
                .foregroundStyle(ToolkitColor.primaryText)
                .accessibilityAddTraits(.isHeader)
            BlackjackNote(manage.stage)
        }
        if let result = manage.result { self.result(result) }
        invite(manage)
        members(manage)
        settings(manage)
        if !manage.log.isEmpty {
            SectionLabel(text: "What's happened")
            BlackjackUpdates(updates: manage.log)
        }
    }

    @ViewBuilder
    private func result(_ result: Blackjack.Manage.Result) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                Text(result.title)
                    .font(.headline)
                    .foregroundStyle(ToolkitColor.primaryText)
                if let text = result.text { BlackjackNote(text) }
                if let publish = result.publish {
                    Button("Publish the result") {
                        confirming = Confirmation(
                            title: "Publish the result?", message: "Everyone in the league sees it. Only support can reopen it.",
                            button: "Publish", destructive: false, action: .publish(publish))
                    }
                    .buttonStyle(ToolkitPrimaryButtonStyle())
                }
                if let announcement = result.announcement {
                    ShareLink(item: announcement) { Label("Share the result", systemImage: "square.and.arrow.up") }
                        .buttonStyle(ToolkitSecondaryButtonStyle())
                }
            }
        }
    }

    @ViewBuilder
    private func invite(_ manage: Blackjack.Manage) -> some View {
        if manage.invite != nil || manage.inviteNote != nil {
            SectionLabel(text: "Invite people")
            ToolkitCard {
                VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                    if let invite = manage.invite {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Code")
                                .font(.caption)
                                .foregroundStyle(ToolkitColor.secondaryText)
                            Text(invite.code)
                                .font(.title2.weight(.bold).monospaced())
                                .foregroundStyle(ToolkitColor.primaryText)
                                .textSelection(.enabled)
                                .speechSpellsOutCharacters()
                        }
                        .accessibilityElement(children: .combine)
                        ShareLink(item: invite.message) { Label("Share the invite", systemImage: "square.and.arrow.up") }
                            .buttonStyle(ToolkitPrimaryButtonStyle())
                    }
                    if let note = manage.inviteNote { BlackjackNote(note) }
                    if manage.owner && manage.open {
                        quiet(manage.invite == nil && manage.inviteNote != nil ? "Make a new invite" : "Replace the invite") {
                            confirming = Confirmation(
                                title: "Make a new invite?", message: "The current link and code will stop working. People who've already joined stay in.",
                                button: "Make a new one", action: .replaceInvite)
                        }
                        if manage.invite != nil {
                            quiet("Close joining") {
                                confirming = Confirmation(
                                    title: "Close joining?", message: "The current link and code will stop working. People who've already joined stay in.",
                                    button: "Close joining", action: .closeJoining)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func members(_ manage: Blackjack.Manage) -> some View {
        SectionLabel(text: "People")
        BlackjackNote([manage.entered, manage.privacy].compactMap { $0 }.joined(separator: " "))
        if let reminder = manage.reminder {
            ShareLink(item: reminder.message) { Label(reminder.title, systemImage: "bell") }
                .buttonStyle(ToolkitSecondaryButtonStyle())
        }
        LazyVStack(spacing: 0) {
            ForEach(Array(manage.members.enumerated()), id: \.element.id) { index, member in
                if index > 0 { RowDivider() }
                HStack(spacing: ToolkitSpace.md) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(member.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(ToolkitColor.primaryText)
                        FactLine(member.status)
                            .font(.caption)
                            .foregroundStyle(member.waiting ? ToolkitColor.warning : ToolkitColor.secondaryText)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                    memberMenu(member)
                }
                .padding(.horizontal, 15)
                .padding(.vertical, ToolkitSpace.xs)
                .frame(minHeight: 56)
            }
        }
        .toolkitCard()
        .clipShape(RoundedRectangle(cornerRadius: ToolkitRadius.card))
    }

    @ViewBuilder
    private func memberMenu(_ member: Blackjack.Manage.Member) -> some View {
        // An action this version doesn't know is left out.
        let actions = member.actions.filter { $0 != .unknown }
        if !actions.isEmpty {
            Menu {
                ForEach(actions, id: \.self) { action in
                    Button(action.label, role: action == .remove || action == .block ? .destructive : nil) {
                        choose(action, for: member)
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundStyle(ToolkitColor.link)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Options for \(member.name)")
        }
    }

    private func choose(_ action: Blackjack.Manage.MemberAction, for member: Blackjack.Manage.Member) {
        switch action {
        case .remove, .block:
            reason = ""
            removing = Removal(member: member, action: action)
        case .unblock, .offerAdmin, .revokeAdmin:
            Task { await act(.member(member.id, action)) }
        case .unknown:
            break
        }
    }

    @ViewBuilder
    private func settings(_ manage: Blackjack.Manage) -> some View {
        CardGroup {
            if manage.details != nil {
                LinkRow(title: "Edit details", detail: "Name, description, prize note and colour.", systemImage: "pencil") { editing = true }
                RowDivider()
            }
            if let url = URL(string: manage.web.url) {
                Link(destination: url) {
                    LinkRowLabel(title: "More on the website", detail: manage.web.text, systemImage: "safari")
                }
                .buttonStyle(.plain)
            }
            if manage.canCancel {
                RowDivider()
                LinkRow(title: "Cancel this season", detail: "Ends it before it starts.", systemImage: "xmark.octagon") {
                    confirming = Confirmation(title: "Cancel this season?", message: "This closes the invite and everyone's hands. You can start again with different rules.",
                                              button: "Cancel the season", action: .cancel)
                }
            }
        }
    }

    private func quiet(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ToolkitColor.link)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func load() async {
        do {
            manage = try await repository.manage(leagueId)
            loadError = nil
            actionError = nil
        } catch let error as APIError {
            if manage == nil { loadError = error } else { actionError = error }
        } catch {}
    }

    private func act(_ action: Blackjack.ManageAction) async {
        guard !acting else { return }
        acting = true
        actionError = nil
        defer { acting = false }
        do {
            manage = try await repository.manage(leagueId, action)
            await onChanged()
        } catch let error as APIError {
            actionError = error
        } catch {}
    }
}

private struct BlackjackDetailsSheet: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    let leagueId: String
    let onSaved: @MainActor (Blackjack.Manage) async -> Void

    @State private var name: String
    @State private var description: String
    @State private var prizeNote: String
    @State private var accent: Blackjack.Accent
    @State private var saving = false
    @State private var error: APIError?

    init(leagueId: String, details: Blackjack.Manage.Details, onSaved: @escaping @MainActor (Blackjack.Manage) async -> Void) {
        self.leagueId = leagueId
        self.onSaved = onSaved
        _name = State(initialValue: details.name)
        _description = State(initialValue: details.description)
        _prizeNote = State(initialValue: details.prizeNote)
        _accent = State(initialValue: details.accent)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("League name", text: $name)
                    TextField("About the league", text: $description, axis: .vertical)
                    TextField("Prize note", text: $prizeNote, axis: .vertical)
                    Picker("Colour", selection: $accent) {
                        ForEach(Blackjack.Accent.allCases) { Text($0.label).tag($0) }
                    }
                }
                .listRowBackground(ToolkitColor.surface)
                if let error {
                    ErrorBanner(copy: ErrorCopy(error))
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }
            }
            .toolkitScreen()
            .navigationTitle("Edit details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(saving || name.trimmed.isEmpty)
                }
            }
        }
    }

    private func save() async {
        saving = true
        error = nil
        defer { saving = false }
        do {
            let saved = try await appModel.blackjack.repository.manage(leagueId, .details(
                name: name.trimmed, description: description.trimmed, prizeNote: prizeNote.trimmed, accent: accent))
            await onSaved(saved)
            dismiss()
        } catch let failure as APIError {
            error = failure
        } catch {}
    }
}
