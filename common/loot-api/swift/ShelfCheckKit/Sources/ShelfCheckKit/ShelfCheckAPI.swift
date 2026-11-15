import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking // URLSession lives here on Linux and Windows
#endif

// MARK: - Envelope and errors

/// Every successful response is { "data": ..., "meta": ... } (meta is optional and ignored here).
struct APIResponse<T: Decodable>: Decodable { let data: T }

private struct APIErrorBody: Decodable {
    struct Inner: Decodable { let code: String; let message: String }
    let error: Inner
}

public enum APIError: LocalizedError {
    case invalidResponse
    case server(status: Int, code: String?, message: String?)

    public var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "The server sent an unexpected response."
        case .server(let status, let code, let message):
            if code == "GEO_UNAVAILABLE" { return "Store locations aren't available yet." }
            if code == "UNAUTHORIZED" { return "The API key is missing or invalid." }
            if code == "RATE_LIMITED" { return "Too many requests. Please try again shortly." }
            return message ?? "Server error (\(status))."
        }
    }
}

// MARK: - Models

public struct Item: Decodable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let brand: String?
    public let size: String?
    public let image: String?
    public let upc: String?
    public let chains: [String]?   // present in search results only

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case name, brand, size, image, upc, chains
    }
}

/// Short store description embedded in prices, deals and store-item responses.
public struct StoreSummary: Decodable, Sendable {
    public let chain: String
    public let locationId: String
    public let name: String?
    public let address: String?
    public let distanceMiles: Double?
    /// "zip-centroid" means the position is approximate; "exact" means real coordinates.
    public let geoPrecision: String?
}

/// A store returned by /v1/stores/nearby.
public struct Store: Decodable, Identifiable, Sendable {
    public let id: String
    public let chain: String
    public let locationId: String
    public let name: String?
    public let address: String?
    public let postalCode: String?
    public let city: String?
    public let geoPrecision: String?
    public let distanceMiles: Double?

    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case chain, locationId, name, address, postalCode, city, geoPrecision, distanceMiles
    }
}

/// One price at one store (also used for the chain-level "cheapest" entries).
public struct Listing: Decodable, Sendable {
    public let chain: String
    public let price: Double
    public let regularPrice: Double?
    public let onSale: Bool
    public let loyaltyPrice: Double?
    public let promoLabels: [String]?
    public let size: String?
    public let inStock: Bool?
    public let fetchedAt: Date?
    public let store: StoreSummary?   // present in nearby-price responses
}

/// /v1/items/:id/prices (no location): cheapest listing per chain.
public struct ChainPrice: Decodable, Identifiable, Sendable {
    public let chain: String
    public let storesCarrying: Int
    public let cheapest: Listing
    public var id: String { chain }
}

public struct PriceComparison: Decodable, Sendable {
    public let item: Item
    public let cheapest: Listing?
    public let byChain: [ChainPrice]
}

/// /v1/items/:id/prices?lat=&lng= : prices at nearby stores, cheapest first.
public struct NearbyPrices: Decodable, Sendable {
    public let item: Item
    public let cheapest: Listing?
    public let prices: [Listing]
    public let storesSearched: Int
}

/// /v1/deals : one entry per item per chain, biggest discount first.
public struct Deal: Decodable, Identifiable, Sendable {
    public let item: Item
    public let chain: String
    public let price: Double
    public let regularPrice: Double
    public let discountPct: Double
    public let savings: Double
    public let promoLabels: [String]?
    public let size: String?
    public let soldBy: String?
    public let store: StoreSummary?
    public let storesWithDeal: Int
    public let fetchedAt: Date?

    public var id: String { "\(item.id)-\(chain)" }
}

/// /v1/stores/:chain/:locationId/items : an item's price at one specific store.
public struct StoreItem: Decodable, Identifiable, Sendable {
    public let item: Item
    public let price: Double
    public let regularPrice: Double?
    public let onSale: Bool
    public let discountPct: Double
    public let loyaltyPrice: Double?
    public let promoLabels: [String]?
    public let size: String?
    public let soldBy: String?
    public let inStock: Bool?
    public let fetchedAt: Date?

    public var id: String { item.id }
}

// MARK: - Dates

private func parseISO8601(_ s: String) -> Date? {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = formatter.date(from: s) { return date }
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.date(from: s)
}

private func makeDecoder() -> JSONDecoder {
    let decoder = JSONDecoder()
    // Mongo dates arrive as ISO 8601, usually with fractional seconds
    decoder.dateDecodingStrategy = .custom { decoder in
        let s = try decoder.singleValueContainer().decode(String.self)
        if let date = parseISO8601(s) { return date }
        throw DecodingError.dataCorrupted(
            .init(codingPath: decoder.codingPath, debugDescription: "Bad date: \(s)"))
    }
    return decoder
}

