import Foundation

// MARK: - Envelope and errors

/// Every successful response is { "data": ..., "meta": ... } (meta is optional and ignored here).
struct APIResponse<T: Decodable>: Decodable { let data: T }

private struct APIErrorBody: Decodable {
    struct Inner: Decodable { let code: String; let message: String }
    let error: Inner
}

enum APIError: LocalizedError {
    case invalidResponse
    case server(status: Int, code: String?, message: String?)

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "The server sent an unexpected response."
        case .server(let status, let code, let message):
            if code == "GEO_UNAVAILABLE" { return "Store locations aren't available yet." }
            return message ?? "Server error (\(status))."
        }
    }
}

// MARK: - Models

struct Item: Decodable, Identifiable {
    let id: String
    let name: String
    let brand: String?
    let size: String?
    let image: String?
    let upc: String?
    let chains: [String]?   // present in search results only

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name, brand, size, image, upc, chains
    }
}

/// Short store description embedded in prices, deals and store-item responses.
struct StoreSummary: Decodable {
    let chain: String
    let locationId: String
    let name: String?
    let address: String?
    let distanceMiles: Double?
    /// "zip-centroid" means the position is approximate; "exact" means real coordinates.
    let geoPrecision: String?
}

/// A store returned by /v1/stores/nearby.
struct Store: Decodable, Identifiable {
    let id: String
    let chain: String
    let locationId: String
    let name: String?
    let address: String?
    let postalCode: String?
    let city: String?
    let geoPrecision: String?
    let distanceMiles: Double?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case chain, locationId, name, address, postalCode, city, geoPrecision, distanceMiles
    }
}

/// One price at one store (also used for the chain-level "cheapest" entries).
struct Listing: Decodable {
    let chain: String
    let price: Double
    let regularPrice: Double?
    let onSale: Bool
    let loyaltyPrice: Double?
    let promoLabels: [String]?
    let size: String?
    let inStock: Bool?
    let fetchedAt: Date?
    let store: StoreSummary?   // present in nearby-price responses
}

/// /v1/items/:id/prices (no location): cheapest listing per chain.
struct ChainPrice: Decodable, Identifiable {
    let chain: String
    let storesCarrying: Int
    let cheapest: Listing
    var id: String { chain }
}

struct PriceComparison: Decodable {
    let item: Item
    let cheapest: Listing?
    let byChain: [ChainPrice]
}

/// /v1/items/:id/prices?lat=&lng= : prices at nearby stores, cheapest first.
struct NearbyPrices: Decodable {
    let item: Item
    let cheapest: Listing?
    let prices: [Listing]
    let storesSearched: Int
}

/// /v1/deals : one entry per item per chain, biggest discount first.
struct Deal: Decodable, Identifiable {
    let item: Item
    let chain: String
    let price: Double
    let regularPrice: Double
    let discountPct: Double
    let savings: Double
    let promoLabels: [String]?
    let size: String?
    let soldBy: String?
    let store: StoreSummary?
    let storesWithDeal: Int
    let fetchedAt: Date?

    var id: String { "\(item.id)-\(chain)" }
}

/// /v1/stores/:chain/:locationId/items : an item's price at one specific store.
struct StoreItem: Decodable, Identifiable {
    let item: Item
    let price: Double
    let regularPrice: Double?
    let onSale: Bool
    let discountPct: Double
    let loyaltyPrice: Double?
    let promoLabels: [String]?
    let size: String?
    let soldBy: String?
    let inStock: Bool?
    let fetchedAt: Date?

    var id: String { item.id }
}

// MARK: - Client

final class ShelfCheckAPI {
    // Simulator:       http://localhost:3000
    // Physical iPhone: your computer's LAN IP, e.g. http://192.168.1.20:3000
    // Production:      your https:// URL (iOS blocks plain http by default)
    private let baseURL: URL
    private let decoder = JSONDecoder()

