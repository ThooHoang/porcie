import SwiftUI
import SwiftData

@main
struct PorcieApp: App {
    let modelContainer: ModelContainer

    init() {
        do {
            // Local store only: no CloudKit, no App Group.
            let config = ModelConfiguration(isStoredInMemoryOnly: false, groupContainer: .none, cloudKitDatabase: .none)
            modelContainer = try ModelContainer(for: Dish.self, DishEvent.self, FoodContainer.self,
                                                configurations: config)
        } catch {
            fatalError("Porcie: cannot open the data store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.locale, Locale(identifier: "sk_SK"))
        }
        .modelContainer(modelContainer)
    }
}
