//
//  ContentView.swift
//  storageTracker
//
//  Created by Johnny Gonzales on 9/18/25.
//

import SwiftUI
import CoreData

struct User: Identifiable, Codable {
    let id = UUID()
    var username: String
    var password: String
}

class UserManager: ObservableObject {
    @Published var currentUser: UserEntity? = nil
    @Published var isLoggedIn = false

    private let persistenceController = PersistenceController.shared

    init() {
        // Create demo users on first launch
        persistenceController.createDemoUsers()
    }

    func login(username: String, password: String) -> Bool {
        if let user = persistenceController.authenticateUser(username: username, password: password) {
            currentUser = user
            isLoggedIn = true
            return true
        }
        return false
    }

    func logout() {
        currentUser = nil
        isLoggedIn = false
    }

    func register(username: String, password: String) -> Bool {
        guard !username.isEmpty && !password.isEmpty else { return false }

        if let user = persistenceController.createUser(username: username, password: password) {
            return true
        }
        return false
    }
}

struct Box: Identifiable, Codable {
    let id: UUID
    var boxNumber: String
    var location: String
    var items: [String]
    var userId: UUID

    init(id: UUID = UUID(), boxNumber: String, location: String, items: [String], userId: UUID) {
        self.id = id
        self.boxNumber = boxNumber
        self.location = location
        self.items = items
        self.userId = userId
    }
}

class BoxStore: ObservableObject {
    @Published var boxes: [BoxEntity] = []

    private let persistenceController = PersistenceController.shared

    func loadUserBoxes(userId: UUID) {
        boxes = persistenceController.fetchBoxes(for: userId)
    }

    func addBox(boxNumber: String, location: String, items: [String], userId: UUID) {
        let newBox = persistenceController.createBox(boxNumber: boxNumber, location: location, items: items, userId: userId)
        loadUserBoxes(userId: userId)
    }

    func updateBox(_ box: BoxEntity, boxNumber: String, location: String, items: [String]) {
        persistenceController.updateBox(box, boxNumber: boxNumber, location: location, items: items)
        if let userId = box.userId {
            loadUserBoxes(userId: userId)
        }
    }

    func deleteBox(_ box: BoxEntity) {
        let userId = box.userId
        persistenceController.deleteBox(box)
        if let userId = userId {
            loadUserBoxes(userId: userId)
        }
    }

    func getUserBoxes(userId: UUID) -> [BoxEntity] {
        return boxes.filter { $0.userId == userId }
    }

    func getBoxesByLocation(userId: UUID) -> [String: [BoxEntity]] {
        let userBoxes = getUserBoxes(userId: userId)
        return Dictionary(grouping: userBoxes) { $0.location ?? "" }
    }

    func searchItems(query: String, userId: UUID) -> [(box: BoxEntity, matchingItems: [String])] {
        guard !query.isEmpty else { return [] }

        let userBoxes = getUserBoxes(userId: userId)
        return userBoxes.compactMap { box in
            let items = box.items ?? []
            let matchingItems = items.filter { item in
                item.localizedCaseInsensitiveContains(query)
            }
            return matchingItems.isEmpty ? nil : (box, matchingItems)
        }
    }
}

struct ContentView: View {
    @StateObject private var boxStore = BoxStore()
    @StateObject private var userManager = UserManager()

    var body: some View {
        Group {
            if userManager.isLoggedIn {
                TabView {
                    HomeView()
                        .tabItem {
                            Image(systemName: "house")
                            Text("Home")
                        }

                    BoxesView()
                        .tabItem {
                            Image(systemName: "shippingbox")
                            Text("Boxes")
                        }

                    LocationView()
                        .tabItem {
                            Image(systemName: "location")
                            Text("Location")
                        }

                    SearchView()
                        .tabItem {
                            Image(systemName: "magnifyingglass")
                            Text("Search")
                        }
                }
                .environmentObject(boxStore)
                .environmentObject(userManager)
                .accentColor(.blue)
            } else {
                LoginView()
                    .environmentObject(userManager)
                    .environmentObject(boxStore)
            }
        }
    }
}

struct LoginView: View {
    @EnvironmentObject var userManager: UserManager
    @EnvironmentObject var boxStore: BoxStore
    @State private var username = ""
    @State private var password = ""
    @State private var isRegistering = false
    @State private var showingAlert = false
    @State private var alertMessage = ""

