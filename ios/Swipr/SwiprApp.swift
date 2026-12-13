import SwiftUI

@main
struct SwiprApp: App {
    @State private var settings = SettingsStore()
    @State private var decisions = DecisionStore()
    @State private var library = LibraryStore()
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(settings)
                .environment(decisions)
                .environment(library)
                .environment(appState)
        }
    }
}

struct RootView: View {
    @Environment(SettingsStore.self) private var settings
    @Environment(DecisionStore.self) private var decisions
    @Environment(LibraryStore.self) private var library
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            if !settings.onboardingCompleted {
                OnboardingView()
            } else if !library.hasAccess {
                PermissionView()
            } else {
                MainTabView()
            }
        }
        .fontDesign(settings.displayFont.design)
        .tint(settings.accentColor(for: colorScheme))
        .preferredColorScheme(settings.themeMode.colorScheme)
        .onAppear { library.checkAuthorization() }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: library.checkAuthorization()
            case .background: decisions.saveNow()
            default: break
            }
        }
        .onChange(of: library.version) { _, _ in
            // Forget decisions for photos deleted elsewhere (only when we can see the whole library).
            if library.hasFullAccess && library.hasLoadedOnce {
                decisions.prune(keeping: Set(library.itemsById.keys))
            }
        }
    }
}

struct MainTabView: View {
    @Environment(AppState.self) private var appState
    @Environment(DecisionStore.self) private var decisions
    @Environment(LibraryStore.self) private var library

    var body: some View {
        @Bindable var appState = appState
        let pendingCount = decisions.pendingDeleteIds.filter { library.itemsById[$0] != nil }.count

        TabView(selection: $appState.selectedTab) {
            SwipeView()
                .tabItem { Label("Swipe", systemImage: "rectangle.stack") }
                .tag(AppTab.swipe)
            AlbumsView()
                .tabItem { Label("Albums", systemImage: "square.grid.2x2") }
                .tag(AppTab.albums)
            ReviewView()
                .tabItem { Label("Review", systemImage: "trash") }
                .badge(pendingCount)
                .tag(AppTab.review)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
    }
}
