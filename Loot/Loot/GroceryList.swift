//
//  GroceryList.swift
//  Loot
//

import Foundation

/// A saved grocery list. The app can hold several.
struct GroceryList: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var items: [GroceryItem] = []
}
