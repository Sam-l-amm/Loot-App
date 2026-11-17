//
//  PriceScanner.swift
//  Loot
//

import Foundation
import CoreLocation
import ShelfCheckKit

/// One list item and its price at each compared store. Stores without a fresh price are left out.
struct ItemQuote: Identifiable {
    let id: UUID
    let name: String
    /// Name of the catalog item that was priced, nil when nothing matched.
    let matchedName: String?
    /// Store.id -> price at that store.
    let prices: [String: Double]
}

/// Matches each grocery list item to a catalog item and collects its price at each nearby store.
/// The API only returns prices that were updated recently.
@MainActor
final class PriceScanner: ObservableObject {
    @Published private(set) var results: [ItemQuote] = []
    @Published private(set) var isScanning = false
    @Published private(set) var errorMessage: String?

    private let api = ShelfCheckAPI(baseURL: APIConfig.baseURL, apiKey: Secrets.apiKey)

    /// Caps one scan so it stays within a few seconds of requests.
    private let maxItems = 25

    func scan(_ items: [GroceryItem], stores: [Store], origin: CLLocation?) async {
        guard !items.isEmpty, !stores.isEmpty else {
            results = []
            return
        }

        if DemoData.isEnabled {
            results = DemoData.quotes(items, stores: stores)
            return
        }

        guard let origin else { return }

        isScanning = true
        errorMessage = nil
        defer { isScanning = false }

        let storeIDs = Set(stores.map(\.id))
        var output: [ItemQuote] = []

        for item in items.prefix(maxItems) {
            do {
                output.append(try await quote(for: item, storeIDs: storeIDs, origin: origin))
            } catch {
                errorMessage = error.localizedDescription
                output.append(ItemQuote(id: item.id, name: item.name, matchedName: nil, prices: [:]))
            }
        }

        results = output
    }

    private func quote(for item: GroceryItem, storeIDs: Set<String>, origin: CLLocation) async throws -> ItemQuote {
        let matches = try await api.search(item.name, limit: 10)

        // Search matches every word, so "milk" also returns "chocolate milk".
        // The shortest name is usually the plain product.
        guard let match = matches.min(by: { $0.name.count < $1.name.count }) else {
            return ItemQuote(id: item.id, name: item.name, matchedName: nil, prices: [:])
        }

        let nearby = try await api.nearbyPrices(
            for: match.id,
            lat: origin.coordinate.latitude,
            lng: origin.coordinate.longitude,
            radiusMiles: 10
        )

        var prices: [String: Double] = [:]
        for listing in nearby.prices {
            guard let store = listing.store else { continue }
            let key = "\(store.chain)-\(store.locationId)"
            guard storeIDs.contains(key) else { continue }
            prices[key] = min(prices[key] ?? .infinity, listing.price)
        }

        return ItemQuote(id: item.id, name: item.name, matchedName: match.name, prices: prices)
    }
}
