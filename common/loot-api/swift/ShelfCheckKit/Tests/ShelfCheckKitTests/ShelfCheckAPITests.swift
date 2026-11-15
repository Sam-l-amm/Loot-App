import XCTest
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import ShelfCheckKit

// MARK: - Test helpers

/// Intercepts requests so the client can be tested without a server.
final class StubURLProtocol: URLProtocol {
    static var handler: ((URLRequest) -> (Int, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let (status, data) = handler(request)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
                                       headerFields: ["Content-Type": "application/json"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

private func makeAPI(status: Int = 200, json: String, apiKey: String? = nil,
                     capture: @escaping (URLRequest) -> Void = { _ in }) -> ShelfCheckAPI {
    StubURLProtocol.handler = { request in
        capture(request)
        return (status, Data(json.utf8))
    }
    let config = URLSessionConfiguration.ephemeral
    config.protocolClasses = [StubURLProtocol.self]
    return ShelfCheckAPI(baseURL: URL(string: "http://test.local")!,
                         apiKey: apiKey,
                         session: URLSession(configuration: config))
}

private func queryItems(_ request: URLRequest) -> [String: String] {
    let comps = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)!
    return Dictionary(uniqueKeysWithValues: (comps.queryItems ?? []).map { ($0.name, $0.value ?? "") })
}

private let itemJSON = #"{"_id":"m1","name":"Milk","brand":null,"size":"1 gal","image":null,"upc":"0001"}"#

private let storeJSON = """
{"chain":"ralphs","locationId":"70300185","name":"Ralphs, 5245 W Centinela Ave",
"address":"Los Angeles, CA 90045","distanceMiles":2.5,"geoPrecision":"zip-centroid"}
"""

// MARK: - Tests (JSON shapes match what the Node API returns)

final class ShelfCheckAPITests: XCTestCase {

    func testSearchDecodesItemsAndSendsQuery() async throws {
        var seen: URLRequest?
        let api = makeAPI(json: """
        {"data":[{"_id":"1200025069","name":"Mug Root Beer Floats Vanilla Howler","brand":"mug",
        "size":"12 fl oz","image":"https://example.com/x.jpeg","upc":"0001200025069",
        "chains":["pavilions","ralphs","vons"]}]}
        """, capture: { seen = $0 })

        let items = try await api.search("root beer", limit: 5)

        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].id, "1200025069")
        XCTAssertEqual(items[0].chains?.count, 3)
        XCTAssertEqual(seen?.url?.path, "/v1/items/search")
        let q = queryItems(seen!)
        XCTAssertEqual(q["q"], "root beer")
        XCTAssertEqual(q["limit"], "5")
        XCTAssertNil(q["chain"])
    }

    func testDealsDecodeAndSendLocation() async throws {
        var seen: URLRequest?
        let api = makeAPI(json: """
        {"data":[{"item":\(itemJSON),"chain":"ralphs","price":3,"regularPrice":4,"discountPct":25,
        "savings":1,"promoLabels":[],"size":"1 gal","soldBy":"UNIT","store":\(storeJSON),
        "storesWithDeal":3,"fetchedAt":"2026-10-05T22:31:24.944Z"}],
        "meta":{"storesSearched":5,"minDiscount":10}}
        """, capture: { seen = $0 })

        let deals = try await api.deals(lat: 33.96, lng: -118.40, radiusMiles: 5, minDiscount: 10)

        XCTAssertEqual(deals.count, 1)
        let deal = deals[0]
        XCTAssertEqual(deal.id, "m1-ralphs")
        XCTAssertEqual(deal.discountPct, 25)
        XCTAssertEqual(deal.store?.geoPrecision, "zip-centroid")
        XCTAssertNotNil(deal.fetchedAt)
        XCTAssertEqual(seen?.url?.path, "/v1/deals")
        let q = queryItems(seen!)
        XCTAssertEqual(q["lat"], "33.96")
        XCTAssertEqual(q["lng"], "-118.4")
        XCTAssertEqual(q["minDiscount"], "10")
    }

    func testDatesWithoutFractionalSecondsDecode() async throws {
        let api = makeAPI(json: """
        {"data":[{"item":\(itemJSON),"chain":"vons","price":2,"regularPrice":4,"discountPct":50,
        "savings":2,"storesWithDeal":1,"fetchedAt":"2026-10-05T22:31:24Z"}]}
        """)
        let deals = try await api.deals(chain: "vons", locationId: "4700")
        XCTAssertNotNil(deals.first?.fetchedAt)
        XCTAssertNil(deals.first?.store)
    }

    func testNearbyPricesIgnoreUnknownFields() async throws {
        var seen: URLRequest?
        let listing = """
        {"_id":"ralphs:70300185:0001","itemId":"m1","chain":"ralphs","locationKey":"70300185",
        "price":3,"regularPrice":4,"onSale":true,"loyaltyPrice":null,"promoLabels":[],
        "size":"1 gal","soldBy":"UNIT","inStock":null,"fetchedAt":"2026-10-05T22:31:24.944Z",
        "builtBy":"build-prices","store":\(storeJSON)}
        """
        let api = makeAPI(json: """
        {"data":{"item":\(itemJSON),"cheapest":\(listing),"prices":[\(listing),\(listing)],
        "storesSearched":4}}
        """, capture: { seen = $0 })

        let result = try await api.nearbyPrices(for: "m1", lat: 33.96, lng: -118.40, radiusMiles: 10)

        XCTAssertEqual(result.prices.count, 2)
        XCTAssertEqual(result.storesSearched, 4)
        XCTAssertEqual(result.cheapest?.store?.locationId, "70300185")
        XCTAssertEqual(seen?.url?.path, "/v1/items/m1/prices")
        XCTAssertNil(queryItems(seen!)["chain"])
    }

    func testChainLevelPrices() async throws {
        let listing = #"{"chain":"vons","price":2.8,"regularPrice":4,"onSale":true,"promoLabels":["Buy 4"]}"#
        let api = makeAPI(json: """
        {"data":{"item":\(itemJSON),"cheapest":\(listing),
        "byChain":[{"chain":"vons","storesCarrying":2,"cheapest":\(listing)}]}}
        """)
        let result = try await api.prices(for: "m1")
        XCTAssertEqual(result.byChain.first?.id, "vons")
        XCTAssertEqual(result.byChain.first?.storesCarrying, 2)
        XCTAssertEqual(result.cheapest?.promoLabels?.first, "Buy 4")
    }

    func testStoreItemsPathAndQuery() async throws {
        var seen: URLRequest?
        let api = makeAPI(json: """
        {"data":[{"item":\(itemJSON),"price":3,"regularPrice":4,"onSale":true,"discountPct":25,
        "loyaltyPrice":null,"promoLabels":[],"size":"1 gal","soldBy":"UNIT","inStock":null,
        "fetchedAt":"2026-10-05T22:31:24.944Z"}],"meta":{}}
        """, capture: { seen = $0 })

        let items = try await api.storeItems(chain: "ralphs", locationId: "70300185", query: "milk")
        XCTAssertEqual(items.first?.id, "m1")
        XCTAssertEqual(seen?.url?.path, "/v1/stores/ralphs/70300185/items")
        XCTAssertEqual(queryItems(seen!)["q"], "milk")
        XCTAssertNil(queryItems(seen!)["onSale"])

        _ = try await api.storeItems(chain: "ralphs", locationId: "70300185", query: "milk", onSale: true)
        XCTAssertEqual(queryItems(seen!)["onSale"], "true")
    }

    func testNearbyStoresDecode() async throws {
        let api = makeAPI(json: """
        {"data":[{"_id":"ralphs:70300185","chain":"ralphs","locationId":"70300185",
        "name":"Ralphs, 5245 W Centinela Ave","address":"Los Angeles, CA 90045","postalCode":"90045",
        "city":"Los Angeles","geoPrecision":"zip-centroid",
        "location":{"type":"Point","coordinates":[-118.3941,33.9631]},
        "distanceMeters":3200,"distanceMiles":2}]}
        """)
        let stores = try await api.nearbyStores(lat: 33.96, lng: -118.40)
        XCTAssertEqual(stores.first?.id, "ralphs:70300185")
        XCTAssertEqual(stores.first?.distanceMiles, 2)
    }

    func testServerErrorBodyIsSurfaced() async {
        let api = makeAPI(status: 503, json:
            #"{"error":{"code":"GEO_UNAVAILABLE","message":"Store location data is not available yet"}}"#)
        do {
            _ = try await api.nearbyStores(lat: 33.96, lng: -118.40)
            XCTFail("expected an error")
        } catch let error as APIError {
            guard case .server(let status, let code, _) = error else { return XCTFail("wrong case") }
            XCTAssertEqual(status, 503)
            XCTAssertEqual(code, "GEO_UNAVAILABLE")
            XCTAssertEqual(error.errorDescription, "Store locations aren't available yet.")
        } catch {
            XCTFail("unexpected error: \(error)")
        }
    }

    func testApiKeyHeaderIsSentWhenConfigured() async throws {
        var seen: URLRequest?
        let api = makeAPI(json: #"{"data":[]}"#, apiKey: "secret", capture: { seen = $0 })
        _ = try await api.search("milk")
        XCTAssertEqual(seen?.value(forHTTPHeaderField: "x-api-key"), "secret")
    }

    func testNoApiKeyHeaderByDefault() async throws {
        var seen: URLRequest?
        let api = makeAPI(json: #"{"data":[]}"#, capture: { seen = $0 })
        _ = try await api.search("milk")
        XCTAssertNil(seen?.value(forHTTPHeaderField: "x-api-key"))
    }

    func testUnauthorizedAndRateLimitMessages() async {
        let unauthorized = makeAPI(status: 401, json:
            #"{"error":{"code":"UNAUTHORIZED","message":"Missing or invalid API key"}}"#)
        do {
            _ = try await unauthorized.search("milk")
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual((error as? APIError)?.errorDescription, "The API key is missing or invalid.")
        }

        let limited = makeAPI(status: 429, json:
            #"{"error":{"code":"RATE_LIMITED","message":"Too many requests, try again shortly"}}"#)
        do {
            _ = try await limited.search("milk")
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual((error as? APIError)?.errorDescription, "Too many requests. Please try again shortly.")
        }
    }

    func testMalformedBodyThrows() async {
        let api = makeAPI(json: #"{"unexpected":true}"#)
        do {
            _ = try await api.search("milk")
            XCTFail("expected a decoding error")
        } catch {
            // any error is fine: the response did not match the expected shape
        }
    }
}