    var body: some View {
        VStack(spacing: 30) {
            VStack(spacing: 10) {
                Image(systemName: "shippingbox.fill")
                    .font(.system(size: 60))
                    .foregroundColor(.blue)

                Text("Storage Tracker")
                    .font(.largeTitle)
                    .fontWeight(.bold)
            }
            .padding(.top, 50)

            VStack(spacing: 20) {
                TextField("Username", text: $username)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                    .autocorrectionDisabled()

                SecureField("Password", text: $password)
                    .textFieldStyle(RoundedBorderTextFieldStyle())

                Button(action: {
                    if isRegistering {
                        if userManager.register(username: username, password: password) {
                            alertMessage = "Account created successfully! Please log in."
                            isRegistering = false
                            username = ""
                            password = ""
                        } else {
                            alertMessage = "Username already exists or invalid input."
                        }
                        showingAlert = true
                    } else {
                        if userManager.login(username: username, password: password) {
                            // Load user data after successful login
                            if let userId = userManager.currentUser?.id {
                                boxStore.loadUserBoxes(userId: userId)
                            }
                        } else {
                            alertMessage = "Invalid username or password."
                            showingAlert = true
                        }
                    }
                }) {
                    Text(isRegistering ? "Create Account" : "Log In")
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(8)
                }
                .disabled(username.isEmpty || password.isEmpty)

                Button(action: {
                    isRegistering.toggle()
                    username = ""
                    password = ""
                }) {
                    Text(isRegistering ? "Already have an account? Log In" : "Don't have an account? Sign Up")
                        .foregroundColor(.blue)
                }
            }
            .padding(.horizontal, 40)

            Spacer()
        }
        .alert("Notice", isPresented: $showingAlert) {
            Button("OK") { }
        } message: {
            Text(alertMessage)
        }
    }
}

struct BoxRowView: View {
    let box: BoxEntity
    @Binding var expandedBoxes: Set<UUID>
    @Binding var editingBox: BoxEntity?
    @Binding var boxToDelete: BoxEntity?
    @Binding var showingDeleteAlert: Bool
    let editItem: (BoxEntity, Int) -> Void
    let deleteItem: (BoxEntity, Int) -> Void
    let toggleExpansion: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Box #\(box.boxNumber ?? "")")
                    .font(.headline)
                Spacer()
                Text(box.location ?? "")
                    .font(.subheadline)
                    .foregroundColor(.secondary)

                Button(action: {
                    editingBox = box
                }) {
                    Image(systemName: "pencil")
                        .foregroundColor(.blue)
                }
                .padding(.trailing, 8)

                Button(action: {
                    boxToDelete = box
                    showingDeleteAlert = true
                }) {
                    Image(systemName: "trash")
                        .foregroundColor(.red)
                }
                .padding(.trailing, 8)

                if !(box.items?.isEmpty ?? true) {
                    Button(action: {
                        toggleExpansion(box.id!)
                    }) {
                        Image(systemName: expandedBoxes.contains(box.id!) ? "chevron.up" : "chevron.down")
                            .foregroundColor(.blue)
                    }
                }
            }

            if !(box.items?.isEmpty ?? true) {
                if expandedBoxes.contains(box.id!) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Items:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .fontWeight(.semibold)

                        ForEach((box.items ?? []).indices, id: \.self) { index in
                            HStack {
                                Text("• \((box.items ?? [])[index])")
                                    .font(.body)
                                    .padding(.leading, 8)
                                Spacer()

                                Button(action: {
                                    editItem(box, index)
                                }) {
                                    Image(systemName: "pencil")
                                        .foregroundColor(.blue)
                                        .font(.caption)
                                }
                                .padding(.trailing, 8)

                                Button(action: {
                                    deleteItem(box, index)
                                }) {
                                    Image(systemName: "trash")
                                        .foregroundColor(.red)
                                        .font(.caption)
                                }
                            }
                        }
                    }
                    .padding(.top, 4)
                } else {
                    Text("Items: \((box.items ?? []).joined(separator: ", "))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.1))
        .cornerRadius(8)
    }
}

struct HomeView: View {
    @EnvironmentObject var boxStore: BoxStore
    @EnvironmentObject var userManager: UserManager
    @State private var expandedBoxes: Set<UUID> = []
    @State private var editingBox: BoxEntity? = nil
    @State private var showingDeleteAlert = false
    @State private var boxToDelete: BoxEntity? = nil
    @State private var editingItem: EditingItem? = nil
    @State private var showingItemDeleteAlert = false
    @State private var itemToDelete: ItemToDelete? = nil

