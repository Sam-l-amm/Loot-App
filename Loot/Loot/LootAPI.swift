//
//  LootAPI.swift
//  Loot
//

import Foundation

/// A store from /v1/stores/nearby. Includes the coordinates that the ShelfCheckKit package doesn't decode.
struct APIStore: Decodable {
    struct GeoPoint: Decodable {
        let coordinates: [Double]   // GeoJSON order: [lng, lat]
    }

    let chain: String
    let locationId: String
    let name: String?
    let address: String?
    let city: String?
    let distanceMiles: Double?
    let location: GeoPoint?
}

enum LootAPIError: Error {
    case http(Int)
}

private struct Envelope<T: Decodable>: Decodable {
    let data: T
}

enum LootAPI {
    static func nearbyStores(lat: Double, lng: Double,
                             radiusMiles: Double = 10, limit: Int = 25) async throws -> [APIStore] {
        var components = URLComponents(
            url: APIConfig.baseURL.appendingPathComponent("v1/stores/nearby"),
            resolvingAgainstBaseURL: false
        )!
        components.queryItems = [
            URLQueryItem(name: "lat", value: String(lat)),
            URLQueryItem(name: "lng", value: String(lng)),
            URLQueryItem(name: "radiusMiles", value: String(radiusMiles)),
            URLQueryItem(name: "limit", value: String(limit))
        ]

        var request = URLRequest(url: components.url!)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let key = Secrets.apiKey {
            request.setValue(key, forHTTPHeaderField: "x-api-key")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? -1
        guard status == 200 else {
            print("Loot API: HTTP \(status) for nearby stores")
            throw LootAPIError.http(status)
        }
        return try JSONDecoder().decode(Envelope<[APIStore]>.self, from: data).data
    }
}
