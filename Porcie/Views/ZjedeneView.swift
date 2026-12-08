import SwiftUI
import SwiftData
import PorcieCore

/// Finished dishes ("Zjedené"): open one to fix its history, or delete it.
struct ZjedeneView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Query private var dishes: [Dish]
    @State private var deletingUID: UUID?
    @State private var saveFailed = false

    private var finished: [Dish] {
        dishes
            .filter { $0.modelContext != nil && $0.archivedAt != nil }
            .sorted { ($0.archivedAt ?? .distantPast) > ($1.archivedAt ?? .distantPast) }
    }

    var body: some View {
        let list = finished
        let deletingName = list.first { $0.uid == deletingUID }?.name
        List {
            ForEach(list) { dish in
                let uid = dish.uid
                NavigationLink(value: Route.dish(uid)) {
                    FinishedRow(dish: dish, now: router.now)
                }
                .swipeActions(edge: .trailing) {
                    Button("Vymazať", systemImage: "trash") { deletingUID = uid }
                        .tint(.red)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Zjedené")
        .overlay {
            if list.isEmpty {
                ContentUnavailableView("Nič zjedené", systemImage: "checkmark.circle",
                                       description: Text("Keď zješ poslednú porciu alebo ťukneš Hotovo, jedlo sa presunie sem."))
            }
        }
        .confirmationDialog(deletingName.map { SlovakText.deleteDishMessage(name: $0) } ?? "",
                            isPresented: Binding(get: { deletingUID != nil && deletingName != nil },
                                                 set: { if !$0 { deletingUID = nil } }),
                            titleVisibility: .visible,
                            presenting: deletingUID) { uid in
            Button("Vymazať", role: .destructive) { delete(uid) }
        }
        .onChange(of: router.resetTick) { _, _ in deletingUID = nil }
        .saveErrorAlert(isPresented: $saveFailed)
    }

    private func delete(_ uid: UUID) {
        do {
            try DishActions.delete(uid, context: context)
            router.didDeleteDish(uid)
        } catch {
            saveFailed = true
        }
    }
}

struct FinishedRow: View {
    let dish: Dish
    let now: Date

    var body: some View {
        HStack(spacing: 12) {
            ContainerThumb(data: dish.container?.photo, size: 44, cornerRadius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(dish.name)
                    .font(.headline)
                    .lineLimit(2)
                if let archivedAt = dish.archivedAt {
                    Text(SlovakText.finishedSubtitle(archivedAt: archivedAt, eaten: dish.portionsEaten, now: now,
                                                     calendar: .current))
                        .font(.subheadline)
                        .foregroundStyle(Color.porcieSecondaryText)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
