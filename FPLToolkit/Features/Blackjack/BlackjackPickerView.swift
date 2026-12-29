import SwiftUI

/// Choosing a hand's four players. Every tap is kept as a draft on the server, which answers with
/// who else fits the league's rules; nothing counts until it's submitted.
struct BlackjackPickerView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    let leagueId: String
    let handNo: Int
    /// Runs after a hand goes in, so the league behind is up to date.
    let onSubmitted: @MainActor () async -> Void

    @State private var picker: Blackjack.Picker?
    @State private var check: Blackjack.Check?
    @State private var chosen: [Int] = []
    /// The player being replaced, when all four are chosen.
    @State private var swapping: Int?
    @State private var query = ""
    @State private var clubId: Int?
    @State private var position: String?
    @State private var loadError: APIError?
    @State private var draftError: APIError?
    @State private var submitError: APIError?
    @State private var saveTask: Task<Void, Never>?
    @State private var changes = 0
    @State private var submitting = false
    /// One per set of four, so a retry after a lost answer isn't a second submission.
    @State private var requestKey = UUID()
    @State private var receipt: Blackjack.Receipt?

    private var repository: BlackjackRepository { appModel.blackjack.repository }

    /// The server has checked exactly what's on screen.
    private var checked: Bool { check?.players == chosen }

    var body: some View {
        Group {
            if let receipt {
                done(receipt)
            } else if let picker {
                list(picker)
            } else {
                ScrollView {
                    Group {
                        if let loadError {
                            BlackjackFailureView(error: loadError) { Task { await load() } }
                        } else {
                            SkeletonCards(caption: "Getting the players…", count: 3)
                        }
                    }
                    .padding(ToolkitSpace.page)
                }
            }
        }
        .toolkitScreen()
        .navigationTitle(picker?.title ?? "Your hand")
        .navigationBarTitleDisplayMode(.inline)
        .task { if picker == nil { await load() } }
    }

    private func list(_ picker: Blackjack.Picker) -> some View {
        let players = shown(picker)
        // With the keyboard up, your four and the submit bar would hide every result.
        let searching = !query.trimmed.isEmpty
        return List {
            if !searching {
                Section {
                    VStack(alignment: .leading, spacing: ToolkitSpace.md) {
                        BlackjackNote(picker.rules)
                        slots(picker)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
                .listRowBackground(ToolkitColor.surface)
            }

            Section {
                filters(picker)
                ForEach(players) { row($0) }
                if players.isEmpty { BlackjackNote("No players match.") }
            } header: {
                Text(swapping.flatMap { name($0, picker) }.map { "Swap \($0) for" } ?? "Players")
            }
            .listRowBackground(ToolkitColor.surface)
        }
        .listStyle(.insetGrouped)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search players")
        .autocorrectionDisabled()
        .safeAreaInset(edge: .bottom) { if !searching { submitBar } }
    }

    // MARK: Your four

    private func slots(_ picker: Blackjack.Picker) -> some View {
        VStack(spacing: ToolkitSpace.sm) {
            ForEach(0..<4, id: \.self) { index in
                if index < chosen.count, let player = picker.players.first(where: { $0.id == chosen[index] }) {
                    filled(player)
                } else if index < chosen.count {
                    // Chosen before, but not in this season's list any more.
                    slot { Text("Player no longer listed") } trailing: { removeButton(chosen[index], name: "this player") }
                } else {
                    slot { Text("Empty").foregroundStyle(ToolkitColor.secondaryText) } trailing: { EmptyView() }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Place \(index + 1) is empty")
                }
            }
        }
    }

    private func filled(_ player: Blackjack.Picker.Player) -> some View {
        slot(selected: swapping == player.id) {
            VStack(alignment: .leading, spacing: 2) {
                Text(player.name)
                    .font(.subheadline.weight(.semibold))
                FactLine("\(player.clubShort) · \(player.position)")
                    .font(.caption)
                    .foregroundStyle(ToolkitColor.secondaryText)
            }
            .accessibilityElement(children: .combine)
        } trailing: {
            if chosen.count == 4 {
                Button { swapping = swapping == player.id ? nil : player.id } label: {
                    Text(swapping == player.id ? "Cancel" : "Swap")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ToolkitColor.link)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(swapping == player.id ? "Cancel swapping \(player.name)" : "Swap \(player.name)")
            }
            removeButton(player.id, name: player.name)
        }
    }

    private func slot<Name: View, Trailing: View>(
        selected: Bool = false, @ViewBuilder name: () -> Name, @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(spacing: ToolkitSpace.sm) {
            name().frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .foregroundStyle(ToolkitColor.primaryText)
        .padding(.horizontal, ToolkitSpace.md)
        .padding(.vertical, ToolkitSpace.xs)
        .frame(minHeight: 52)
        .background(ToolkitColor.raised, in: RoundedRectangle(cornerRadius: ToolkitRadius.pill))
        .overlay(RoundedRectangle(cornerRadius: ToolkitRadius.pill)
            .strokeBorder(selected ? ToolkitColor.accent : ToolkitColor.border, lineWidth: selected ? 2 : 1))
    }

    private func removeButton(_ id: Int, name: String) -> some View {
        Button {
            swapping = nil
            change(to: chosen.filter { $0 != id })
        } label: {
            Image(systemName: "xmark")
                .font(.footnote.weight(.bold))
                .foregroundStyle(ToolkitColor.secondaryText)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove \(name)")
    }

    // MARK: The list

    private func filters(_ picker: Blackjack.Picker) -> some View {
        // The positions there are, in the order the players came.
        let positions = picker.players.map(\.position).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }
        return FlowLayout(spacing: ToolkitSpace.sm) {
            Menu {
                Picker("Club", selection: $clubId) {
                    Text("All clubs").tag(Int?.none)
                    ForEach(picker.clubs) { Text($0.name).tag(Int?.some($0.id)) }
                }
            } label: {
                FilterChipLabel(text: picker.clubs.first { $0.id == clubId }?.name ?? "All clubs", active: clubId != nil, menu: true)
            }
            Menu {
                Picker("Position", selection: $position) {
                    Text("All positions").tag(String?.none)
                    ForEach(positions, id: \.self) { Text($0).tag(String?.some($0)) }
                }
            } label: {
                FilterChipLabel(text: position ?? "All positions", active: position != nil, menu: true)
            }
        }
        .buttonStyle(.plain)
    }

    private func shown(_ picker: Blackjack.Picker) -> [Blackjack.Picker.Player] {
        let words = query.trimmed
        return picker.players.filter { player in
            (clubId == nil || player.clubId == clubId)
                && (position == nil || player.position == position)
                && (words.isEmpty || player.name.localizedStandardContains(words)
                    || player.fullName.localizedStandardContains(words) || player.club.localizedStandardContains(words))
        }
    }

    private func row(_ player: Blackjack.Picker.Player) -> some View {
        let full = chosen.count >= 4 && swapping == nil
        let reason = chosen.contains(player.id) ? "In your hand" : check?.reason(player.id, swapping: swapping)
        return Button { choose(player.id) } label: {
            HStack(spacing: ToolkitSpace.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(player.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(reason == nil ? ToolkitColor.primaryText : ToolkitColor.secondaryText)
                    FactLine([player.clubShort, player.position, player.last].compactMap { $0 }.joined(separator: " · "))
                        .foregroundStyle(ToolkitColor.secondaryText)
                    if let news = player.news { Text(news).foregroundStyle(ToolkitColor.warning) }
                    if let reason { Text(reason).foregroundStyle(ToolkitColor.secondaryText) }
                }
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if reason == nil && !full {
                    Image(systemName: swapping == nil ? "plus.circle" : "arrow.left.arrow.right.circle")
                        .font(.title3)
                        .foregroundStyle(ToolkitColor.link)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .disabled(reason != nil || full || submitting)
    }

    // MARK: Submitting

    private var submitBar: some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            if let submitError { ErrorBanner(copy: ErrorCopy(submitError)) }
            if submitError?.code == .handConflict {
                Button("Load the latest hand") { Task { await load() } }
                    .buttonStyle(ToolkitSecondaryButtonStyle())
            }
            if let draftError {
                // The rules were checked for an earlier four, so nothing below may be trusted.
                InlineNotice(text: "\(ErrorCopy(draftError).title). Your last change isn't saved.")
                Button("Save again") { change(to: chosen) }
                    .buttonStyle(ToolkitSecondaryButtonStyle())
            } else if let check {
                if checked {
                    ForEach(check.problems, id: \.self) { BlackjackNotice(tone: .warn, text: $0) }
                }
                Text(checked ? check.progress : "Saving your draft…")
                    .font(.footnote)
                    .foregroundStyle(ToolkitColor.secondaryText)
                if checked, let note = check.note {
                    Text(note)
                        .font(.footnote)
                        .foregroundStyle(ToolkitColor.secondaryText)
                }
                Button(submitting ? "Submitting…" : check.submitLabel) { Task { await submit(check) } }
                    .buttonStyle(ToolkitPrimaryButtonStyle())
                    .disabled(!checked || !check.canSubmit || submitting)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, ToolkitSpace.page)
        .padding(.vertical, ToolkitSpace.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(ToolkitColor.nav)
    }

    private func done(_ receipt: Blackjack.Receipt) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                BlackjackMessageCard(title: receipt.receipt, text: receipt.detail)
                Button("Done") { dismiss() }
                    .buttonStyle(ToolkitPrimaryButtonStyle())
            }
            .padding(ToolkitSpace.page)
        }
    }

    private func name(_ id: Int, _ picker: Blackjack.Picker) -> String? {
        picker.players.first { $0.id == id }?.name
    }

    // MARK: Changes

    private func choose(_ id: Int) {
        // Back to your four, with the new player in.
        query = ""
        if let old = swapping {
            swapping = nil
            change(to: chosen.map { $0 == old ? id : $0 })
        } else if chosen.count < 4 {
            change(to: chosen + [id])
        }
    }

    /// Shows the change at once and saves it. Saves run one after another, and one that a newer
    /// tap has replaced is skipped, so an older draft never lands on top of a newer one.
    private func change(to players: [Int]) {
        chosen = players
        requestKey = UUID()
        submitError = nil
        draftError = nil
        changes += 1
        let mine = changes
        let previous = saveTask
        saveTask = Task {
            await previous?.value
            guard mine == changes else { return }
            do {
                let answer = try await repository.saveDraft(leagueId, hand: handNo, players: players)
                if mine == changes { check = answer }
            } catch let error as APIError {
                if mine == changes { draftError = error }
            } catch {}
        }
    }

    private func load() async {
        loadError = nil
        do {
            let found = try await repository.picker(leagueId, hand: handNo)
            picker = found
            check = found.check
            chosen = found.check.players
            swapping = nil
            draftError = nil
            submitError = nil
            requestKey = UUID()
        } catch let error as APIError {
            if picker == nil { loadError = error } else { submitError = error }
        } catch {}
    }

    private func submit(_ check: Blackjack.Check) async {
        submitting = true
        submitError = nil
        defer { submitting = false }
        do {
            receipt = try await repository.submit(leagueId, hand: handNo, .init(
                players: chosen, revision: check.revision, requestKey: requestKey.uuidString.lowercased()))
            await onSubmitted()
        } catch let error as APIError {
            submitError = error
        } catch {}
    }
}
