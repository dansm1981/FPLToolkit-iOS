import SwiftUI

/// The star (shortlist) and "+" (the plan last opened in the Planner), for any list of players.
struct PlayerQuickActions: View {
    /// What "+" did, for the screen to show.
    enum Outcome: Equatable {
        case added(String), failed(String)
    }

    @Environment(AppModel.self) private var appModel
    let playerId: Int
    let name: String
    @Binding var outcome: Outcome?
    @State private var adding = false

    var body: some View {
        let starred = appModel.isStarred(playerId)
        Button {
            Task { await appModel.toggleStar(playerId) }
        } label: {
            Image(systemName: starred ? "star.fill" : "star")
                .font(.body)
                .foregroundStyle(starred ? ToolkitColor.accent : ToolkitColor.secondaryText)
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(starred ? "Remove \(name) from your shortlist" : "Add \(name) to your shortlist")

        if LastDraft.id != nil {
            Button {
                Task { await add() }
            } label: {
                Group {
                    if adding { ProgressView() } else { Image(systemName: "plus.circle") }
                }
                .font(.body)
                .foregroundStyle(ToolkitColor.link)
                .frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .disabled(adding)
            .accessibilityLabel("Add \(name) to \(LastDraft.name ?? "your draft")")
        }
    }

    /// Adds the player to the last-opened draft in the next gameweek, the way the website's "+" does.
    private func add() async {
        guard let draftId = LastDraft.id else { return }
        let gameweek = appModel.bootstrap?.value.gameweek
        let gw = gameweek?.next?.id ?? (gameweek.map { $0.locked + 1 } ?? 1)
        adding = true
        outcome = nil
        defer { adding = false }
        do {
            _ = try await appModel.plannerRepository.apply(.pick(playerId, replacing: nil, gw: gw), to: draftId)
            appModel.planEdits += 1
            outcome = .added("Added \(name) to \(LastDraft.name ?? "your draft") for GW\(gw).")
        } catch let error as APIError {
            outcome = .failed("\(name) wasn't added: \(ErrorCopy(error).message)")
        } catch {}
    }

    static var footnote: String {
        let star = "The star adds a player to your shortlist, and shortlisted players are watched for alerts."
        return LastDraft.name.map { "\(star) + adds the player to \u{201C}\($0)\u{201D}, the draft you last opened." } ?? star
    }
}

/// What "+" did, and why a star didn't stick.
struct PlayerQuickActionsNotice: View {
    @Environment(AppModel.self) private var appModel
    let outcome: PlayerQuickActions.Outcome?

    var body: some View {
        switch outcome {
        case .added(let text)?:
            Label(text, systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ToolkitColor.positive)
                .fixedSize(horizontal: false, vertical: true)
        case .failed(let text)?:
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline)
                .foregroundStyle(ToolkitColor.warning)
                .fixedSize(horizontal: false, vertical: true)
        case nil: EmptyView()
        }
        if let error = appModel.starError {
            ErrorBanner(copy: ErrorCopy(title: "Your shortlist wasn't changed", message: error.message, canRetry: error.canRetry))
        }
    }
}

/// A figure to show or sort by, from the insights columns or the screener's metrics.
struct FigureChoice: Identifiable, Hashable {
    let key: String
    let label: String
    /// What it means, when the label is short.
    var detail: String?
    let group: String
    var id: String { key }

    /// The choices under their groups, in the server's order.
    static func grouped(_ choices: [FigureChoice]) -> [(group: String, choices: [FigureChoice])] {
        var out: [(group: String, choices: [FigureChoice])] = []
        for choice in choices {
            if let i = out.firstIndex(where: { $0.group == choice.group }) { out[i].choices.append(choice) }
            else { out.append((choice.group, [choice])) }
        }
        return out
    }
}

/// Sort by any figure, in a submenu a group, highest or lowest first.
struct FigureSortMenu: View {
    let choices: [FigureChoice]
    let sort: String
    let ascending: Bool
    let onSort: (String) -> Void
    let onOrder: (Bool) -> Void

