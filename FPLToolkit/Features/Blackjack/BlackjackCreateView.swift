import SwiftUI

/// Making a league. The seasons, deadlines and rule questions all come from the server; the
/// standard answers are already chosen.
struct BlackjackCreateView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.dismiss) private var dismiss
    let onCreated: @MainActor (String) -> Void

    @State private var start: Blackjack.Start?
    @State private var loadError: APIError?
    @State private var seasonId = ""
    @State private var name = ""
    @State private var alias = ""
    @State private var playing = true
    @State private var cutoff: String?
    @State private var answers: [String: String] = [:]
    @State private var description = ""
    @State private var prizeNote = ""
    @State private var accent: Blackjack.Accent = .green
    /// Off unless you ask for them, as on the website.
    @State private var emails = false
    @State private var showingRules = false
    /// One per league, so a retry after a lost answer opens the league already made.
    @State private var requestKey = UUID()
    @State private var saving = false
    @State private var saveError: APIError?

    private var repository: BlackjackRepository { appModel.blackjack.repository }

    var body: some View {
        NavigationStack {
            Group {
                if let start {
                    if let closed = start.closed {
                        ScrollView {
                            GameMessageCard(title: "Not open yet", text: closed).padding(ToolkitSpace.page)
                        }
                    } else {
                        form(start)
                    }
                } else {
                    ScrollView {
                        Group {
                            if let loadError {
                                GameFailureView(game: .blackjack, error: loadError) { Task { await load() } }
                            } else {
                                SkeletonCards(caption: "Getting the season…", count: 2)
                            }
                        }
                        .padding(ToolkitSpace.page)
                    }
                }
            }
            .toolkitScreen()
            .navigationTitle("Create a league")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .task { await load() }
        }
        .interactiveDismissDisabled(saving)
    }

    private func form(_ start: Blackjack.Start) -> some View {
        Form {
            Section {
                TextField("League name", text: $name)
                TextField("Your name in this league", text: $alias)
                    .textContentType(.nickname)
                Toggle("I'm playing too", isOn: $playing)
            }
            .listRowBackground(ToolkitColor.surface)

            Section {
                if start.seasons.count > 1 {
                    Picker("Season", selection: $seasonId) {
                        ForEach(start.seasons) { Text($0.name).tag($0.id) }
                    }
                    .onChange(of: seasonId) { cutoff = nil }
                }
                if let season = start.seasons.first(where: { $0.id == seasonId }) {
                    if !season.deadlines.isEmpty {
                        Picker("Entries close", selection: $cutoff) {
                            ForEach(season.deadlines, id: \.self) { Text($0.label).tag($0.cutoffAt) }
                        }
                        .pickerStyle(.navigationLink)
                    }
                    if let note = season.note { GameNote(note) }
                }
            }
            .listRowBackground(ToolkitColor.surface)

            Section {
                DisclosureGroup("Change the rules", isExpanded: $showingRules) {
                    ForEach(start.rules) { question in
                        VStack(alignment: .leading, spacing: ToolkitSpace.xs) {
                            Picker(question.title, selection: answer(to: question)) {
                                ForEach(question.choices) { Text($0.label).tag($0.id) }
                            }
                            if let help = help(for: question) {
                                Text(help)
                                    .font(.footnote)
                                    .foregroundStyle(ToolkitColor.secondaryText)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            } footer: {
                Text("The standard rules are already chosen. They're fixed once the league is open.")
            }
            .listRowBackground(ToolkitColor.surface)

            Section {
                TextField("About the league", text: $description, axis: .vertical)
                TextField("Prize note", text: $prizeNote, axis: .vertical)
                Picker("Colour", selection: $accent) {
                    ForEach(Blackjack.Accent.allCases) { Text($0.label).tag($0) }
                }
                Toggle("Email me about this league", isOn: $emails)
            } header: {
                Text("Optional")
            }
            .listRowBackground(ToolkitColor.surface)

            Section {
                if let saveError { ErrorBanner(copy: ErrorCopy(saveError)) }
                Button(saving ? "Creating…" : "Create the league") { Task { await save() } }
                    .buttonStyle(ToolkitPrimaryButtonStyle())
                    .disabled(saving || name.trimmed.isEmpty || alias.trimmed.isEmpty)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }

    private func answer(to question: Blackjack.Start.Question) -> Binding<String> {
        Binding(get: { answers[question.id] ?? question.standard }, set: { answers[question.id] = $0 })
    }

    private func help(for question: Blackjack.Start.Question) -> String? {
        question.choices.first { $0.id == answers[question.id] ?? question.standard }?.help
    }

    private func load() async {
        guard start == nil else { return }
        loadError = nil
        do {
            let found = try await repository.start()
            seasonId = found.seasons.first?.id ?? ""
            alias = found.alias ?? ""
            start = found
        } catch let error as APIError {
            loadError = error
        } catch {}
    }

    private func save() async {
        saving = true
        saveError = nil
        defer { saving = false }
        do {
            let id = try await repository.create(.init(
                requestKey: requestKey, season: seasonId, name: name.trimmed, alias: alias.trimmed, playing: playing,
                description: description.trimmed, prizeNote: prizeNote.trimmed, emailReminders: emails,
                accent: accent.rawValue, cutoffAt: cutoff, rules: answers))
            dismiss()
            onCreated(id)
        } catch let error as APIError {
            saveError = error
        } catch {}
    }
}
