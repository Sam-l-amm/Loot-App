//
//  ContentView.swift
//  Loot
//

import SwiftUI

/// Root layout: the active tab's screen (each screen owns its header) and the glass tab bar.
struct ContentView: View {
    @EnvironmentObject var appState: AppState
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: LootTab = .home

    var body: some View {
        VStack(spacing: 0) {
            Group {
                switch selectedTab {
                case .search:
                    SearchView()
                case .home:
                    HomeView(onOpenSearch: { selectedTab = .search })
                case .groceryList:
                    GroceryListView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            LootTabBar(selection: $selectedTab)
        }
        .background(Color.white.ignoresSafeArea())
        .onChange(of: scenePhase) { _, phase in
            // Coming back from background re-shows the location gate on Home.
            if phase == .background {
                appState.lockDashboard()
            }
        }
    }
}

#Preview {
    ContentView()
        .environmentObject(LocationManager())
        .environmentObject(AppState())
        .environmentObject(StoreFinder())
}
