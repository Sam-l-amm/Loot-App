//
//  HomeView.swift
//  Loot
//

import SwiftUI
import MapKit

/// Dashboard. Locks itself on every appearance, so the location gate shows each
/// time the user comes back to Home (including from a store page).
struct HomeView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var location: LocationManager
    @EnvironmentObject var storeFinder: StoreFinder
    var onOpenSearch: () -> Void

    @State private var cameraPosition: MapCameraPosition = .userLocation(fallback: .automatic)

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                LootHeader(title: "Loot")

                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        mapSection
                        searchBar
                        nearbySection
                        savedListsSection
                        recentlySection
                        mostViewedSection
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .background(Color.white)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Store.self) { store in
                StoreDetailView(store: store)
            }
        }
        .overlay {
            if !appState.dashboardUnlocked {
                LocationGateView()
            }
        }
        .onAppear {
            appState.lockDashboard()
        }
        .onChange(of: location.location) { _, newValue in
            guard let newValue else { return }
            fitCamera()
            Task { await storeFinder.search(near: newValue) }
        }
        .onChange(of: storeFinder.stores) { _, _ in
            fitCamera()
        }
    }

    /// Zooms the map so the user and the three closest stores all fit on screen.
    private func fitCamera() {
        var points: [CLLocationCoordinate2D] = []
        if let here = location.location?.coordinate {
            points.append(here)
        }
        points += storeFinder.stores.prefix(3).map(\.coordinate)
        guard !points.isEmpty else { return }

        let minLat = points.map(\.latitude).min() ?? 0
        let maxLat = points.map(\.latitude).max() ?? 0
        let minLon = points.map(\.longitude).min() ?? 0
        let maxLon = points.map(\.longitude).max() ?? 0

        let center = CLLocationCoordinate2D(latitude: (minLat + maxLat) / 2,
                                            longitude: (minLon + maxLon) / 2)
        let span = MKCoordinateSpan(latitudeDelta: max((maxLat - minLat) * 1.5, 0.012),
                                    longitudeDelta: max((maxLon - minLon) * 1.5, 0.012))
        withAnimation {
            cameraPosition = .region(MKCoordinateRegion(center: center, span: span))
        }
    }

    /// Top third of the screen: your position with nearby stores pinned.
    private var mapSection: some View {
        ZStack(alignment: .topLeading) {
            Map(position: $cameraPosition) {
                UserAnnotation()
                ForEach(Array(storeFinder.stores.prefix(3))) { store in
                    Annotation(store.name, coordinate: store.coordinate) {
                        StoreMapPin(store: store)
                    }
                }
            }

            Text(location.placeName ?? "Locating you")
                .font(.subheadline.weight(.bold))
                .foregroundColor(.black)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Capsule().fill(.ultraThinMaterial))
                .padding(12)
        }
        .frame(height: 290)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.border))
        .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
    }

    private var searchBar: some View {
        Button(action: onOpenSearch) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.black)
                Text("Search products or stores")
                    .foregroundColor(.secondary)
                Spacer()
            }
            .padding(.horizontal, 18)
            .frame(height: 54)
            .background(Capsule().fill(Color.white))
            .overlay(Capsule().strokeBorder(Theme.border))
            .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
        }
        .buttonStyle(.plain)
    }

    private var nearbySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Nearby stores")

            if storeFinder.stores.isEmpty {
                EmptyStateCard(icon: "storefront", title: "No stores found yet",
                               detail: "Stores near you will show on the map and here.")
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(storeFinder.stores) { store in
                            NavigationLink(value: store) {
                                VStack(alignment: .leading, spacing: 10) {
                                    StoreLogoView(url: store.logoURL, size: 48)
                                    Text(store.name)
                                        .font(.subheadline.weight(.bold))
                                        .foregroundColor(.black)
                                    Text("\(store.distanceMiles, specifier: "%.1f") mi away")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                .padding(14)
                                .frame(width: 150, alignment: .leading)
                                .lootCard()
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
    }

    private var savedListsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Saved lists")
            if appState.lists.isEmpty {
                EmptyStateCard(icon: "bookmark", title: "No saved lists yet",
                               detail: "Lists you save will show up here.")
            } else {
                VStack(spacing: 12) {
                    ForEach(appState.lists) { list in
                        GroceryListCard(list: list)
                    }
                }
            }
        }
    }

    private var recentlySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Recently viewed stores")

            if appState.recentlyViewed.isEmpty {
                EmptyStateCard(icon: "clock", title: "Nothing viewed yet",
                               detail: "Stores you open will appear here.")
            } else {
                ForEach(appState.recentlyViewed) { store in
                    NavigationLink(value: store) {
                        StoreRow(store: store)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var mostViewedSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("Most viewed items")

            if appState.mostViewed.isEmpty {
                EmptyStateCard(icon: "chart.bar", title: "No items viewed yet",
                               detail: "The items you look at most will appear here.")
            } else {
                VStack(spacing: 0) {
                    ForEach(appState.mostViewed) { product in
                        ProductRow(product: product)
                        if product.id != appState.mostViewed.last?.id {
                            Divider().padding(.leading, 14)
                        }
                    }
                }
                .lootCard()
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.display(22))
            .foregroundColor(.black)
    }
}
