import SwiftUI
import CoreLocation
import ShelfCheckKit

// Add to Info.plist:  NSLocationWhenInUseUsageDescription = "Used to find deals at stores near you."

// MARK: - Location

@MainActor
final class LocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var coordinate: CLLocationCoordinate2D?
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyKilometer // store-level accuracy is plenty
    }

    func request() {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways: manager.requestLocation()
        default: manager.requestWhenInUseAuthorization()
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse
            || manager.authorizationStatus == .authorizedAlways {
            manager.requestLocation()
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let coordinate = locations.last?.coordinate
        Task { @MainActor in self.coordinate = coordinate }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location error: \(error.localizedDescription)")
    }
}

// MARK: - View model

@MainActor
final class DealsViewModel: ObservableObject {
    @Published var deals: [Deal] = []
    @Published var isLoading = false
    @Published var errorMessage: String?

    private let api: ShelfCheckAPI
    init(api: ShelfCheckAPI = ShelfCheckAPI()) { self.api = api }

    func load(lat: Double, lng: Double) async {
        isLoading = true
        defer { isLoading = false }
        do {
            deals = try await api.deals(lat: lat, lng: lng, radiusMiles: 5, minDiscount: 10)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: - Views

struct DealsView: View {
    @StateObject private var viewModel = DealsViewModel()
    @StateObject private var location = LocationProvider()

    // The simulator has no real location. In debug builds, fall back to West LA,
    // where the sample data is. (Or use Simulator > Features > Location > Custom Location.)
    private var coordinate: CLLocationCoordinate2D? {
        #if DEBUG
        return location.coordinate ?? CLLocationCoordinate2D(latitude: 33.9631, longitude: -118.3941)
        #else
        return location.coordinate
        #endif
    }

    var body: some View {
        NavigationStack {
            List(viewModel.deals) { deal in
                DealRow(deal: deal)
            }
            .overlay {
                if viewModel.isLoading {
                    ProgressView()
                } else if let message = viewModel.errorMessage {
                    Text(message).foregroundStyle(.secondary).padding()
                } else if viewModel.deals.isEmpty {
                    Text("No deals found nearby.").foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Deals near you")
            .onAppear { location.request() }
            .task(id: coordinate?.latitude) {
                if let c = coordinate {
                    await viewModel.load(lat: c.latitude, lng: c.longitude)
                }
            }
        }
    }
}

struct DealRow: View {
    let deal: Deal

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: deal.item.image.flatMap(URL.init(string:))) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                Color.gray.opacity(0.15)
            }
            .frame(width: 60, height: 60)

            VStack(alignment: .leading, spacing: 4) {
                Text(deal.item.name).font(.headline).lineLimit(2)
                HStack(spacing: 6) {
                    Text(deal.price, format: .currency(code: "USD")).bold()
                    Text(deal.regularPrice, format: .currency(code: "USD"))
                        .strikethrough().foregroundStyle(.secondary)
                    Text("\(Int(deal.discountPct))% off").foregroundStyle(.green)
                }
                if let store = deal.store {
                    Text(storeLine(store)).font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }

    private func storeLine(_ store: StoreSummary) -> String {
        var parts = [store.name ?? store.chain.capitalized]
        if let miles = store.distanceMiles {
            // ZIP-based locations are approximate, so say "about"
            parts.append(store.geoPrecision == "exact"
                         ? String(format: "%.1f mi", miles)
                         : String(format: "about %.1f mi", miles))
        }
        return parts.joined(separator: " · ")
    }
}
