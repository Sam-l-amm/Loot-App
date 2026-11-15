import XCTest
import ShelfCheckKit

/// Runs against a REAL server. Skipped unless SHELFCHECK_API_URL is set, e.g.
///   macOS/Linux:        SHELFCHECK_API_URL=http://localhost:3000 swift test
///   Windows PowerShell: $env:SHELFCHECK_API_URL="http://localhost:3000"; swift test
/// For a hosted API that requires a key, also set SHELFCHECK_API_KEY.
final class LiveAPITests: XCTestCase {

    private func liveAPI() throws -> ShelfCheckAPI {
        guard let value = ProcessInfo.processInfo.environment["SHELFCHECK_API_URL"],
              let url = URL(string: value) else {
            throw XCTSkip("Set SHELFCHECK_API_URL (e.g. http://localhost:3000) to run live tests")
        }
        return ShelfCheckAPI(baseURL: url, apiKey: ProcessInfo.processInfo.environment["SHELFCHECK_API_KEY"])
    }

    func testSearchAndChainPrices() async throws {
        let api = try liveAPI()
        let items = try await api.search("milk", limit: 5)
        XCTAssertFalse(items.isEmpty, "search returned nothing")

        let prices = try await api.prices(for: items[0].id)
        XCTAssertEqual(prices.item.id, items[0].id)
    }

    func testDealsNearWestLA() async throws {
        let api = try liveAPI()
        do {
            let deals = try await api.deals(lat: 33.96, lng: -118.40, radiusMiles: 10,
                                            minDiscount: 10, limit: 5)
            for deal in deals { XCTAssertLessThan(deal.price, deal.regularPrice) }
        } catch APIError.server(_, let code, _) where code == "GEO_UNAVAILABLE" {
            throw XCTSkip("Store coordinates not loaded on the server yet")
        }
    }

    func testStoreItemsAtOneStore() async throws {
        let api = try liveAPI()
        let items = try await api.storeItems(chain: "ralphs", locationId: "70300185", query: "milk", limit: 5)
        let prices = items.map(\.price)
        XCTAssertEqual(prices, prices.sorted(), "default sort should be cheapest first")
    }
}
