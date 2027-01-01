import SwiftUI

/// Best eleven (the website's "My team" on /projections): the line-up, bench order and armbands
/// that project the most points, from your FPL team or one of your plans. A plan can take it in one
/// tap. The server picks it and writes the words.
struct BestElevenView: View {
    enum Source: Hashable {
        case team(Int)
        case draft(String)
    }

    @Environment(AppModel.self) private var appModel
    /// The FPL team, when one is connected.
    let entryId: Int?
    /// The plan that opened this, so saving updates it and can be undone there.
    var model: DraftModel?

    @State private var source: Source?
    @State private var gw: Int?
    @State private var plans: [PlannerDraftSummary] = []
    @State private var plansLoaded = false
    @State private var table = ResearchTable<BestEleven>()
    @State private var saving = false
    @State private var saved: String?
    @State private var saveError: ErrorCopy?

    private struct Options: Hashable {
        let source: Source?
        let gw: Int?
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: ToolkitSpace.lg) {
                if source == nil && plansLoaded {
                    RivalNote(text: "Add your FPL team or start a plan in the Planner, and its best eleven shows here.")
                } else {
                    controls
                    ResearchTableView(table: table, caption: "Picking the best eleven…", retry: reload) { content($0) }
                }
            }
            .padding(.horizontal, ToolkitSpace.page)
            .padding(.bottom, ToolkitSpace.section)
        }
        .refreshable { await table.refresh() }
        .toolkitScreen()
        .navigationTitle("Best eleven")
        .navigationBarTitleDisplayMode(.inline)
        .task { await start() }
        .task(id: Options(source: source, gw: gw)) { await load() }
    }

    private func start() async {
        guard !plansLoaded else { return }
        if let model {
            gw = model.draft?.gw
            source = .draft(model.id)
        } else if let entryId {
            source = .team(entryId)
        }
        let list = Resource(appModel.plannerRepository.list)
        await list.load()
        plans = list.loaded?.value.drafts ?? []
        if source == nil, let first = plans.first { source = .draft(first.id) }
        plansLoaded = true
    }

    private func reload() { Task { await load() } }

    private func load() async {
        switch source {
        case .team(let id)?:
            await table.load(appModel.playerToolsRepository.bestEleven(entryId: id, gw: gw))
        case .draft(let id)?:
            await table.load(DraftBestElevenEndpoint(session: appModel.plannerRepository.session,
                                                     cache: appModel.plannerRepository.cache, draftId: id, gw: gw))
        case nil: break
        }
    }

    private var loaded: BestEleven? { (table.current?.loaded ?? table.previous)?.value }

    // MARK: Squad and gameweek

    private var controls: some View {
        FlowLayout(spacing: 8) {
            Menu {
                Picker("Squad", selection: Binding(get: { source }, set: { choose($0) })) {
                    if let entryId { Text("My FPL team").tag(Source?.some(.team(entryId))) }
                    ForEach(plans) { Text("Plan: \($0.name)").tag(Source?.some(.draft($0.id))) }
                }
            } label: {
                FilterChipLabel(text: sourceLabel, active: false, menu: true)
            }
            .accessibilityLabel("Squad: \(sourceLabel)")
            if let loaded, !loaded.gameweeks.isEmpty {
                Menu {
                    Picker("Gameweek", selection: Binding(get: { loaded.gw }, set: { choose(gameweek: $0) })) {
                        ForEach(loaded.gameweeks, id: \.self) { Text("Gameweek \($0)").tag($0) }
                    }
                } label: {
                    FilterChipLabel(text: "GW\(loaded.gw)", active: false, menu: true)
                }
                .accessibilityLabel("Gameweek \(loaded.gw)")
            }
        }
    }

    private func choose(_ new: Source?) {
        clearSaved()
        source = new
    }

    private func choose(gameweek: Int) {
        clearSaved()
        gw = gameweek
    }

    private func clearSaved() {
        saved = nil
        saveError = nil
    }

    private var sourceLabel: String {
        switch source {
        case .team?: "My FPL team"
        case .draft(let id)?: plans.first { $0.id == id }?.name ?? model?.draft?.name ?? loaded?.squad.name ?? "Plan"
        case nil: "Squad"
        }
    }

    // MARK: The eleven

    @ViewBuilder private func content(_ data: BestEleven) -> some View {
        if let eleven = data.eleven {
            ToolkitCard {
                VStack(alignment: .leading, spacing: ToolkitSpace.sm) {
                    NameFigureRow {
                        Text("GW\(data.gw) · \(eleven.formation)")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(ToolkitColor.primaryText)
                    } details: {
                        Text("Projected points, captain counted twice")
                            .font(.footnote)
                            .foregroundStyle(ToolkitColor.secondaryText)
                    } figure: {
                        Text(eleven.total.formatted(.number.precision(.fractionLength(1))))
                            .font(.title2.weight(.bold).monospacedDigit())
                            .foregroundStyle(ToolkitColor.primaryText)
                    }
                    .accessibilityElement(children: .combine)
                    Text(eleven.summary)
                        .foregroundStyle(ToolkitColor.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                    saveButton(data, eleven)
                }
            }
            list("Starting eleven", eleven.starters, data)
            list("Bench, in order", eleven.bench, data)
            EliteNote(text: data.shareNote)
        } else if let message = data.message {
            RivalNote(text: message)
        }
        if let note = data.squad.note { EliteNote(text: note) }
    }

    @ViewBuilder private func saveButton(_ data: BestEleven, _ eleven: BestEleven.Eleven) -> some View {
        if let saved {
            Label(saved, systemImage: "checkmark.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ToolkitColor.positive)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let saveError { ErrorBanner(copy: saveError) }
        if case .draft(let id)? = source, !eleven.alreadySet {
            Button {
                Task { await save(to: id, gw: data.gw) }
            } label: {
                if saving { ProgressView() } else { Text("Save to \(sourceLabel)") }
            }
            .buttonStyle(ToolkitPrimaryButtonStyle())
            .disabled(saving)
            .accessibilityHint("Sets this line-up, bench order and captain in the plan")
        }
    }

    private func save(to id: String, gw: Int) async {
        saving = true
        clearSaved()
        defer { saving = false }
        let action = PlannerAction.bestEleven(gw: gw)
        if let model, model.id == id {
            // Through the open plan, so it shows there and can be undone.
            if model.draft?.gw != gw { await model.show(gw: gw) }
            guard await model.apply(action) else {
                saveError = model.actionError
                return
            }
        } else {
            do {
                _ = try await appModel.plannerRepository.apply(action, to: id)
                appModel.planEdits += 1
            } catch let error as APIError {
                saveError = ErrorCopy(saving: error)
                return
            } catch { return }
        }
        saved = "Saved to \(sourceLabel) for GW\(gw)."
        await load()
    }

    private func list(_ title: String, _ rows: [BestEleven.Row], _ data: BestEleven) -> some View {
        MarketList(title: title, rows: rows, initial: 11) { row in
            var chips: [RowChip] = []
            if row.captain { chips.append(RowChip(text: "Captain", tone: .accent)) }
            if row.vice { chips.append(RowChip(text: "Vice-captain", tone: .accent)) }
            if let share = row.sharePct { chips.append(RowChip(text: "In my XI \(share)")) }
            if row.moved { chips.append(RowChip(text: "Changed", tone: .up)) }
            return MarketPlayerRow(
                playerId: row.playerId, player: data.player(row.playerId), details: [row.fixtures], chips: chips,
                trailing: row.points.formatted(.number.precision(.fractionLength(1))))
        }
    }
}