    struct EditingItem: Identifiable {
        let id = UUID()
        let boxId: UUID
        let itemIndex: Int
        var itemText: String
    }

    struct ItemToDelete: Identifiable {
        let id = UUID()
        let boxId: UUID
        let itemIndex: Int
        let itemText: String
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("All Boxes")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                Spacer()
                Button(action: {
                    userManager.logout()
                }) {
                    HStack {
                        Image(systemName: "person.circle")
                        Text(userManager.currentUser?.username ?? "")
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                    }
                    .foregroundColor(.blue)
                    .font(.caption)
                }
            }
            .padding(.horizontal)
            .padding(.top)

            if boxStore.getUserBoxes(userId: userManager.currentUser?.id ?? UUID()).isEmpty {
                VStack {
                    Image(systemName: "shippingbox")
                        .imageScale(.large)
                        .foregroundStyle(.tint)
                    Text("No boxes yet")
                        .font(.title2)
                    Text("Add boxes using the Boxes tab")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(boxStore.getUserBoxes(userId: userManager.currentUser?.id ?? UUID())) { box in
                            BoxRowView(
                                box: box,
                                expandedBoxes: $expandedBoxes,
                                editingBox: $editingBox,
                                boxToDelete: $boxToDelete,
                                showingDeleteAlert: $showingDeleteAlert,
                                editItem: editItem,
                                deleteItem: deleteItem,
                                toggleExpansion: toggleExpansion
                            )
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
        .onAppear {
            if let userId = userManager.currentUser?.id {
                boxStore.loadUserBoxes(userId: userId)
            }
        }
        .sheet(item: $editingBox) { box in
            EditBoxView(box: box) { box, boxNumber, location, items in
                boxStore.updateBox(box, boxNumber: boxNumber, location: location, items: items)
            }
        }
        .alert("Delete Box", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) { }
            Button("Delete", role: .destructive) {
                if let box = boxToDelete {
                    boxStore.deleteBox(box)
                    boxToDelete = nil
                }
            }
        } message: {
            if let box = boxToDelete {
                Text("Are you sure you want to delete Box #\(box.boxNumber)? This action cannot be undone.")
            }
        }
        .alert("Edit Item", isPresented: Binding<Bool>(
            get: { editingItem != nil },
            set: { if !$0 { editingItem = nil } }
        )) {
            TextField("Item", text: Binding<String>(
                get: { editingItem?.itemText ?? "" },
                set: { editingItem?.itemText = $0 }
            ))
            Button("Cancel", role: .cancel) {
                editingItem = nil
            }
            Button("Save") {
                saveEditedItem()
            }
        } message: {
            Text("Edit the item name")
        }
        .alert("Delete Item", isPresented: $showingItemDeleteAlert) {
            Button("Cancel", role: .cancel) {
                itemToDelete = nil
            }
            Button("Delete", role: .destructive) {
                deleteConfirmedItem()
            }
        } message: {
            if let item = itemToDelete {
                Text("Are you sure you want to delete '\(item.itemText)'?")
            }
        }
    }

    func toggleExpansion(for boxId: UUID) {
        if expandedBoxes.contains(boxId) {
            expandedBoxes.remove(boxId)
        } else {
            expandedBoxes.insert(boxId)
        }
    }

    func editItem(in box: BoxEntity, at index: Int) {
        editingItem = EditingItem(
            boxId: box.id!,
            itemIndex: index,
            itemText: (box.items ?? [])[index]
        )
    }

    func deleteItem(from box: BoxEntity, at index: Int) {
        itemToDelete = ItemToDelete(
            boxId: box.id!,
            itemIndex: index,
            itemText: (box.items ?? [])[index]
        )
        showingItemDeleteAlert = true
    }

    func saveEditedItem() {
        guard let editing = editingItem,
              let box = boxStore.boxes.first(where: { $0.id == editing.boxId }),
              !editing.itemText.isEmpty else {
            editingItem = nil
            return
        }

        var items = box.items ?? []
        items[editing.itemIndex] = editing.itemText
        boxStore.updateBox(box, boxNumber: box.boxNumber ?? "", location: box.location ?? "", items: items)
        editingItem = nil
    }

    func deleteConfirmedItem() {
        guard let item = itemToDelete,
              let box = boxStore.boxes.first(where: { $0.id == item.boxId }) else {
            itemToDelete = nil
            return
        }

        var items = box.items ?? []
        items.remove(at: item.itemIndex)
        boxStore.updateBox(box, boxNumber: box.boxNumber ?? "", location: box.location ?? "", items: items)
        itemToDelete = nil
        showingItemDeleteAlert = false
    }

}

struct EditBoxView: View {
    let originalBox: BoxEntity
    let onSave: (BoxEntity, String, String, [String]) -> Void

