import SwiftUI
import SwiftData
import PorcieCore

/// Screens 1–3: the root list the NFC tag opens.
struct PrehladView: View {
    @Environment(\.modelContext) private var context
    @Environment(AppRouter.self) private var router
    @Query private var dishes: [Dish]
    @State private var recalcDish: Dish?
    @State private var archiveCandidate: Dish?
    @State private var saveFailed = false

    private var activeDishes: [Dish] {
        dishes
            .filter { $0.modelContext != nil && $0.archivedAt == nil }
            .sorted { a, b in
                let ea = a.eatBy, eb = b.eatBy
                if ea != eb { return ea < eb }
                if a.cookedDate != b.cookedDate { return a.cookedDate < b.cookedDate }
                return a.createdAt < b.createdAt
            }
    }

    var body: some View {
        @Bindable var router = router
        let active = activeDishes
        let finishedCount = dishes.filter { $0.modelContext != nil && $0.archivedAt != nil }.count
        List {
            ForEach(active) { dish in
                Section {
                    NavigationLink(value: Route.dish(dish.uid)) {
                        DishRow(dish: dish, now: router.now) { eat(dish) }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button { eat(dish) } label: {
                            Label("Zjedol som", systemImage: "fork.knife")
                        }
                        .tint(.accentColor)
                    }
                    .contextMenu {
                        Button("Zjedol som porciu", systemImage: "fork.knife") { eat(dish) }
                        Button("Prepočítať", systemImage: "scalemass") { recalcDish = dish }
                        Button("Hotovo, zjedené", systemImage: "checkmark.circle") { archiveCandidate = dish }
                    }

                    Button { eat(dish) } label: {
                        Label("Zjedol som porciu", systemImage: "fork.knife")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .foregroundStyle(Color.accentColor)
                }
            }
            if finishedCount > 0 {
                Section {
                    NavigationLink(value: Route.zjedene) {
                        Label("Zjedené", systemImage: "checkmark.circle")
                    }
                    .badge(finishedCount)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Porcie")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.dozy) {
                    Label("Dózy", systemImage: "takeoutbag.and.cup.and.straw")
                        .labelStyle(.titleAndIcon)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Pridať jedlo", systemImage: "plus") { router.showAddDish = true }
                    .porcieProminentToolbarButton()
            }
        }
        .overlay {
            if active.isEmpty {
                ContentUnavailableView {
                    Label("Nič uvarené", systemImage: "frying.pan")
                } description: {
                    Text("Keď navaríš, odváž jedlo aj s dózou a pridaj ho sem. Porcie ti spočítam.")
                } actions: {
                    Button("Pridať jedlo", systemImage: "plus") { router.showAddDish = true }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .foregroundStyle(Color.porcieOnAccent)
                    if finishedCount > 0 {
                        NavigationLink(value: Route.zjedene) {
                            Label("Zjedené", systemImage: "checkmark.circle")
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $router.showAddDish) {
            DishFormView(mode: .new)
        }
        .sheet(item: $recalcDish) { dish in
            PrepocitatView(dish: dish)
        }
        .confirmationDialog("Presunúť do hotových?",
                            isPresented: Binding(get: { archiveCandidate != nil },
                                                 set: { if !$0 { archiveCandidate = nil } }),
                            titleVisibility: .visible,
                            presenting: archiveCandidate) { dish in
            Button("Hotovo, zjedené") { attempt { try DishActions.archive(dish, context: context) } }
        } message: { dish in
            if dish.portionsLeft > 0 {
                Text(SlovakText.archiveConfirmMessage(portionsLeft: dish.portionsLeft))
            }
        }
        .onChange(of: router.resetTick) { _, _ in
            recalcDish = nil
            archiveCandidate = nil
        }
        .saveErrorAlert(isPresented: $saveFailed)
    }

    private func eat(_ dish: Dish) {
        attempt { try DishActions.eat(dish, context: context, router: router) }
    }

    private func attempt(_ action: () throws -> Void) {
        do { try action() } catch { saveFailed = true }
    }
}

/// Thumbnail + name + big grams + meta line (SPEC §4).
struct DishRow: View {
    let dish: Dish
    let now: Date
    let onEat: () -> Void

    var body: some View {
        let cal = Calendar.current
        let daysLeft = dish.daysLeft(now: now, calendar: cal)
        let urgency = Freshness.urgency(daysLeft: daysLeft)
        let eatText = SlovakText.homeEatBy(daysLeft: daysLeft, eatBy: dish.eatBy)
        let grams = dish.gramsPerPortion

        HStack(alignment: .top, spacing: 14) {
            ContainerThumb(data: dish.container?.photo)
            VStack(alignment: .leading, spacing: 2) {
                Text(dish.name)
                    .font(.headline)
                    .lineLimit(2)
                (Text(SKFormat.portionGrams(grams))
                    .font(.largeTitle.bold())
                    .monospacedDigit()
                 + Text(" / porcia")
                    .font(.body)
                    .foregroundStyle(Color.porcieSecondaryText))
                    .fixedSize(horizontal: false, vertical: true)
                metaText(urgency: urgency, eatText: eatText)
                    .font(.subheadline)
                    // Wrap instead of clipping (also while the row is swiped).
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(SlovakText.dishAccessibilityLabel(name: dish.name, grams: grams,
                                                              portionsLeft: dish.portionsLeft, eatByText: eatText))
        .accessibilityAction(named: "Zjedol som porciu", onEat)
    }

    private func metaText(urgency: Urgency, eatText: String) -> Text {
        let left = Text(SlovakText.portionsLeftPhrase(dish.portionsLeft) + " · ")
            .foregroundStyle(Color.porcieSecondaryText)
        switch urgency {
        case .ok:
            return left + Text(eatText).foregroundStyle(Color.primary)
        case .today, .expired:
            let color = Color.urgency(urgency)
            return left
                + Text(Image(systemName: urgency.symbol ?? "clock.fill")).foregroundStyle(color)
                + Text(" " + eatText).fontWeight(.semibold).foregroundStyle(color)
        }
    }
}
