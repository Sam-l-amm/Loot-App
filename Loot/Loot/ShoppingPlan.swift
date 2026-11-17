//
//  ShoppingPlan.swift
//  Loot
//

import Foundation
import CoreLocation

/// One store and the list items to buy there, at the price found at that store.
struct StopPlan: Identifiable {
    let store: Store
    let items: [ItemQuote]

    var id: String { store.id }

    var subtotal: Double {
        items.reduce(0) { $0 + ($1.prices[store.id] ?? 0) }
    }
}

/// Buying the whole list at one store. Items the store doesn't carry are priced at the highest nearby price.
struct SingleStorePlan {
    let store: Store
    let covered: [ItemQuote]
    let missing: [ItemQuote]
    let estimatedTotal: Double
    let itemCount: Int

    var average: Double {
        estimatedTotal / Double(itemCount)
    }
}

/// Buying each item at the stores that make the lowest total, counting the driving between them.
struct MultiStorePlan {
    let stops: [StopPlan]
    let tripMiles: Double

    var itemTotal: Double {
        stops.reduce(0) { $0 + $1.subtotal }
    }

    var tripCost: Double {
        tripMiles * ShoppingPlan.costPerMile
    }

    var estimatedCost: Double {
        itemTotal + tripCost
    }
}

enum ShoppingPlan {
    /// Estimated cost of a mile driven (gas and wear). A longer trip has to save more than this to be worth it.
    static let costPerMile = 0.30

    /// The nearest stores considered. Every combination of them is tried, so keep this small.
    static let maxStores = 5

    // MARK: - One store

    /// The store with the lowest average price across the whole list.
    static func singleStore(_ quotes: [ItemQuote], stores: [Store]) -> SingleStorePlan? {
        let priced = quotes.filter { !$0.prices.isEmpty }
        guard !priced.isEmpty else { return nil }

        // Price a missing item at the highest nearby price, so a store that lacks items is not favored.
        let fallback = Dictionary(uniqueKeysWithValues: priced.map { quote in
            (quote.id, quote.prices.values.max() ?? 0)
        })

        let plans = stores.compactMap { store -> SingleStorePlan? in
            let covered = priced.filter { $0.prices[store.id] != nil }
            guard !covered.isEmpty else { return nil }
            let total = priced.reduce(0.0) { sum, quote in
                sum + (quote.prices[store.id] ?? fallback[quote.id] ?? 0)
            }
            return SingleStorePlan(
                store: store,
                covered: covered,
                missing: priced.filter { $0.prices[store.id] == nil },
                estimatedTotal: total,
                itemCount: priced.count
            )
        }
        return plans.min { $0.average < $1.average }
    }

    // MARK: - Multiple stores

    /// Tries every combination of nearby stores that can supply the whole list, and keeps the one with the lowest item cost plus trip cost.
    static func multiStore(_ quotes: [ItemQuote], stores: [Store], origin: CLLocation?) -> MultiStorePlan? {
        let priced = quotes.filter { !$0.prices.isEmpty }
        guard !priced.isEmpty else { return nil }

        let candidates = Array(stores.prefix(maxStores))
        var best: MultiStorePlan?
        for mask in 1..<(1 << candidates.count) {
            let subset = candidates.indices
                .filter { (mask & (1 << $0)) != 0 }
                .map { candidates[$0] }
            guard let plan = bestRoute(for: subset, quotes: priced, origin: origin) else { continue }
            if let current = best, current.estimatedCost <= plan.estimatedCost { continue }
            best = plan
        }
        return best
    }

    /// Buys each item at its cheapest store within the subset, then visits those stores in the shortest order.
    /// Returns nil when the subset cannot supply every item.
    private static func bestRoute(for subset: [Store], quotes: [ItemQuote], origin: CLLocation?) -> MultiStorePlan? {
        var buckets: [String: [ItemQuote]] = [:]
        for quote in quotes {
            let options = subset.compactMap { store -> (store: Store, price: Double)? in
                guard let price = quote.prices[store.id] else { return nil }
                return (store: store, price: price)
            }
            guard let cheapest = options.min(by: { $0.price < $1.price }) else { return nil }
            buckets[cheapest.store.id, default: []].append(quote)
        }

        let stops = subset.compactMap { store -> StopPlan? in
            guard let items = buckets[store.id], !items.isEmpty else { return nil }
            return StopPlan(store: store, items: items)
        }

        var bestOrder: [StopPlan] = []
        var bestMiles = Double.infinity
        for order in permutations(stops) {
            let miles = tripMiles(order, origin: origin)
            if miles < bestMiles {
                bestMiles = miles
                bestOrder = order
            }
        }
        guard !bestOrder.isEmpty else { return nil }
        return MultiStorePlan(stops: bestOrder, tripMiles: bestMiles)
    }

    private static func permutations<T>(_ items: [T]) -> [[T]] {
        guard items.count > 1 else { return [items] }
        return items.indices.flatMap { index -> [[T]] in
            var rest = items
            let first = rest.remove(at: index)
            return permutations(rest).map { [first] + $0 }
        }
    }

    /// Straight-line miles from the user through each stop in order.
    private static func tripMiles(_ order: [StopPlan], origin: CLLocation?) -> Double {
        var here = origin
        var miles = 0.0
        for stop in order {
            let next = CLLocation(latitude: stop.store.latitude, longitude: stop.store.longitude)
            if let current = here {
                miles += current.distance(from: next) / 1609.34
            }
            here = next
        }
        return miles
    }
}
