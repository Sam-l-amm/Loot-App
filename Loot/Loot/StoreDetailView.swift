//
//  StoreDetailView.swift
//  Loot
//

import SwiftUI
import MapKit

struct StoreDetailView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var location: LocationManager
    @Environment(\.dismiss) private var dismiss
    let store: Store

    @State private var route: MKRoute?
    @State private var cameraPosition: MapCameraPosition = .automatic

    private var categories: [String] {
        Array(Set(appState.products.map(\.category))).sorted()
    }

    /// Driving time and distance once the route is known, otherwise straight-line distance.
    private var routeSummary: String {
        if let route {
            let miles = route.distance / 1609.34
            let minutes = max(1, Int((route.expectedTravelTime / 60).rounded()))
            return String(format: "%.1f mi · %d min drive", miles, minutes)
        }
        return String(format: "%.1f mi away", store.distanceMiles)
    }

    var body: some View {
        VStack(spacing: 0) {
            LootHeader(title: "Store")

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    backButton
                    header
                    routeCard
                    priceSections
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color.white)
        .toolbar(.hidden, for: .navigationBar)
        .task {
            await loadRoute()
        }
        .onChange(of: location.location) { _, _ in
            Task { await loadRoute() }
        }
    }

    /// Simple black arrow inside a black ring.
    private var backButton: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 16, weight: .bold))
                .foregroundColor(.black)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.white))
                .overlay(Circle().strokeBorder(Color.black, lineWidth: 1.5))
                .shadow(color: .black.opacity(0.08), radius: 6, y: 2)
        }
        .buttonStyle(.plain)
    }

    /// Logo sits on its own. Name and address share a rounded box with two shades of gray, no outline.
    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            StoreLogoView(url: store.logoURL, size: 75)

            VStack(spacing: 0) {
                Text(store.name)
                    .font(.display(28))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(white: 0.89))

                Text(store.address)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(white: 0.94))
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .frame(maxWidth: .infinity)
        }
    }

    /// Map with the driving route from the user's location to the store.
    private var routeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Map(position: $cameraPosition) {
                UserAnnotation()
                Marker(store.name, coordinate: store.coordinate)
                if let route {
                    MapPolyline(route.polyline)
                        .stroke(Color.blue, lineWidth: 6)
                }
            }
            .frame(height: 240)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            Label(routeSummary, systemImage: route == nil ? "location.fill" : "car.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.black)

            Button(action: openDirections) {
                Label("Get directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(Capsule().fill(Color.black))
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .lootCard()
    }

    @ViewBuilder
    private var priceSections: some View {
        if categories.isEmpty {
            EmptyStateCard(icon: "tag", title: "No information is available at this time",
                           detail: "Prices for this store will show up here once they are connected.")
        } else {
            if DemoData.isEnabled {
                Text(DemoData.caption)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            ForEach(categories, id: \.self) { category in
                itemSection(category)
            }
        }
    }

    private func itemSection(_ category: String) -> some View {
        let items = appState.products
            .filter { $0.category == category }
            .map { DemoData.priced($0, at: store) }
        return VStack(alignment: .leading, spacing: 10) {
            Text(category)
                .font(.display(22))
                .foregroundColor(.black)

            VStack(spacing: 0) {
                ForEach(items) { product in
                    ProductRow(product: product)
                    if product.id != items.last?.id {
                        Divider().padding(.leading, 14)
                    }
                }
            }
            .lootCard()
        }
    }

    /// Asks Apple Maps for the driving route once a location fix exists. Zooms the map to fit the route.
    private func loadRoute() async {
        guard route == nil, let source = location.location?.coordinate else { return }

        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: source))
        request.destination = MKMapItem(placemark: MKPlacemark(coordinate: store.coordinate))
        request.transportType = .automobile

        do {
            let response = try await MKDirections(request: request).calculate()
            guard let found = response.routes.first else { return }
            route = found
            // Pad the route's bounds so the line, both endpoints, and the pins are never cut off at the edges.
            let rect = found.polyline.boundingMapRect
            let pad = max(rect.size.width, rect.size.height) * 0.3
            let padded = MKMapRect(
                origin: MKMapPoint(x: rect.origin.x - pad, y: rect.origin.y - pad),
                size: MKMapSize(width: rect.size.width + 2 * pad, height: rect.size.height + 2 * pad)
            )
            cameraPosition = .rect(padded)
        } catch {
            print("Logo.dev: route unavailable: \(error.localizedDescription)")
        }
    }

    private func openDirections() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: store.coordinate))
        item.name = store.name
        item.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
        ])
    }
}
