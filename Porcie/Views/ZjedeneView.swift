import SwiftUI
import SwiftData
import PorcieCore

/// Finished dishes ("Zjedené"): open one to fix its history, or delete it.
struct ZjedeneView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Query private var dishes: [Dish]
    @State private var deleting: Dish?
    @State private var saveFailed = false

    private var finished: [Dish] {
        dishes
            .filter { $0.archivedAt != nil }
            .sorted { ($0.archivedAt ?? .distantPast) > ($1.archivedAt ?? .distantPast) }
    }

    var body: some View {
        let list = finished
        List {
            ForEach(list) { dish in
                NavigationLink(value: dish) {
                    FinishedRow(dish: dish, now: router.now)
                }
                .swipeActions(edge: .trailing) {
                    Button("Vymazať", systemImage: "trash") { deleting = dish }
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
        .confirmationDialog(deleting.map { SlovakText.deleteDishMessage(name: $0.name) } ?? "",
                            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible,
                            presenting: deleting) { dish in
            Button("Vymazať", role: .destructive) { delete(dish) }
        }
        .onChange(of: router.resetTick) { _, _ in deleting = nil }
        .saveErrorAlert(isPresented: $saveFailed)
    }

    private func delete(_ dish: Dish) {
        if router.banner?.dish.uid == dish.uid { router.hideBanner() }
        do { try DishActions.delete(dish, context: context) } catch { saveFailed = true }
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
