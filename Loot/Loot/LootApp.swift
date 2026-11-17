//
//  LootApp.swift
//  Loot
//

import SwiftUI

@main
struct LootApp: App {
    @StateObject private var location = LocationManager()
    @StateObject private var appState = AppState()
    @StateObject private var storeFinder = StoreFinder()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(location)
                .environmentObject(appState)
                .environmentObject(storeFinder)
                .preferredColorScheme(.light)
        }
    }
}
