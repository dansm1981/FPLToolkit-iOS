import SwiftUI

@main
struct FPLToolkitApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var appModel = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appModel)
                .tint(ToolkitColor.link)
                .task {
                    await appModel.refreshBootstrap()
                    await appModel.push.refresh()
                    await appModel.syncDevice()
                    await appModel.loadAccount()
                    await appModel.mergeStarLists()
                    MatchdayActivity.resume(session: appModel.deviceSession)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        Task {
                            await appModel.refreshBootstrap()
                            await appModel.push.refresh()
                            await appModel.syncDevice()
                            await appModel.loadAccount()
                        }
                    }
                }
                .onOpenURL { url in
                    guard let link = DeepLink(url: url) else { return }
                    // Signed in already, or no way to: the link has nothing to open.
                    if link == .account, appModel.account.isSignedIn || appModel.signInOptions == nil { return }
                    appModel.router.open(link)
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        @Bindable var router = appModel.router
        Group {
            if appModel.updateRequired {
                UpdateRequiredView()
            } else if appModel.entryId != nil || appModel.exploring {
                MainView(entryId: appModel.entryId)
            } else {
                OnboardingFlow()
            }
        }
        // Back from the email that confirms a new account.
        .sheet(isPresented: $router.showingSignIn) { SignInView() }
        .animation(.default, value: appModel.entryId)
        .animation(.default, value: appModel.exploring)
    }
}

struct MainView: View {
    @Environment(AppModel.self) private var appModel
    /// nil while exploring without a team.
    let entryId: Int?

    var body: some View {
        @Bindable var router = appModel.router
        TabView(selection: $router.selectedTab) {
            NavigationStack {
                if let entryId {
                    TodayView(entryId: entryId)
                } else {
                    ExploreTodayView()
                }
            }
            .tabItem { Label("Today", systemImage: "house") }
            .tag(AppTab.today)

            // Team and Planner together (Dan, 4 Oct): your plans on top, your current team below.
            NavigationStack {
                PlannerView(entryId: entryId, repository: appModel.plannerRepository)
            }
            .tabItem { Label("Planner", systemImage: "doc.text") }
            .tag(AppTab.planner)

            NavigationStack {
                ProjectionsView()
                    .settingsButton(entryId: entryId)
            }
            // A bell curve (concept board, 5 Oct): no SF Symbol draws one.
            .tabItem { Label { Text("Projections") } icon: { Image("TabProjections") } }
            .tag(AppTab.projections)

            NavigationStack {
                ResearchView(entryId: entryId)
            }
            .tabItem { Label("Research", systemImage: "chart.bar") }
            .tag(AppTab.research)

            NavigationStack {
                WatchView(entryId: entryId)
            }
            .tabItem { Label("Watch", systemImage: "bell") }
            .tag(AppTab.watch)
        }
        .sheet(item: $router.presentedPlayer) { ref in
            PlayerSheetView(playerId: ref.id, fromAlert: ref.fromAlert)
        }
        .fullScreenCover(isPresented: $router.showingMatchday) {
            NavigationStack {
                if let entryId {
                    MatchdayView(entryId: entryId)
                } else {
                    NoTeamView(title: "Matchday", message: "Add your FPL team to follow it live on match days.")
                }
            }
        }
        // A new team gets fresh screens and models.
        .id(entryId)
    }
}

/// Shown when this version is older than the server supports.
struct UpdateRequiredView: View {
    var body: some View {
        VStack(spacing: ToolkitSpace.xl) {
            Spacer()
            Image("BrandMark")
                .resizable()
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
            Text("Please update FPLToolkit")
                .font(.title.weight(.bold))
                .foregroundStyle(ToolkitColor.primaryText)
                .multilineTextAlignment(.center)
            Text("This version can no longer read the latest data. Update from the App Store to carry on.")
                .foregroundStyle(ToolkitColor.secondaryText)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .padding(ToolkitSpace.page)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(ToolkitColor.canvas.ignoresSafeArea())
    }
}
