//
//  Components.swift
//  Loot
//

import SwiftUI

/// The chest logo (LootAppIconAlt image set: white line art on black).
struct LootChestLogo: View {
    var size: CGFloat = 28

    var body: some View {
        Image("LootAppIconAlt")
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
    }
}

/// Store logo beside the store name. Shows the chest when there is no logo URL.
struct StoreLogoView: View {
    let url: URL?
    var size: CGFloat = 44

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.22, style: .continuous)
        Group {
            if let url {
                RemoteLogo(url: url, size: size)
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Theme.border, lineWidth: 1))
    }

    private var placeholder: some View {
        ZStack {
            Color.black
            LootChestLogo(size: size * 0.6)
        }
    }
}

/// Downloads the logo and decodes it here, so failures are logged with their real reason.
struct RemoteLogo: View {
    let url: URL
    let size: CGFloat
    @State private var image: UIImage?

    var body: some View {
        if let image {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .padding(size * 0.05)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.white)
        } else {
            ZStack {
                Color.black
                LootChestLogo(size: size * 0.6)
            }
            .task(id: url) {
                await load()
            }
        }
    }

    private func load() async {
        do {
            var request = URLRequest(url: url)
            request.setValue("image/png,image/*;q=0.8", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: request)
            let status = (response as? HTTPURLResponse)?.statusCode ?? -1
            guard status == 200 else {
                print("Logo.dev: HTTP \(status) for \(url.host ?? "unknown host")")
                return
            }
            guard let decoded = UIImage(data: data) else {
                print("Logo.dev: could not decode \(data.count) bytes for \(url.host ?? "unknown host")")
                return
            }
            image = decoded
        } catch {
            print("Logo.dev: \(error.localizedDescription) for \(url.host ?? "unknown host")")
        }
    }
}

struct StoreRow: View {
    let store: Store

    var body: some View {
        HStack(spacing: 12) {
            StoreLogoView(url: store.logoURL, size: 44)

            VStack(alignment: .leading, spacing: 2) {
                Text(store.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundColor(.black)
                Text("\(store.distanceMiles, specifier: "%.1f") mi away")
                    .font(.caption.weight(.semibold))
                    .foregroundColor(Theme.accent)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundColor(.gray)
        }
        .padding(12)
        .lootCard()
    }
}

struct ProductRow: View {
    let product: Product

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(product.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.black)
                Text(product.size)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Spacer()

            PriceLabel(product: product)
        }
        .padding(14)
    }
}

struct PriceLabel: View {
    let product: Product

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            if let original = product.originalPrice {
                Text(original, format: .currency(code: "USD"))
                    .font(.caption)
                    .strikethrough()
                    .foregroundColor(.secondary)
            }
            Text(product.price, format: .currency(code: "USD"))
                .font(.subheadline.weight(.bold))
                .foregroundColor(product.isOnSale ? Theme.accent : .black)
        }
    }
}

/// Holds a section's place when there is nothing to show yet.
struct EmptyStateCard: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .semibold))
                .foregroundColor(.gray)
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundColor(.black)
                .multilineTextAlignment(.center)
            Text(detail)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 16)
        .lootCard()
    }
}

/// A saved grocery list: name, item count, and checked count. The menu renames or deletes it.
/// Pass onOpen to make the card tappable.
struct GroceryListCard: View {
    let list: GroceryList
    var onOpen: (() -> Void)? = nil
    @EnvironmentObject var appState: AppState
    @State private var showRename = false
    @State private var newName = ""
    @State private var confirmDelete = false

    var body: some View {
        let checked = list.items.filter(\.isChecked).count
        HStack(spacing: 8) {
            Button {
                onOpen?()
            } label: {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(list.name)
                            .font(.body.weight(.bold))
                            .foregroundColor(.black)
                        Text("\(list.items.count) \(list.items.count == 1 ? "item" : "items") · \(checked) checked")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Spacer(minLength: 0)
                    if onOpen != nil {
                        Image(systemName: "chevron.right")
                            .foregroundColor(.gray)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(onOpen == nil)

            Menu {
                Button {
                    newName = list.name
                    showRename = true
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.title3)
                    .foregroundColor(.black)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("List options")
        }
        .padding(16)
        .lootCard()
        .alert("Rename list", isPresented: $showRename) {
            TextField("List name", text: $newName)
            Button("Save") {
                appState.renameList(list.id, to: newName)
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete \"\(list.name)\"?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete list", role: .destructive) {
                appState.deleteLists([list.id])
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes the list and every item on it.")
        }
    }
}
