import CoreData
import Foundation

struct PersistenceController {
    static let shared = PersistenceController()

    static var preview: PersistenceController = {
        let result = PersistenceController(inMemory: true)
        let viewContext = result.container.viewContext

        // Create sample data for previews
        let sampleUser = UserEntity(context: viewContext)
        sampleUser.id = UUID()
        sampleUser.username = "demo"
        sampleUser.password = "demo"

        let sampleBox = BoxEntity(context: viewContext)
        sampleBox.id = UUID()
        sampleBox.boxNumber = "1"
        sampleBox.location = "Kitchen"
        sampleBox.items = ["Plates", "Cups", "Utensils"]
        sampleBox.userId = sampleUser.id!
        sampleBox.user = sampleUser

        do {
            try viewContext.save()
        } catch {
            let nsError = error as NSError
            fatalError("Unresolved error \(nsError), \(nsError.userInfo)")
        }
        return result
    }()

    let container: NSPersistentContainer

    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "StorageTracker")

        if inMemory {
            container.persistentStoreDescriptions.first!.url = URL(fileURLWithPath: "/dev/null")
        }

        container.loadPersistentStores(completionHandler: { (storeDescription, error) in
            if let error = error as NSError? {
                fatalError("Unresolved error \(error), \(error.userInfo)")
            }
        })

        container.viewContext.automaticallyMergesChangesFromParent = true
    }
}

// MARK: - Core Data Operations
extension PersistenceController {

    func save() {
        let context = container.viewContext

        if context.hasChanges {
            do {
                try context.save()
            } catch {
                let nsError = error as NSError
                fatalError("Unresolved error \(nsError), \(nsError.userInfo)")
            }
        }
    }

    // MARK: - User Operations
    func createUser(username: String, password: String) -> UserEntity? {
        let context = container.viewContext

        // Check if user already exists
        let request: NSFetchRequest<UserEntity> = UserEntity.fetchRequest()
        request.predicate = NSPredicate(format: "username == %@", username)

        do {
            let existingUsers = try context.fetch(request)
            if !existingUsers.isEmpty {
                return nil // User already exists
            }
        } catch {
            print("Error checking for existing user: \(error)")
            return nil
        }

        let user = UserEntity(context: context)
        user.id = UUID()
        user.username = username
        user.password = password

        save()
        return user
    }

    func authenticateUser(username: String, password: String) -> UserEntity? {
        let context = container.viewContext
        let request: NSFetchRequest<UserEntity> = UserEntity.fetchRequest()
        request.predicate = NSPredicate(format: "username == %@ AND password == %@", username, password)

        do {
            let users = try context.fetch(request)
            return users.first
        } catch {
            print("Error authenticating user: \(error)")
            return nil
        }
    }

    func fetchUsers() -> [UserEntity] {
        let context = container.viewContext
        let request: NSFetchRequest<UserEntity> = UserEntity.fetchRequest()

        do {
            return try context.fetch(request)
        } catch {
            print("Error fetching users: \(error)")
            return []
        }
    }

    // MARK: - Box Operations
    func createBox(boxNumber: String, location: String, items: [String], userId: UUID) -> BoxEntity {
        let context = container.viewContext

        let box = BoxEntity(context: context)
        box.id = UUID()
        box.boxNumber = boxNumber
        box.location = location
        box.items = items
        box.userId = userId

        // Find and set the user relationship
        let userRequest: NSFetchRequest<UserEntity> = UserEntity.fetchRequest()
        userRequest.predicate = NSPredicate(format: "id == %@", userId as CVarArg)

        do {
            let users = try context.fetch(userRequest)
            if let user = users.first {
                box.user = user
            }
        } catch {
            print("Error finding user for box: \(error)")
        }

        save()
        return box
    }

    func fetchBoxes(for userId: UUID) -> [BoxEntity] {
        let context = container.viewContext
        let request: NSFetchRequest<BoxEntity> = BoxEntity.fetchRequest()
        request.predicate = NSPredicate(format: "userId == %@", userId as CVarArg)
        request.sortDescriptors = [NSSortDescriptor(keyPath: \BoxEntity.boxNumber, ascending: true)]

        do {
            return try context.fetch(request)
        } catch {
            print("Error fetching boxes: \(error)")
            return []
        }
    }

    func updateBox(_ box: BoxEntity, boxNumber: String, location: String, items: [String]) {
        box.boxNumber = boxNumber
        box.location = location
        box.items = items
        save()
    }

    func deleteBox(_ box: BoxEntity) {
        let context = container.viewContext
        context.delete(box)
        save()
    }

    // MARK: - Demo Data
    func createDemoUsers() {
        let context = container.viewContext

        // Check if demo users already exist
        let request: NSFetchRequest<UserEntity> = UserEntity.fetchRequest()
        request.predicate = NSPredicate(format: "username IN %@", ["demo", "admin"])

        do {
            let existingUsers = try context.fetch(request)
            if !existingUsers.isEmpty {
                return // Demo users already exist
            }
        } catch {
            print("Error checking for demo users: \(error)")
        }

        // Create demo users
        let demoUser = UserEntity(context: context)
        demoUser.id = UUID()
        demoUser.username = "demo"
        demoUser.password = "demo"

        let adminUser = UserEntity(context: context)
        adminUser.id = UUID()
        adminUser.username = "admin"
        adminUser.password = "admin"

        save()
    }
}