    var body: some View {
        Menu {
            ForEach(FigureChoice.grouped(choices), id: \.group) { group in
                Menu(group.group) {
                    Picker(group.group, selection: Binding(get: { sort }, set: { onSort($0) })) {
                        ForEach(group.choices) { Text($0.label).tag($0.key) }
                    }
                }
            }
            Picker("Order", selection: Binding(get: { ascending }, set: { onOrder($0) })) {
                Text("Highest first").tag(false)
                Text("Lowest first").tag(true)
            }
        } label: {
            FilterChipLabel(text: label, active: false, menu: true)
        }
        .accessibilityLabel("Sort by \(label)")
    }

    private var label: String {
        "\(choices.first { $0.key == sort }?.label ?? sort), \(ascending ? "lowest" : "highest") first"
    }
}

/// Which figures a list shows: the presets, then every figure with a tick.
struct FigureColumnsSheet: View {
    @Environment(\.dismiss) private var dismiss
    let choices: [FigureChoice]
    var presets: [(label: String, columns: [String])] = []
    let maxColumns: Int
    let initial: [String]
    let onDone: ([String]) -> Void
    @State private var chosen: [String] = []

    var body: some View {
        NavigationStack {
            List {
                if !presets.isEmpty {
                    Section("Ready-made") {
                        ForEach(presets, id: \.label) { preset in
                            row(preset.label, detail: nil, on: chosen == preset.columns) { chosen = preset.columns }
                        }
                    }
                    .listRowBackground(ToolkitColor.surface)
                }
                ForEach(FigureChoice.grouped(choices), id: \.group) { group in
                    Section(group.group) {
                        ForEach(group.choices) { choice in
                            let on = chosen.contains(choice.key)
                            row(choice.label, detail: choice.detail, on: on) { toggle(choice.key) }
                                .disabled(on ? chosen.count == 1 : chosen.count >= maxColumns)
                        }
                    }
                    .listRowBackground(ToolkitColor.surface)
                }
            }
            .scrollContentBackground(.hidden)
            .toolkitScreen()
            .navigationTitle("Figures: \(chosen.count) of \(maxColumns)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onDone(chosen)
                        dismiss()
                    }
                }
            }
        }
        .onAppear { chosen = initial }
    }

    private func toggle(_ key: String) {
        if let i = chosen.firstIndex(of: key) { chosen.remove(at: i) } else { chosen.append(key) }
    }

    private func row(_ title: String, detail: String?, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: ToolkitSpace.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundStyle(ToolkitColor.primaryText)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(ToolkitColor.secondaryText)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: ToolkitSpace.sm)
                if on {
                    Image(systemName: "checkmark")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(ToolkitColor.link)
                        .accessibilityHidden(true)
                }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// A player with the sort figure on the right and the chosen figures as chips. Words too long for a
/// chip (opponents) get a line of their own.
struct FigurePlayerRow: View {
    struct Figure: Hashable {
        let label: String
        let display: String
    }

    let playerId: Int
    let player: PlayerSummary?
    let main: Figure
    let others: [Figure]

    var body: some View {
        let long = others.filter { $0.display.count > 12 }
        let chips = others.filter { $0.display.count <= 12 }
        MarketPlayerRow(
            playerId: playerId, player: player, details: [player.map { Format.price($0.price) }].compactMap { $0 },
            extra: long.isEmpty ? nil : long.map { "\($0.label): \($0.display)" }.joined(separator: "\n"),
            chips: chips.map { RowChip(text: "\($0.label) \($0.display)") },
            trailing: main.display, trailingChip: RowChip(text: main.label),
            spoken: ([player?.webName ?? "Player", "\(main.label) \(main.display)"] + others.map { "\($0.label) \($0.display)" })
                .joined(separator: ", "),
            roomy: true)
    }
}
