//
//  GroceryPlanSheet.swift
//  Loot
//

import SwiftUI
import CoreLocation

/// Prices one list at the nearest stores. The user picks one store or several; the route map shows the trip.
struct GroceryPlanSheet: View {
    enum PlanChoice {
        case oneStore
        case multiStore
    }

    let listName: String
    let items: [GroceryItem]
    let stores: [Store]
    let origin: CLLocation?
    @Environment(\.dismiss) private var dismiss
    @StateObject private var scanner = PriceScanner()
    @State private var choice: PlanChoice?

    var body: some View {
        VStack(spacing: 0) {
            LootHeader(title: "Best Prices") {
                Button {
                    dismiss()
                } label: {
                    Text("Done")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .overlay(Capsule().strokeBorder(Color.white, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("\(listName): \(items.count) \(items.count == 1 ? "item" : "items")")
                        .font(.subheadline)
                        .foregroundColor(.secondary)

                    section("Your items") {
                        itemsCard
                    }

                    section("Choose a plan") {
                        optionCards
                    }

                    if let choice {
                        section(choice == .oneStore ? "One Store" : "Multiple Stores") {
                            if choice == .oneStore {
                                oneStoreResult
                            } else {
                                multiStoreResult
                            }
                        }
                    }

                    section("Your route") {
                        routeSection
                    }

                    Text(statusCaption)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color.white)
        .task {
            await scanner.scan(items, stores: stores, origin: origin)
        }
    }

    private var statusCaption: String {
        if origin == nil { return "Turn on location to compare nearby stores." }
        if let message = scanner.errorMessage { return message }
        if scanner.isScanning { return "Checking prices at the nearest stores..." }
        return DemoData.isEnabled ? DemoData.caption : "Only prices updated recently are used."
    }

    // MARK: - Items and plan choice

    private var itemsCard: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                Text(item.name)
                    .font(.body.weight(.semibold))
                    .foregroundColor(.black)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                if item.id != items.last?.id {
                    Divider().padding(.leading, 14)
                }
            }
        }
        .lootCard()
    }

    private var optionCards: some View {
        VStack(spacing: 12) {
            optionCard(.oneStore, title: "One Store",
                       detail: "Buy everything at the nearby store with the best average price for your list.")
            optionCard(.multiStore, title: "Multiple Stores",
                       detail: "Mix stores for the lowest total, counting the driving between them.")
        }
    }

    private func optionCard(_ option: PlanChoice, title: String, detail: String) -> some View {
        let selected = choice == option
        return Button {
            choice = option
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundColor(selected ? Theme.accent : .gray)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.body.weight(.bold))
                        .foregroundColor(.black)
                    Text(detail)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .lootCard()
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(selected ? Color.black : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Plans

    private var singlePlan: SingleStorePlan? {
        ShoppingPlan.singleStore(scanner.results, stores: stores)
    }

    private var multiPlan: MultiStorePlan? {
        ShoppingPlan.multiStore(scanner.results, stores: stores, origin: origin)
    }

    private var unavailable: [ItemQuote] {
        scanner.results.filter { $0.prices.isEmpty }
    }

    private var routeStores: [Store] {
        switch choice {
        case .oneStore:
            return singlePlan.map { [$0.store] } ?? []
        case .multiStore:
            return multiPlan?.stops.map(\.store) ?? []
        case nil:
            return []
        }
    }

    @ViewBuilder
    private var oneStoreResult: some View {
        if let plan = singlePlan {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    StoreLogoView(url: plan.store.logoURL, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(plan.store.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundColor(.black)
                        Text("\(plan.covered.count) of \(scanner.results.count) items · \(plan.store.distanceMiles, specifier: "%.1f") mi away")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }

                ForEach(plan.covered) { quote in
                    lineRow(quote.name, money(quote.prices[plan.store.id] ?? 0))
                }

                Divider()
                lineRow("Estimated total", money(plan.estimatedTotal), bold: true)
                lineRow("Average per item", money(plan.average))
                if !plan.missing.isEmpty {
                    Text("Not sold here: \(plan.missing.map(\.name).joined(separator: ", ")). Missing items are priced at the highest nearby price.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .lootCard()
        } else {
            EmptyStateCard(icon: "storefront", title: "No prices yet",
                           detail: "Nearby stores with prices for your items will show here.")
        }
    }

    @ViewBuilder
    private var multiStoreResult: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let plan = multiPlan {
                ForEach(plan.stops.indices, id: \.self) { index in
                    let stop = plan.stops[index]
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            Text("\(index + 1)")
                                .font(.subheadline.weight(.bold))
                                .foregroundColor(.white)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(Color.black))
                            StoreLogoView(url: stop.store.logoURL, size: 40)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(stop.store.name)
                                    .font(.subheadline.weight(.bold))
                                    .foregroundColor(.black)
                                Text("\(stop.store.distanceMiles, specifier: "%.1f") mi away")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            Spacer(minLength: 0)
                            Text(money(stop.subtotal))
                                .font(.caption.weight(.bold))
                                .foregroundColor(.black)
                        }

                        ForEach(stop.items) { quote in
                            lineRow(quote.name, money(quote.prices[stop.store.id] ?? 0))
                        }
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lootCard()
                }

                VStack(alignment: .leading, spacing: 8) {
                    lineRow("Total", money(plan.itemTotal), bold: true)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .lootCard()
            } else {
                EmptyStateCard(icon: "storefront", title: "No prices yet",
                               detail: "Nearby stores with prices for your items will show here.")
            }

            if !unavailable.isEmpty {
                Text("Not sold at nearby stores: \(unavailable.map(\.name).joined(separator: ", "))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    @ViewBuilder
    private var routeSection: some View {
        if choice == nil || routeStores.isEmpty {
            EmptyStateCard(icon: "map", title: "No route yet",
                           detail: "Choose a plan to see the route to your stores, in order.")
        } else {
            RouteMapView(stops: routeStores, origin: origin)
        }
    }

    // MARK: - Helpers

    private func lineRow(_ title: String, _ value: String, bold: Bool = false) -> some View {
        HStack {
            Text(title)
                .font(bold ? .subheadline.weight(.bold) : .subheadline)
                .foregroundColor(.black)
            Spacer()
            Text(value)
                .font(bold ? .subheadline.weight(.bold) : .subheadline)
                .foregroundColor(.black)
        }
    }

    private func money(_ value: Double) -> String {
        value.formatted(.currency(code: "USD"))
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.display(22))
                .foregroundColor(.black)
            content()
        }
    }
}