// MARK: - Client

public struct ShelfCheckAPI {
    // Simulator:       http://localhost:3000
    // Physical iPhone: your computer's LAN IP, e.g. http://192.168.1.20:3000
    // Production:      your https:// URL (iOS blocks plain http by default)
    // The key is sent as the x-api-key header. Leave nil when the API runs locally without keys.
    // Note: a key shipped inside an app can be extracted, so treat it as a team/dev credential.
    private let baseURL: URL
    private let apiKey: String?
    private let session: URLSession

    public init(baseURL: URL = URL(string: "http://localhost:3000")!,
                apiKey: String? = nil,
                session: URLSession = .shared) {
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.session = session
    }

    // MARK: Core request

    private func fetch(_ request: URLRequest) async throws -> (Data, URLResponse) {
        #if canImport(FoundationNetworking)
        return try await withCheckedThrowingContinuation { continuation in
            session.dataTask(with: request) { data, response, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let data, let response {
                    continuation.resume(returning: (data, response))
                } else {
                    continuation.resume(throwing: APIError.invalidResponse)
                }
            }.resume()
        }
        #else
        return try await session.data(for: request)
        #endif
    }

    private func get<T: Decodable>(_ path: String, _ query: [String: String?] = [:]) async throws -> T {
        var comps = URLComponents(url: baseURL.appendingPathComponent(path),
                                  resolvingAgainstBaseURL: false)!
        let items = query.compactMap { key, value in
            value.map { URLQueryItem(name: key, value: $0) }
        }
        if !items.isEmpty { comps.queryItems = items }

        var request = URLRequest(url: comps.url!)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let apiKey { request.setValue(apiKey, forHTTPHeaderField: "x-api-key") }

        let (data, response) = try await fetch(request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }

        let decoder = makeDecoder()
        guard (200..<300).contains(http.statusCode) else {
            let body = try? decoder.decode(APIErrorBody.self, from: data)
            throw APIError.server(status: http.statusCode,
                                  code: body?.error.code,
                                  message: body?.error.message)
        }
        return try decoder.decode(APIResponse<T>.self, from: data).data
    }

    // MARK: Items

    public func search(_ query: String, chain: String? = nil, limit: Int = 20) async throws -> [Item] {
        try await get("v1/items/search", ["q": query, "chain": chain, "limit": String(limit)])
    }

    public func item(_ id: String) async throws -> Item {
        try await get("v1/items/\(id)")
    }

    /// Cheapest listing per chain, no location needed.
    public func prices(for itemId: String) async throws -> PriceComparison {
        try await get("v1/items/\(itemId)/prices")
    }

    /// Prices at stores near a point, cheapest first.
    public func nearbyPrices(for itemId: String, lat: Double, lng: Double,
                             radiusMiles: Double = 10, chain: String? = nil) async throws -> NearbyPrices {
        try await get("v1/items/\(itemId)/prices",
                      ["lat": String(lat), "lng": String(lng),
                       "radiusMiles": String(radiusMiles), "chain": chain])
    }

    // MARK: Stores

    public func nearbyStores(lat: Double, lng: Double, radiusMiles: Double = 10,
                             chain: String? = nil, limit: Int = 25) async throws -> [Store] {
        try await get("v1/stores/nearby",
                      ["lat": String(lat), "lng": String(lng), "radiusMiles": String(radiusMiles),
                       "chain": chain, "limit": String(limit)])
    }

    /// Search for an item at one specific store. sort: "price" (default), "discount" or "name".
    public func storeItems(chain: String, locationId: String, query: String,
                           onSale: Bool = false, sort: String = "price", limit: Int = 20) async throws -> [StoreItem] {
        try await get("v1/stores/\(chain)/\(locationId)/items",
                      ["q": query, "onSale": onSale ? "true" : nil, "sort": sort, "limit": String(limit)])
    }

    // MARK: Deals

    /// Deals at stores near a point. minDiscount is a percentage.
    public func deals(lat: Double, lng: Double, radiusMiles: Double = 5, minDiscount: Int = 10,
                      query: String? = nil, chain: String? = nil, limit: Int = 20) async throws -> [Deal] {
        try await get("v1/deals",
                      ["lat": String(lat), "lng": String(lng), "radiusMiles": String(radiusMiles),
                       "minDiscount": String(minDiscount), "q": query, "chain": chain,
                       "limit": String(limit)])
    }

    /// Deals at one specific store.
    public func deals(chain: String, locationId: String, minDiscount: Int = 10,
                      query: String? = nil, limit: Int = 20) async throws -> [Deal] {
        try await get("v1/deals",
                      ["chain": chain, "locationId": locationId, "minDiscount": String(minDiscount),
                       "q": query, "limit": String(limit)])
    }
}