    init(baseURL: URL = URL(string: "http://localhost:3000")!) {
        self.baseURL = baseURL

        // Mongo dates arrive as ISO 8601, usually with fractional seconds
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let plain = ISO8601DateFormatter()
        decoder.dateDecodingStrategy = .custom { decoder in
            let s = try decoder.singleValueContainer().decode(String.self)
            if let date = withFraction.date(from: s) ?? plain.date(from: s) { return date }
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Bad date: \(s)"))
        }
    }

    // MARK: Core request

    private func get<T: Decodable>(_ path: String, _ query: [String: String?] = [:]) async throws -> T {
        var comps = URLComponents(url: baseURL.appendingPathComponent(path),
                                  resolvingAgainstBaseURL: false)!
        let items = query.compactMap { key, value in
            value.map { URLQueryItem(name: key, value: $0) }
        }
        if !items.isEmpty { comps.queryItems = items }

        let (data, response) = try await URLSession.shared.data(from: comps.url!)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }

        guard (200..<300).contains(http.statusCode) else {
            let body = try? decoder.decode(APIErrorBody.self, from: data)
            throw APIError.server(status: http.statusCode,
                                  code: body?.error.code,
                                  message: body?.error.message)
        }
        return try decoder.decode(APIResponse<T>.self, from: data).data
    }

    // MARK: Items

    func search(_ query: String, chain: String? = nil, limit: Int = 20) async throws -> [Item] {
        try await get("v1/items/search", ["q": query, "chain": chain, "limit": String(limit)])
    }

    func item(_ id: String) async throws -> Item {
        try await get("v1/items/\(id)")
    }

    /// Cheapest listing per chain, no location needed.
    func prices(for itemId: String) async throws -> PriceComparison {
        try await get("v1/items/\(itemId)/prices")
    }

    /// Prices at stores near a point, cheapest first.
    func nearbyPrices(for itemId: String, lat: Double, lng: Double,
                      radiusMiles: Double = 10, chain: String? = nil) async throws -> NearbyPrices {
        try await get("v1/items/\(itemId)/prices",
                      ["lat": String(lat), "lng": String(lng),
                       "radiusMiles": String(radiusMiles), "chain": chain])
    }

    // MARK: Stores

    func nearbyStores(lat: Double, lng: Double, radiusMiles: Double = 10,
                      chain: String? = nil, limit: Int = 25) async throws -> [Store] {
        try await get("v1/stores/nearby",
                      ["lat": String(lat), "lng": String(lng), "radiusMiles": String(radiusMiles),
                       "chain": chain, "limit": String(limit)])
    }

    /// Search for an item at one specific store. sort: "price" (default), "discount" or "name".
    func storeItems(chain: String, locationId: String, query: String,
                    onSale: Bool = false, sort: String = "price", limit: Int = 20) async throws -> [StoreItem] {
        try await get("v1/stores/\(chain)/\(locationId)/items",
                      ["q": query, "onSale": onSale ? "true" : nil, "sort": sort, "limit": String(limit)])
    }

    // MARK: Deals

    /// Deals at stores near a point. minDiscount is a percentage.
    func deals(lat: Double, lng: Double, radiusMiles: Double = 5, minDiscount: Int = 10,
               query: String? = nil, chain: String? = nil, limit: Int = 20) async throws -> [Deal] {
        try await get("v1/deals",
                      ["lat": String(lat), "lng": String(lng), "radiusMiles": String(radiusMiles),
                       "minDiscount": String(minDiscount), "q": query, "chain": chain,
                       "limit": String(limit)])
    }

    /// Deals at one specific store.
    func deals(chain: String, locationId: String, minDiscount: Int = 10,
               query: String? = nil, limit: Int = 20) async throws -> [Deal] {
        try await get("v1/deals",
                      ["chain": chain, "locationId": locationId, "minDiscount": String(minDiscount),
                       "q": query, "limit": String(limit)])
    }
}