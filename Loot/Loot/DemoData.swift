//
//  DemoData.swift
//  Loot
//
//  Sample catalog for demonstrations. The prices are invented, not live store data.
//  Set isEnabled to false to use only what the partner API returns.
//

import Foundation

enum DemoData {
    static let isEnabled = true

    /// Shown wherever a demo price appears, so nobody mistakes it for a live price.
    static let caption = "Sample prices for demonstration. Not live store data."

    /// Per-chain sample pricing: a multiplier on the base price, and products the chain does not carry.
    private static let chainProfiles: [String: (factor: Double, missing: Set<String>)] = [
        // Each product is missing from at most one chain, so any two chains together can supply a whole list.
        "ralphs": (factor: 1.00, missing: ["Boneless Chicken Breast", "Rolled Oats", "Sparkling Water"]),
        "vons": (factor: 0.97, missing: ["Bananas", "Honey Granola"]),
        "pavilions": (factor: 1.05, missing: ["Large Eggs", "Plain Greek Yogurt"]),
        "bristol_farms": (factor: 1.20, missing: ["2% Milk", "Long Grain Rice"])
    ]

    static let products: [Product] = isEnabled ? catalog : []

    static let lists: [GroceryList] = isEnabled ? [
        GroceryList(name: "Weekly groceries",
                    items: ["Milk", "Eggs", "Bananas", "Bread", "Chicken breast", "Rice", "Greek yogurt", "Rolled oats", "Granola"].map { GroceryItem(name: $0) }),
        GroceryList(name: "Party snacks",
                    items: ["Tortilla chips", "Sparkling water", "Ice cream", "Chocolate chip cookies"].map { GroceryItem(name: $0) })
    ] : []

    private static let catalog: [Product] = [
        product("Whole Milk", "1 gal", "Dairy", 4.29),
        product("2% Milk", "1 gal", "Dairy", 4.19, was: 4.79),
        product("Large Eggs", "12 ct", "Dairy", 3.99),
        product("Salted Butter", "1 lb", "Dairy", 4.49),
        product("Plain Greek Yogurt", "32 oz", "Dairy", 4.99),
        product("Shredded Cheddar", "8 oz", "Dairy", 3.29, was: 3.99),
        product("Cream Cheese", "8 oz", "Dairy", 2.49),
        product("Bananas", "1 lb", "Produce", 0.69),
        product("Gala Apples", "3 lb bag", "Produce", 4.99),
        product("Baby Spinach", "5 oz", "Produce", 3.49),
        product("Russet Potatoes", "5 lb", "Produce", 3.99),
        product("Yellow Onions", "3 lb", "Produce", 2.99),
        product("Roma Tomatoes", "1 lb", "Produce", 2.49, was: 2.99),
        product("Avocados", "each", "Produce", 1.29),
        product("Boneless Chicken Breast", "1 lb", "Meat", 4.49),
        product("Ground Beef 85%", "1 lb", "Meat", 5.99, was: 6.99),
        product("Bacon", "12 oz", "Meat", 5.49),
        product("Deli Turkey", "8 oz", "Meat", 4.29),
        product("Sliced Sandwich Bread", "20 oz", "Bakery", 3.49),
        product("Flour Tortillas", "10 ct", "Bakery", 2.99),
        product("Plain Bagels", "6 ct", "Bakery", 3.29),
        product("Long Grain Rice", "2 lb", "Pantry", 2.79),
        product("Spaghetti", "16 oz", "Pantry", 1.49),
        product("Diced Tomatoes", "14.5 oz", "Pantry", 1.19),
        product("Creamy Peanut Butter", "16 oz", "Pantry", 3.29),
        product("Extra Virgin Olive Oil", "16.9 oz", "Pantry", 7.99),
        product("Rolled Oats", "18 oz", "Pantry", 3.79),
        product("Black Beans", "15 oz", "Pantry", 0.99, was: 1.29),
        product("Frozen Broccoli", "12 oz", "Frozen", 1.99),
        product("Vanilla Ice Cream", "48 oz", "Frozen", 4.99),
        product("Orange Juice", "52 oz", "Beverages", 3.99),
        product("Sparkling Water", "12 pk", "Beverages", 5.49),
        product("Ground Coffee", "12 oz", "Beverages", 7.49),
        product("Tortilla Chips", "13 oz", "Snacks", 3.29),
        product("Chocolate Chip Cookies", "13 oz", "Snacks", 2.99),
        product("Honey Granola", "16 oz", "Pantry", 4.49)
    ]

    private static func product(_ name: String, _ size: String, _ category: String,
                                _ price: Double, was: Double? = nil) -> Product {
        Product(id: "\(name)|\(size)", name: name, size: size, category: category,
                price: price, originalPrice: was)
    }

    // MARK: - Stores

    /// "ralphs-70300185" -> "ralphs"
    static func chain(of store: Store) -> String {
        String(store.id.split(separator: "-").first ?? "")
    }

    static func price(_ base: Double, at store: Store) -> Double {
        let factor = chainProfiles[chain(of: store)]?.factor ?? 1.0
        return (base * factor * 100).rounded() / 100
    }

    /// The same product with its price (and sale price) adjusted to one store.
    static func priced(_ product: Product, at store: Store) -> Product {
        Product(id: product.id, name: product.name, size: product.size, category: product.category,
                price: price(product.price, at: store),
                originalPrice: product.originalPrice.map { price($0, at: store) })
    }

    // MARK: - Price scan

    static func carries(_ product: Product, at store: Store) -> Bool {
        !(chainProfiles[chain(of: store)]?.missing.contains(product.name) ?? false)
    }

    /// Matches each list item to a sample product and records its price at each store that carries it.
    static func quotes(_ items: [GroceryItem], stores: [Store]) -> [ItemQuote] {
        items.map { item -> ItemQuote in
            guard let product = bestMatch(for: item.name) else {
                return ItemQuote(id: item.id, name: item.name, matchedName: nil, prices: [:])
            }
            var prices: [String: Double] = [:]
            for store in stores where carries(product, at: store) {
                prices[store.id] = price(product.price, at: store)
            }
            return ItemQuote(id: item.id, name: item.name, matchedName: product.name, prices: prices)
        }
    }

    /// Every word in the query has to appear in the product name. The shortest match wins.
    static func bestMatch(for query: String) -> Product? {
        let tokens = words(query)
        guard !tokens.isEmpty else { return nil }
        return products
            .filter { words($0.name).isSuperset(of: tokens) }
            .min { $0.name.count < $1.name.count }
    }

    private static func words(_ text: String) -> Set<String> {
        Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init))
    }
}