    @State private var boxNumber: String
    @State private var location: String
    @State private var items: [String]
    @State private var newItem = ""
    @Environment(\.dismiss) private var dismiss

    init(box: BoxEntity, onSave: @escaping (BoxEntity, String, String, [String]) -> Void) {
        self.originalBox = box
        self.onSave = onSave
        self._boxNumber = State(initialValue: box.boxNumber ?? "")
        self._location = State(initialValue: box.location ?? "")
        self._items = State(initialValue: box.items ?? [])
    }

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Edit Box")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .padding(.horizontal)
                    .padding(.top)

                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Box Information")
                            .font(.headline)

                        TextField("Box Number", text: $boxNumber)
                            .textFieldStyle(RoundedBorderTextFieldStyle())

                        TextField("Location", text: $location)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Items")
                            .font(.headline)

                        ForEach(items, id: \.self) { item in
                            HStack {
                                Text(item)
                                Spacer()
                                Button("Delete") {
                                    if let index = items.firstIndex(of: item) {
                                        items.remove(at: index)
                                    }
                                }
                                .foregroundColor(.red)
                            }
                            .padding(.vertical, 4)
                        }

                        HStack {
                            TextField("Add Item", text: $newItem)
                                .textFieldStyle(RoundedBorderTextFieldStyle())
                                .onSubmit {
                                    addItem()
                                }
                            Button("Add") {
                                addItem()
                            }
                            .disabled(newItem.isEmpty)
                            .foregroundColor(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(newItem.isEmpty ? Color.gray : Color.blue)
                            .cornerRadius(6)
                        }
                    }

                    HStack(spacing: 12) {
                        Button("Cancel") {
                            dismiss()
                        }
                        .frame(maxWidth: .infinity)
                        .padding()
                        .foregroundColor(.gray)

                        Button("Save Changes") {
                            onSave(originalBox, boxNumber, location, items)
                            dismiss()
                        }
                        .disabled(boxNumber.isEmpty || location.isEmpty)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .foregroundColor(boxNumber.isEmpty || location.isEmpty ? .gray : .blue)
                    }
                    }
                    .padding(.horizontal)
                }

                Spacer()
            }
        }
        .frame(minWidth: 400, minHeight: 600)
    }

    func addItem() {
        if !newItem.isEmpty {
            let cleanedItem = newItem.components(separatedBy: CharacterSet.punctuationCharacters).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanedItem.isEmpty {
                // Split by "and" and add each item separately
                let individualItems = cleanedItem.components(separatedBy: " and ")
                for item in individualItems {
                    let trimmedItem = item.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmedItem.isEmpty {
                        items.append(trimmedItem)
                    }
                }
            }
            newItem = ""
        }
    }
}

