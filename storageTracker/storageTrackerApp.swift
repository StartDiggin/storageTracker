//
//  storageTrackerApp.swift
//  storageTracker
//
//  Created by Johnny Gonzales on 9/18/25.
//

import SwiftUI

@main
struct storageTrackerApp: App {
    let persistenceController = PersistenceController.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}
