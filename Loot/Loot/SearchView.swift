//
//  SearchView.swift
//  Loot
//

import SwiftUI

enum SearchMode: String, CaseIterable, Identifiable {
    case keyword = "Keyword"
    case foodItem = "Food item"
    case nearbyStores = "Nearby stores"

    var id: String { rawValue }

    var placeholder: String {
        switch self {
        case .keyword: "Search stores and items"
        case .foodItem: "Search food items"
        case .nearbyStores: "Search stores near you"
        }
    }
}

struct SearchView: View {
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var storeFinder: StoreFinder
    @State private var mode: SearchMode?
    @State private var query = ""
    @State private var addingProduct: Product?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                LootHeader(title: "Search")
                    .sheet(item: $addingProduct) { product in
                        AddToListSheet(product: product)
                    }

                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        modePills
                        searchField
                        results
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
    }

    private var modePills: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("How do you want to search?")
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.secondary)

            HStack(spacing: 8) {
                ForEach(SearchMode.allCases) { option in
                    Button {
                        mode = option
                    } label: {
                        Text(option.rawValue)
                            .font(.subheadline.weight(.bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundColor(mode == option ? .white : .black)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(Capsule().fill(mode == option ? Color.black : Color.white))
                            .overlay(Capsule().strokeBorder(Theme.border))
                            .shadow(color: .black.opacity(mode == option ? 0.25 : 0.06), radius: 8, y: 3)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.black)
            TextField(mode?.placeholder ?? "Pick a search type first", text: $query)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
        }
        .padding(.horizontal, 18)
        .frame(height: 54)
        .background(Capsule().fill(Color.white))
        .overlay(Capsule().strokeBorder(Theme.border))
        .shadow(color: .black.opacity(0.08), radius: 10, y: 4)
        .disabled(mode == nil)
        .opacity(mode == nil ? 0.5 : 1)
    }

    @ViewBuilder
    private var results: some View {
        if let mode {
            let stores = matchingStores(for: mode)
            let products = matchingProducts(for: mode)

            if !stores.isEmpty {
                Text("Stores")
                    .font(.display(22))
                    .foregroundColor(.black)
                VStack(spacing: 10) {
                    ForEach(stores) { store in
                        NavigationLink(value: store) {
                            StoreRow(store: store)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !products.isEmpty {
                Text("Items")
                    .font(.display(22))
                    .foregroundColor(.black)
                VStack(spacing: 0) {
                    ForEach(products) { product in
                        Button {
                            addingProduct = product
                        } label: {
                            HStack(spacing: 10) {
                                ProductRow(product: product)
                                Image(systemName: "plus.circle.fill")
                                    .font(.title2)
                                    .foregroundColor(Theme.accent)
                                    .padding(.trailing, 14)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if product.id != products.last?.id {
                            Divider().padding(.leading, 14)
                        }
                    }
                }
                .lootCard()
            }

            if stores.isEmpty && products.isEmpty {
                EmptyStateCard(icon: "magnifyingglass", title: "No results yet",
                               detail: "Nothing matches your search.")
            }
        } else {
            EmptyStateCard(icon: "slider.horizontal.3", title: "Pick a search type",
                           detail: "Choose keyword, food item, or nearby stores above.")
        }
    }

    private func matchingStores(for selected: SearchMode) -> [Store] {
        guard selected != .foodItem else { return [] }
        return storeFinder.stores.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
        }
    }

    private func matchingProducts(for selected: SearchMode) -> [Product] {
        guard selected != .nearbyStores else { return [] }
        return appState.products.filter {
            query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)
        }
    }
}