struct BoxesView: View {
    @EnvironmentObject var boxStore: BoxStore
    @EnvironmentObject var userManager: UserManager
    @State private var boxNumber = ""
    @State private var location = ""
    @State private var newItem = ""
    @State private var items: [String] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("Boxes")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                Spacer()
                Button(action: {
                    userManager.logout()
                }) {
                    HStack {
                        Image(systemName: "person.circle")
                        Text(userManager.currentUser?.username ?? "")
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                    }
                    .foregroundColor(.blue)
                    .font(.caption)
                }
            }
            .padding(.horizontal)
            .padding(.top)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Box Information")
                        .font(.headline)

                    TextField("Box Number", text: $boxNumber)
                        .textFieldStyle(RoundedBorderTextFieldStyle())

                    TextField("Location", text: $location)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                }

                VStack(alignment: .leading, spacing: 8) {
                    Text("Items")
                        .font(.headline)

                    ForEach(items, id: \.self) { item in
                        HStack {
                            Text(item)
                            Spacer()
                            Button("Delete") {
                                if let index = items.firstIndex(of: item) {
                                    items.remove(at: index)
                                }
                            }
                            .foregroundColor(.red)
                        }
                        .padding(.vertical, 4)
                    }

                    HStack {
                        TextField("Add Item", text: $newItem)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .onSubmit {
                                addItem()
                            }
                        Button("Add") {
                            addItem()
                        }
                        .disabled(newItem.isEmpty)
                        .foregroundColor(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(newItem.isEmpty ? Color.gray : Color.blue)
                        .cornerRadius(6)
                    }
                }

                HStack(spacing: 12) {
                    Button("Clear Form") {
                        clearForm()
                    }
                    .frame(maxWidth: .infinity)
                    .padding()
                    .foregroundColor(.gray)

                    Button("Submit") {
                        submitToDatabase()
                    }
                    .disabled(boxNumber.isEmpty || location.isEmpty)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .foregroundColor(.gray)
                }
            }
            .padding(.horizontal)

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
    }

    func deleteItem(at offsets: IndexSet) {
        items.remove(atOffsets: offsets)
    }

    func addItem() {
        if !newItem.isEmpty {
            let cleanedItem = newItem.components(separatedBy: CharacterSet.punctuationCharacters).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if !cleanedItem.isEmpty {
                // Split by "and" and add each item separately
                let individualItems = cleanedItem.components(separatedBy: " and ")
                for item in individualItems {
                    let trimmedItem = item.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmedItem.isEmpty {
                        items.append(trimmedItem)
                    }
                }
            }
            newItem = ""
        }
    }

    func submitToDatabase() {
        guard let userId = userManager.currentUser?.id else { return }
        boxStore.addBox(boxNumber: boxNumber, location: location, items: items, userId: userId)

        // Clear form after submission
        clearForm()
    }

    func clearForm() {
        boxNumber = ""
        location = ""
        items = []
        newItem = ""
    }
}

struct LocationGridItemView: View {
    let location: String
    let boxCount: Int
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack {
                Image(systemName: getLocationIcon(for: location))
                    .font(.system(size: 40))
                    .foregroundColor(.blue)
                    .padding()
                    .background(Color.blue.opacity(0.1))
                    .clipShape(Circle())

                Text(location)
                    .font(.headline)
                    .multilineTextAlignment(.center)
                    .foregroundColor(.primary)

                Text("\(boxCount) boxes")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding()
            .frame(maxWidth: .infinity)
            .background(Color.gray.opacity(0.1))
            .cornerRadius(12)
        }
        .buttonStyle(PlainButtonStyle())
    }

    private func getLocationIcon(for location: String) -> String {
        let lowercased = location.lowercased()

        if lowercased.contains("kitchen") {
            return "fork.knife"
        } else if lowercased.contains("bedroom") {
            return "bed.double"
        } else if lowercased.contains("living") || lowercased.contains("room") {
            return "sofa"
        } else if lowercased.contains("garage") {
            return "car.garage"
        } else if lowercased.contains("basement") {
            return "stairs"
        } else if lowercased.contains("attic") {
            return "house.lodge"
        } else if lowercased.contains("bathroom") {
            return "bathtub"
        } else if lowercased.contains("office") {
            return "desk"
        } else if lowercased.contains("closet") {
            return "cabinet"
        } else {
            return "shippingbox"
        }
    }
}

struct LocationView: View {
    @EnvironmentObject var boxStore: BoxStore
    @EnvironmentObject var userManager: UserManager
    @State private var selectedLocation: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                if selectedLocation != nil {
                    Button("← Back") {
                        selectedLocation = nil
                    }
                    .foregroundColor(.blue)
                }

                Text(selectedLocation ?? "Locations")
                    .font(.largeTitle)
                    .fontWeight(.bold)

                Spacer()

