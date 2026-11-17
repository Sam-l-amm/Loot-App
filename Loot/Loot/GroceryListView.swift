//
//  GroceryListView.swift
//  Loot
//

import SwiftUI

/// Lists screen: create a grocery list, then tap a list to open its items. Back returns to the lists.
struct GroceryListView: View {
    @EnvironmentObject var appState: AppState
    @State private var openListID: UUID?
    @State private var showNewList = false
    @State private var newListName = ""

    var body: some View {
        Group {
            if let id = openListID, appState.list(id) != nil {
                ListDetailView(listID: id, onBack: { openListID = nil })
            } else {
                listsScreen
            }
        }
        .background(Color.white)
        .alert("New grocery list", isPresented: $showNewList) {
            TextField("List name", text: $newListName)
            Button("Create", action: createList)
            Button("Cancel", role: .cancel) {
                newListName = ""
            }
        } message: {
            Text("Give your list a name.")
        }
    }

    private var listsScreen: some View {
        VStack(spacing: 0) {
            LootHeader(title: "Grocery List") {
                Button {
                    newListName = ""
                    showNewList = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("New list")
            }

            VStack(alignment: .leading, spacing: 18) {
                Text("Create a list, then tap it to add items.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                if appState.lists.isEmpty {
                    EmptyStateCard(icon: "cart", title: "No lists yet",
                                   detail: "Tap + to create your first grocery list.")
                } else {
                    ScrollView {
                        VStack(spacing: 12) {
                            ForEach(appState.lists) { list in
                                GroceryListCard(list: list, onOpen: { openListID = list.id })
                            }
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func createList() {
        appState.createList(named: newListName)
        newListName = ""
    }
}

/// One list's items: add, check off, select and delete, and find the best prices.
private struct ListDetailView: View {
    let listID: UUID
    let onBack: () -> Void
    @EnvironmentObject var appState: AppState
    @EnvironmentObject var storeFinder: StoreFinder
    @EnvironmentObject var locationManager: LocationManager
    @State private var isAdding = false
    @State private var newItemName = ""
    @State private var isSelecting = false
    @State private var selectedIDs = Set<UUID>()
    @State private var showPlan = false
    @State private var showRename = false
    @State private var newName = ""
    @State private var confirmDelete = false
    @FocusState private var nameFieldFocused: Bool

    private var list: GroceryList? {
        appState.list(listID)
    }

    private var items: [GroceryItem] {
        list?.items ?? []
    }

    var body: some View {
        VStack(spacing: 0) {
            LootHeader(title: list?.name ?? "List") {
                HStack(spacing: 8) {
                    Button(action: toggleSelecting) {
                        Image(systemName: isSelecting ? "checkmark" : "pencil")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 36, height: 36)
                            .overlay(Circle().strokeBorder(Color.white, lineWidth: 1.5))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(isSelecting ? "Done selecting" : "Select items")

                    Menu {
                        Button {
                            newName = list?.name ?? ""
                            showRename = true
                        } label: {
                            Label("Rename list", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            confirmDelete = true
                        } label: {
                            Label("Delete list", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("List options")

                    if !isSelecting {
                        Button(action: startAdding) {
                            Image(systemName: "plus")
                                .font(.system(size: 22, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Add item")
                    }
                }
            }

            VStack(alignment: .leading, spacing: 18) {
                Button(action: onBack) {
                    Label("All lists", systemImage: "chevron.left")
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(.black)
                }
                .buttonStyle(.plain)

                Text(isSelecting
                     ? "Tap items to select them, then delete."
                     : "Tap + to add an item. Tap the pencil to select items to remove.")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                if items.isEmpty && !isAdding {
                    EmptyStateCard(icon: "cart", title: "This list is empty",
                                   detail: "Tap + to add your first item.")
                } else {
                    List {
                        ForEach(items) { item in
                            itemRow(item)
                        }
                        if isAdding {
                            addRow
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }

                deleteBar

                findPricesButton

                Spacer(minLength: 0)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .background(Color.white)
        .alert("Rename list", isPresented: $showRename) {
            TextField("List name", text: $newName)
            Button("Save") {
                appState.renameList(listID, to: newName)
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this list?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete list", role: .destructive) {
                appState.deleteLists([listID])
                onBack()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This deletes the list and every item on it.")
        }
        .sheet(isPresented: $showPlan) {
            GroceryPlanSheet(listName: list?.name ?? "List",
                             items: items,
                             stores: Array(storeFinder.stores.prefix(5)),
                             origin: locationManager.location)
        }
    }

    /// Opens the price plan. Hidden in select mode and when the list is empty.
    @ViewBuilder
    private var findPricesButton: some View {
        if !isSelecting && !items.isEmpty {
            Button {
                showPlan = true
            } label: {
                Label("Find the best prices", systemImage: "sparkle.magnifyingglass")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Capsule().fill(Color.black))
            }
            .buttonStyle(.plain)
        }
    }

    /// Normal mode: tap toggles the item as checked off. Select mode: tap toggles the item's selection.
    private func itemRow(_ item: GroceryItem) -> some View {
        let selected = selectedIDs.contains(item.id)
        return Button {
            if isSelecting {
                toggleSelection(item.id)
            } else {
                appState.toggle(item, in: listID)
            }
        } label: {
            HStack(spacing: 12) {
                if !isSelecting {
                    Image(systemName: item.isChecked ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundColor(item.isChecked ? Theme.accent : .gray)
                }
                Text(item.name)
                    .font(.body.weight(.semibold))
                    .foregroundColor(item.isChecked && !isSelecting ? .gray : .black)
                    .strikethrough(item.isChecked && !isSelecting)
                Spacer(minLength: 0)
                if isSelecting {
                    Image(systemName: selected ? "checkmark.square.fill" : "square")
                        .font(.title3)
                        .foregroundColor(selected ? Theme.accent : .gray)
                }
            }
            .padding(16)
            .contentShape(Rectangle())
            .lootCard()
        }
        .buttonStyle(.plain)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
        .listRowBackground(Color.clear)
    }

    /// New row sits below the latest item and stays open for the next one.
    private var addRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "circle")
                .font(.title3)
                .foregroundColor(.gray)
            TextField("Item name", text: $newItemName)
                .font(.body.weight(.semibold))
                .focused($nameFieldFocused)
                .submitLabel(.done)
                .onSubmit(commitNewItem)
        }
        .padding(16)
        .lootCard()
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
        .listRowBackground(Color.clear)
    }

    /// Appears only in select mode, once at least one item is selected.
    @ViewBuilder
    private var deleteBar: some View {
        if isSelecting && !selectedIDs.isEmpty {
            let count = selectedIDs.count
            Button(action: deleteSelected) {
                Text("Delete \(count) \(count == 1 ? "item" : "items")")
                    .font(.headline)
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
                    .background(Capsule().fill(Theme.delete))
            }
            .buttonStyle(.plain)
        }
    }

    private func toggleSelecting() {
        isSelecting.toggle()
        if !isSelecting {
            selectedIDs.removeAll()
        }
        isAdding = false
        nameFieldFocused = false
    }

    private func toggleSelection(_ id: UUID) {
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
        } else {
            selectedIDs.insert(id)
        }
    }

    private func deleteSelected() {
        appState.removeItems(selectedIDs, from: listID)
        selectedIDs.removeAll()
        isSelecting = false
    }

    private func startAdding() {
        isAdding = true
        focusNameField()
    }

    /// Saves the typed item and opens another row. An empty row closes the adding state.
    private func commitNewItem() {
        let trimmed = newItemName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            isAdding = false
            nameFieldFocused = false
            return
        }
        appState.addItem(named: trimmed, to: listID)
        newItemName = ""
        focusNameField()
    }

    private func focusNameField() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
            nameFieldFocused = true
        }
    }
}
