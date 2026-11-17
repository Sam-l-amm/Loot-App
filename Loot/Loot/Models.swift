//
//  Models.swift
//  Loot
//

import Foundation
import CoreLocation

struct Store: Identifiable, Hashable {
    let id: String
    let name: String
    let address: String
    let distanceMiles: Double
    let latitude: Double
    let longitude: Double
    /// Logo.dev domain, for example "ralphs.com". nil shows the chest placeholder.
    let logoDomain: String?

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var logoURL: URL? {
        logoDomain.flatMap { LogoDev.logoURL(for: $0) }
    }
}

struct Product: Identifiable, Hashable {
    let id: String
    let name: String
    let size: String
    let category: String
    let price: Double
    let originalPrice: Double?

    var isOnSale: Bool { originalPrice != nil }
}

struct GroceryItem: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var isChecked = false
}