                Button(action: {
                    userManager.logout()
                }) {
                    HStack {
                        Image(systemName: "person.circle")
                        Text(userManager.currentUser?.username ?? "")
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                    }
                    .foregroundColor(.blue)
                    .font(.caption)
                }
            }
            .padding(.horizontal)
            .padding(.top)

            if let selectedLocation = selectedLocation {
                LocationDetailView(location: selectedLocation, boxes: boxStore.getBoxesByLocation(userId: userManager.currentUser?.id ?? UUID())[selectedLocation] ?? [])
            } else {
                if boxStore.getUserBoxes(userId: userManager.currentUser?.id ?? UUID()).isEmpty {
                    VStack {
                        Image(systemName: "location")
                            .imageScale(.large)
                            .foregroundStyle(.tint)
                        Text("No locations yet")
                            .font(.title2)
                        Text("Add boxes to see locations")
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    let locationGroups = boxStore.getBoxesByLocation(userId: userManager.currentUser?.id ?? UUID())

                    ScrollView {
                        LazyVGrid(columns: [
                            GridItem(.flexible()),
                            GridItem(.flexible())
                        ], spacing: 20) {
                            ForEach(Array(locationGroups.keys.sorted()), id: \.self) { location in
                                LocationGridItemView(
                                    location: location,
                                    boxCount: locationGroups[location]?.count ?? 0,
                                    onTap: { selectedLocation = location }
                                )
                            }
                        }
                        .padding(.horizontal)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
    }

}

struct LocationBoxItemView: View {
    let box: BoxEntity
    @Binding var expandedBoxes: Set<UUID>
    let toggleExpansion: (UUID) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Box #\(box.boxNumber ?? "")")
                    .font(.headline)
                Spacer()

                if !(box.items?.isEmpty ?? true) {
                    Button(action: {
                        toggleExpansion(box.id!)
                    }) {
                        Image(systemName: expandedBoxes.contains(box.id!) ? "chevron.up" : "chevron.down")
                            .foregroundColor(.blue)
                    }
                }
            }

            if !(box.items?.isEmpty ?? true) {
                if expandedBoxes.contains(box.id!) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Items:")
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .fontWeight(.semibold)

                        ForEach(box.items ?? [], id: \.self) { item in
                            Text("• \(item)")
                                .font(.body)
                                .padding(.leading, 8)
                        }
                    }
                    .padding(.top, 4)
                } else {
                    Text("Items: \((box.items ?? []).joined(separator: ", "))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.1))
        .cornerRadius(8)
    }
}

struct LocationDetailView: View {
    let location: String
    let boxes: [BoxEntity]
    @State private var expandedBoxes: Set<UUID> = []

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(boxes) { box in
                    LocationBoxItemView(
                        box: box,
                        expandedBoxes: $expandedBoxes,
                        toggleExpansion: toggleExpansion
                    )
                }
            }
            .padding(.horizontal)
        }
    }

    func toggleExpansion(for boxId: UUID) {
        if expandedBoxes.contains(boxId) {
            expandedBoxes.remove(boxId)
        } else {
            expandedBoxes.insert(boxId)
        }
    }
}

struct SearchView: View {
    @EnvironmentObject var boxStore: BoxStore
    @EnvironmentObject var userManager: UserManager
    @State private var searchQuery = ""

    var searchResults: [(box: BoxEntity, matchingItems: [String])] {
        boxStore.searchItems(query: searchQuery, userId: userManager.currentUser?.id ?? UUID())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack {
                Text("Search Items")
                    .font(.largeTitle)
                    .fontWeight(.bold)
                Spacer()
                Button(action: {
                    userManager.logout()
                }) {
                    HStack {
                        Image(systemName: "person.circle")
                        Text(userManager.currentUser?.username ?? "")
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                    }
                    .foregroundColor(.blue)
                    .font(.caption)
                }
            }
            .padding(.horizontal)
            .padding(.top)

            TextField("Search for items...", text: $searchQuery)
                .textFieldStyle(RoundedBorderTextFieldStyle())
                .padding(.horizontal)

            if searchQuery.isEmpty {
                VStack {
                    Image(systemName: "magnifyingglass")
                        .imageScale(.large)
                        .foregroundStyle(.tint)
                    Text("Search for Items")
                        .font(.title2)
                    Text("Type in the search box above to find items")
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if searchResults.isEmpty {
                VStack {
                    Image(systemName: "exclamationmark.magnifyingglass")
                        .imageScale(.large)
                        .foregroundStyle(.secondary)
                    Text("No items found")
                        .font(.title2)
                    Text("No items match '\(searchQuery)'")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(searchResults, id: \.box.id) { result in
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Box #\(result.box.boxNumber ?? "")")
                                        .font(.headline)
                                    Spacer()
                                    Text(result.box.location ?? "")
                                        .font(.subheadline)
                                        .foregroundColor(.secondary)
                                }

                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Matching items:")
                                        .font(.caption)
                                        .foregroundColor(.secondary)

                                    ForEach(result.matchingItems, id: \.self) { item in
                                        Text("• \(item)")
                                            .font(.body)
                                            .foregroundColor(.primary)
                                    }
                                }
                            }
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.gray.opacity(0.1))
                            .cornerRadius(8)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.clear)
    }
}

#Preview {
    ContentView()
}
