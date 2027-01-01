import SwiftUI

/// The website's player comparison (/compare/players): up to six players, every figure, the best of
/// each marked. The players are kept on this device. The server formats and judges the figures.
struct PlayerCompareView: View {
    nonisolated static let maxPlayers = 6

    @Environment(AppModel.self) private var appModel
    @Environment(\.dynamicTypeSize) private var typeSize
    let entryId: Int?
    /// Players to open with, in place of the ones kept (the screener's top six).
    var starting: [Int]?
    /// A player to add to the ones kept (from his page); the oldest makes way when it's full.
    var including: Int?
    @AppStorage("playerCompareIds") private var stored = ""
    @State private var started = false
    @State private var adding = false
    @State private var table = ResearchTable<PlayerComparison>()

    private var ids: [Int] { stored.split(separator: ",").compactMap { Int($0) } }

    private func setIds(_ list: [Int]) {
        stored = list.prefix(Self.maxPlayers).map(String.init).joined(separator: ",")
    }

    var body: some View {
        ScrollView {
            // At the large sizes every figure names its players, and six names would hide the figures.
            LazyVStack(alignment: .leading, spacing: ToolkitSpace.lg, pinnedViews: typeSize.stacksRows ? [] : .sectionHeaders) {
                addButton
                if ids.isEmpty {
                    RivalNote(text: "Add two or more players to see every figure side by side, from price and points to DEFCON, fixtures and projections.")
                } else {
                    ResearchTableView(table: table, caption: "Comparing players…", retry: reload) { _ in EmptyView() }
                    if let data = shown { comparison(data) }
                }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .refreshable { await table.refresh() }
        .toolkitScreen()
        .navigationTitle("Compare players")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !ids.isEmpty {
                ToolbarItem(placement: .topBarTrailing) { Button("Clear") { setIds([]) } }
            }
        }
        .onAppear {
            guard !started else { return }
            started = true
            if let starting { setIds(starting) }
            if let including, !ids.contains(including) { setIds(ids.suffix(Self.maxPlayers - 1) + [including]) }
        }
        .task(id: ids) { await load() }
        .sheet(isPresented: $adding) {
            AddPlayerSheet(entryId: entryId, chosen: Set(ids), addHint: "Adds to the comparison",
                           chosenHint: "Already in the comparison") { player in
                guard ids.count < Self.maxPlayers, !ids.contains(player.id) else { return }
                setIds(ids + [player.id])
            }
        }
    }

    private func reload() { Task { await load() } }

    private func load() async {
        guard !ids.isEmpty else { return }
        await table.load(appModel.playerToolsRepository.compare(ids))
    }

    /// The comparison on screen; the last one stays up while a new one loads.
    private var shown: PlayerComparison? { (table.current?.loaded ?? table.previous)?.value }

    private var addButton: some View {
        let full = ids.count >= Self.maxPlayers
        return Button { adding = true } label: {
            Label(full ? "Six players chosen" : "Add player", systemImage: full ? "checkmark.circle" : "plus.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(full ? ToolkitColor.secondaryText : ToolkitColor.link)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .disabled(full)
        .accessibilityHint(full ? "Remove one to add another" : "Adds a player to the comparison, up to six")
    }

    private func name(_ id: Int, _ data: PlayerComparison) -> String { data.player(id)?.webName ?? "Player \(id)" }

    /// The players stay at the top while the figures scroll under them. At the large text sizes six
    /// columns can't hold a name, so each figure lists its players instead.
    @ViewBuilder private func comparison(_ data: PlayerComparison) -> some View {
        Section {
            ForEach(data.sections) { section($0, data) }
            EliteNote(text: "The best figure in each row is in bold, with a dot. These players are kept on this device.")
        } header: {
            header(data)
        }
    }

    private func header(_ data: PlayerComparison) -> some View {
        Group {
            if typeSize.stacksRows {
                FlowLayout(spacing: 8) {
                    ForEach(data.playerIds, id: \.self) { removeChip($0, data) }
                }
            } else {
                HStack(alignment: .top, spacing: 4) {
                    ForEach(data.playerIds, id: \.self) { id in
                        Button { appModel.router.openPlayer(id) } label: {
                            VStack(spacing: 4) {
                                PlayerPhoto(path: data.player(id)?.photo, clubId: data.player(id)?.clubId, size: 32)
                                Text(name(id, data))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(ToolkitColor.primaryText)
                                    .multilineTextAlignment(.center)
                                    .lineLimit(2)
                                    .minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(name(id, data))
                        .accessibilityHint("Opens the player")
                        .accessibilityAction(named: "Remove from the comparison") { remove(id) }
                        .contextMenu {
                            Button("Remove from the comparison", systemImage: "xmark", role: .destructive) { remove(id) }
                        }
                    }
                }
                .padding(.horizontal, ToolkitSpace.md)
            }
        }
        .padding(.vertical, ToolkitSpace.sm)
        .frame(maxWidth: .infinity)
        .background(ToolkitColor.canvas)
    }

    private func removeChip(_ id: Int, _ data: PlayerComparison) -> some View {
        Button { remove(id) } label: {
            HStack(spacing: 6) {
                Text(name(id, data))
                Image(systemName: "xmark").font(.caption2.weight(.bold)).accessibilityHidden(true)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(ToolkitColor.primaryText)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(ToolkitColor.raised, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Remove \(name(id, data))")
    }

    private func remove(_ id: Int) { setIds(ids.filter { $0 != id }) }

    private func section(_ section: PlayerComparison.Section, _ data: PlayerComparison) -> some View {
        VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
            SectionLabel(text: section.title)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(section.rows.enumerated()), id: \.element.id) { index, row in
                    if index > 0 { Divider().overlay(ToolkitColor.border) }
                    figureRow(row, data)
                }
            }
            .padding(.horizontal, ToolkitSpace.md)
            .padding(.vertical, ToolkitSpace.xs)
            .toolkitCard()
            if let detail = section.detail { EliteNote(text: detail) }
        }
    }

    private func figureRow(_ row: PlayerComparison.Row, _ data: PlayerComparison) -> some View {
        let pairs = Array(zip(data.playerIds, row.values))
        // Words (clubs, opponents) and six-figure counts don't fit a sixth of the screen; the best has a dot too.
        let listed = typeSize.stacksRows
            || row.values.contains { $0.display.count + ($0.best ? 2 : 0) > (pairs.count > 4 ? 7 : 10) }
        return VStack(alignment: .leading, spacing: 4) {
            Text(row.label)
                .font(.caption)
                .foregroundStyle(ToolkitColor.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
            if listed {
                ForEach(pairs, id: \.0) { id, value in
                    HStack(alignment: .firstTextBaseline, spacing: ToolkitSpace.sm) {
                        Text(name(id, data))
                            .foregroundStyle(ToolkitColor.secondaryText)
                        Spacer(minLength: ToolkitSpace.sm)
                        figure(value)
                            .multilineTextAlignment(.trailing)
                    }
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                HStack(spacing: 4) {
                    ForEach(pairs, id: \.0) { _, value in
                        figure(value)
                            .font(.subheadline.monospacedDigit())
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .padding(.vertical, ToolkitSpace.sm)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([row.label] + pairs.map { "\(name($0, data)) \($1.display)\($1.best ? ", best" : "")" }).joined(separator: ", "))
    }

    private func figure(_ value: PlayerComparison.Value) -> some View {
        Text(value.best ? "\(value.display)\u{00A0}•" : value.display)
            .fontWeight(value.best ? .bold : .regular)
            .foregroundStyle(value.best ? ToolkitColor.positive : ToolkitColor.primaryText)
    }
}
