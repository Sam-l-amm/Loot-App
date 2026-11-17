//
//  AddToListSheet.swift
//  Loot
//

import SwiftUI

/// Adds a searched item to one or more grocery lists. With no lists yet, the user creates one first.
struct AddToListSheet: View {
    let product: Product
    @EnvironmentObject var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var selectedIDs = Set<UUID>()
    @State private var newListName = ""

    private var trimmedName: String {
        newListName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            LootHeader(title: "Add to List") {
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
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(product.name)
                            .font(.body.weight(.bold))
                            .foregroundColor(.black)
                        Text(product.size)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    if appState.lists.isEmpty {
                        createFirstList
                    } else {
                        pickLists
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color.white)
    }

    private var createFirstList: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Create a grocery list to add this item to.")
                .font(.subheadline)
                .foregroundColor(.secondary)
            TextField("List name", text: $newListName)
                .font(.body)
                .padding(16)
                .lootCard()
            Button(action: createAndAdd) {
                Text("Create list and add")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Capsule().fill(Color.black))
            }
            .buttonStyle(.plain)
            .disabled(trimmedName.isEmpty)
            .opacity(trimmedName.isEmpty ? 0.4 : 1)
        }
    }

    private var pickLists: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Select one or more lists to add it to.")
                .font(.subheadline)
                .foregroundColor(.secondary)

            VStack(spacing: 0) {
                ForEach(appState.lists) { list in
                    listRow(list)
                    if list.id != appState.lists.last?.id {
                        Divider().padding(.leading, 14)
                    }
                }
            }
            .lootCard()

            Button(action: addToSelected) {
                Text("Add to \(selectedIDs.count) \(selectedIDs.count == 1 ? "list" : "lists")")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Capsule().fill(Color.black))
            }
            .buttonStyle(.plain)
            .disabled(selectedIDs.isEmpty)
            .opacity(selectedIDs.isEmpty ? 0.4 : 1)
        }
    }

    private func listRow(_ list: GroceryList) -> some View {
        let onList = list.items.contains { $0.name.caseInsensitiveCompare(product.name) == .orderedSame }
        let selected = selectedIDs.contains(list.id)
        return Button {
            guard !onList else { return }
            if selected {
                selectedIDs.remove(list.id)
            } else {
                selectedIDs.insert(list.id)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: (onList || selected) ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundColor(selected && !onList ? Theme.accent : .gray)
                VStack(alignment: .leading, spacing: 2) {
                    Text(list.name)
                        .font(.body.weight(.semibold))
                        .foregroundColor(.black)
                    Text(onList ? "Already on this list" : "\(list.items.count) items")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func addToSelected() {
        for id in selectedIDs {
            appState.addItem(named: product.name, to: id)
        }
        dismiss()
    }

    private func createAndAdd() {
        guard let id = appState.createList(named: trimmedName) else { return }
        appState.addItem(named: product.name, to: id)
        dismiss()
    }
}
