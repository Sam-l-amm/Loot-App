//
//  LootTabBar.swift
//  Loot
//

import SwiftUI

enum LootTab: CaseIterable {
    case search, home, groceryList

    var title: String {
        switch self {
        case .search: "Search"
        case .home: "Home"
        case .groceryList: "Grocery List"
        }
    }

    var icon: String {
        switch self {
        case .search: "magnifyingglass"
        case .home: "house.fill"
        case .groceryList: "list.bullet.clipboard.fill"
        }
    }
}

/// Floating glass tab bar: search on the left, home in the center, grocery list on the right.
struct LootTabBar: View {
    @Binding var selection: LootTab

    var body: some View {
        HStack(spacing: 6) {
            ForEach(LootTab.allCases, id: \.self) { tab in
                Button {
                    selection = tab
                } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(selection == tab ? .black : .white.opacity(0.75))
                        .frame(maxWidth: .infinity, minHeight: 46)
                        .background(
                            Capsule()
                                .fill(selection == tab ? Color.white.opacity(0.95) : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
            }
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .background(Capsule().fill(Color.black.opacity(0.6)))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 14, x: 0, y: 6)
        .padding(.horizontal, 24)
        .padding(.top, 6)
        .padding(.bottom, 10)
    }
}
