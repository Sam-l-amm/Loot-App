//
//  StoreFinder.swift
//  Loot
//

import Foundation
import CoreLocation
import MapKit

/// Loads stores near the user. The API gives the brand, the street, and the city. Its
/// coordinates are often shared by several stores (a ZIP-code center), so Apple Maps supplies
/// each store's real position and fills in any address the API doesn't have.
@MainActor
final class StoreFinder: ObservableObject {
    @Published private(set) var stores: [Store] = []

    /// Chain key (underscores and case removed) -> brand name and logo domain.
    private let brands: [String: (name: String, logoDomain: String)] = [
        "ralphs": ("Ralphs", "ralphs.com"),
        "vons": ("Vons", "vons.com"),
        "pavilions": ("Pavilions", "pavilions.com"),
        "bristolfarms": ("Bristol Farms", "bristolfarms.com")
    ]

    func search(near location: CLLocation) async {
        do {
            let results = try await LootAPI.nearbyStores(
                lat: location.coordinate.latitude,
                lng: location.coordinate.longitude
            )

            let apiStores = results.compactMap { makeStore(from: $0, origin: location) }
            stores = await resolvePositions(apiStores, origin: location)
        } catch {
            stores = []
            print("Loot API: could not load stores: \(error.localizedDescription)")
        }
    }

    // MARK: - API data

    private func makeStore(from api: APIStore, origin: CLLocation) -> Store? {
        guard let coords = api.location?.coordinates, coords.count == 2 else { return nil }

        let key = Self.chainKey(api.chain)
        let brand = brands[key]

        // The API puts the street inside the name, as "Ralphs, 8824 S Sepulveda Blvd".
        let street = Self.streetPart(api.name)
        let city = api.address.map(Self.cleanName)
        let address = [street, city]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: ", ")

        return Store(
            id: "\(api.chain)-\(api.locationId)",
            name: brand?.name ?? Self.titleCase(Self.cleanName(api.chain)),
            address: address,
            distanceMiles: Self.miles(from: origin, latitude: coords[1], longitude: coords[0]),
            latitude: coords[1],
            longitude: coords[0],
            logoDomain: brand?.logoDomain
        )
    }

    // MARK: - Apple Maps

    /// For each brand, pairs its API stores (nearest first) with its Apple Maps locations (nearest first).
    /// A store with no Maps match keeps its API position.
    private func resolvePositions(_ apiStores: [Store], origin: CLLocation) async -> [Store] {
        var output: [Store] = []

        for (brand, group) in Dictionary(grouping: apiStores, by: { $0.name }) {
            let items = await mapItems(named: brand, near: origin)
            let ordered = group.sorted {
                Self.miles(from: origin, latitude: $0.latitude, longitude: $0.longitude)
                    < Self.miles(from: origin, latitude: $1.latitude, longitude: $1.longitude)
            }

            for (index, store) in ordered.enumerated() {
                if index < items.count {
                    output.append(Self.merged(store, with: items[index], origin: origin))
                } else {
                    output.append(store)
                }
            }
        }

        return output.sorted { $0.distanceMiles < $1.distanceMiles }
    }

    private func mapItems(named brand: String, near origin: CLLocation) async -> [MKMapItem] {
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = brand
        request.region = MKCoordinateRegion(center: origin.coordinate,
                                            latitudinalMeters: 10_000,
                                            longitudinalMeters: 10_000)
        request.resultTypes = .pointOfInterest

        guard let response = try? await MKLocalSearch(request: request).start() else { return [] }

        return response.mapItems
            .filter { ($0.name ?? "").localizedCaseInsensitiveContains(brand) }
            .sorted {
                let a = $0.placemark.coordinate, b = $1.placemark.coordinate
                return Self.miles(from: origin, latitude: a.latitude, longitude: a.longitude)
                    < Self.miles(from: origin, latitude: b.latitude, longitude: b.longitude)
            }
    }

    /// Keeps the API street when it has one, otherwise uses the Maps address.
    private static func merged(_ store: Store, with item: MKMapItem, origin: CLLocation) -> Store {
        let placemark = item.placemark
        let coordinate = placemark.coordinate
        let hasStreet = store.address.first?.isNumber == true
        let address = hasStreet ? store.address : (addressString(from: placemark) ?? store.address)

        return Store(
            id: store.id,
            name: store.name,
            address: address.isEmpty ? "Address unavailable" : address,
            distanceMiles: miles(from: origin, latitude: coordinate.latitude, longitude: coordinate.longitude),
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            logoDomain: store.logoDomain
        )
    }

    private static func addressString(from placemark: MKPlacemark) -> String? {
        let street = [placemark.subThoroughfare, placemark.thoroughfare]
            .compactMap { $0 }
            .joined(separator: " ")
        let cityLine = [placemark.locality, placemark.administrativeArea]
            .compactMap { $0 }
            .joined(separator: ", ")
        let cityWithZip = [cityLine, placemark.postalCode]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        let parts = [street, cityWithZip].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    // MARK: - Helpers

    private static func miles(from origin: CLLocation, latitude: Double, longitude: Double) -> Double {
        origin.distance(from: CLLocation(latitude: latitude, longitude: longitude)) / 1609.34
    }

    /// "bristol_farms" -> "bristolfarms"
    private static func chainKey(_ chain: String) -> String {
        chain.replacingOccurrences(of: "_", with: "").lowercased()
    }

    /// "Ralphs, 8824 S Sepulveda Blvd" -> "8824 S Sepulveda Blvd".
    /// A name with no brand prefix is the street itself when it starts with a number.
    private static func streetPart(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let cleaned = cleanName(raw)
        if let comma = cleaned.firstIndex(of: ",") {
            let after = cleaned[cleaned.index(after: comma)...]
                .trimmingCharacters(in: .whitespaces)
            return after.isEmpty ? nil : after
        }
        return cleaned.first?.isNumber == true ? cleaned : nil
    }

    /// Replaces underscores and collapses extra spaces.
    private static func cleanName(_ raw: String) -> String {
        raw.replacingOccurrences(of: "_", with: " ")
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    private static func titleCase(_ raw: String) -> String {
        raw.capitalized
    }
}
