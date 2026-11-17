//
//  AppState.swift
//  Loot
//

import SwiftUI

@MainActor
final class AppState: ObservableObject {
    /// False means the location gate covers the dashboard.
    @Published private(set) var dashboardUnlocked = false

    /// Saved grocery lists. Starts empty unless demo data is on.
    @Published var lists: [GroceryList] = DemoData.lists
    let products: [Product] = DemoData.products
    let recentlyViewed: [Store] = []
    let mostViewed: [Product] = Array(DemoData.products.prefix(3))

    func lockDashboard() {
        dashboardUnlocked = false
    }

    func unlockDashboard() {
        dashboardUnlocked = true
    }

    func list(_ id: UUID) -> GroceryList? {
        lists.first { $0.id == id }
    }

    /// Returns the new list's id, or nil when the name is empty.
    @discardableResult
    func createList(named name: String) -> UUID? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let list = GroceryList(name: trimmed)
        lists.append(list)
        return list.id
    }

    func renameList(_ id: UUID, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = lists.firstIndex(where: { $0.id == id }) else { return }
        lists[index].name = trimmed
    }

    func deleteLists(_ ids: Set<UUID>) {
        lists.removeAll { ids.contains($0.id) }
    }

    func addItem(named name: String, to listID: UUID) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let index = lists.firstIndex(where: { $0.id == listID }) else { return }
        lists[index].items.append(GroceryItem(name: trimmed))
    }

    func toggle(_ item: GroceryItem, in listID: UUID) {
        guard let listIndex = lists.firstIndex(where: { $0.id == listID }),
              let itemIndex = lists[listIndex].items.firstIndex(where: { $0.id == item.id })
        else { return }
        lists[listIndex].items[itemIndex].isChecked.toggle()
    }

    func removeItems(_ ids: Set<UUID>, from listID: UUID) {
        guard let index = lists.firstIndex(where: { $0.id == listID }) else { return }
        lists[index].items.removeAll { ids.contains($0.id) }
    }
}
