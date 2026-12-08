import Foundation
import SwiftData
import SwiftUI
import PorcieCore

/// All writes to the store. Views call these; the rules themselves live in `DishState` (PorcieCore).
@MainActor
enum DishActions {

    private static func log(_ kind: DishEventKind, on dish: Dish, at date: Date, grams: Int? = nil,
                            oldGrams: Int? = nil, context: ModelContext) -> DishEvent {
        // Insert first, then link (safe pattern for SwiftData on iOS 17).
        let event = DishEvent(kind: kind, date: date, grams: grams, oldGrams: oldGrams)
        context.insert(event)
        event.dish = dish
        return event
    }

    private static func save(_ context: ModelContext) {
        do { try context.save() } catch { print("Porcie: save failed: \(error)") }
    }

    // MARK: Create / edit

    @discardableResult
    static func create(_ input: DishInput, container: FoodContainer, context: ModelContext, now: Date = .now) -> Dish {
        let state = DishState(input: input)
        let dish = Dish(createdAt: now)
        context.insert(dish)
        dish.apply(state)
        dish.container = container
        _ = log(.cooked, on: dish, at: now, grams: state.gramsPerPortion, context: context)
        save(context)
        return dish
    }

    @discardableResult
    static func edit(_ dish: Dish, input: DishInput, container: FoodContainer, context: ModelContext,
                     now: Date = .now) -> EditOutcome? {
        var state = dish.state
        let old = state.gramsPerPortion
        guard let outcome = try? state.applyEdit(input, at: now) else { return nil }
        dish.apply(state)
        dish.container = container
        _ = log(.edited, on: dish, at: now, grams: state.gramsPerPortion, oldGrams: old, context: context)
        if outcome.archived { _ = log(.archived, on: dish, at: now, context: context) }
        save(context)
        return outcome
    }

    // MARK: Eat / undo

    /// "Zjedol som porciu": commits immediately and shows the undo banner.
    static func eat(_ dish: Dish, context: ModelContext, router: AppRouter, now: Date = .now) {
        var state = dish.state
        guard let outcome = try? state.eat(at: now) else { return }
        dish.apply(state)
        let event = log(.ate, on: dish, at: now, grams: outcome.grams, context: context)
        if outcome.archived { _ = log(.archived, on: dish, at: now, context: context) }
        save(context)
        router.didEat(dish: dish, eventUID: event.uid, portionsLeft: outcome.portionsLeft)
    }

    /// Undo banner "Späť".
    static func undo(_ banner: UndoBanner, context: ModelContext) {
        let dish = banner.dish
        guard dish.modelContext != nil,
              let event = dish.events.first(where: { $0.uid == banner.eventUID }) else { return }
        undoEat(event, of: dish, context: context)
    }

    /// Removes one `.ate` event and gives the portion back (rules in `DishState.undoEat`).
    static func undoEat(_ event: DishEvent, of dish: Dish, context: ModelContext) {
        guard event.kind == .ate else { return }
        var state = dish.state
        let unarchived = state.undoEat(ateAt: event.date)
        dish.apply(state)
        dish.events.removeAll { $0.uid == event.uid }
        context.delete(event)
        if unarchived {
            let markers = dish.events.filter { $0.kind == .archived }
            dish.events.removeAll { $0.kind == .archived }
            markers.forEach { context.delete($0) }
        }
        save(context)
    }

    // MARK: Recalc / archive / delete

    static func recalculate(_ dish: Dish, grossGrams: Int, portionsLeft: Int, context: ModelContext, now: Date = .now) -> Bool {
        var state = dish.state
        guard let outcome = try? state.recalculate(grossGrams: grossGrams, portionsLeft: portionsLeft, at: now) else {
            return false
        }
        dish.apply(state)
        _ = log(.recalculated, on: dish, at: now, grams: outcome.newGrams, oldGrams: outcome.oldGrams, context: context)
        save(context)
        return true
    }

    /// "Hotovo, zjedené".
    static func archive(_ dish: Dish, context: ModelContext, now: Date = .now) {
        var state = dish.state
        state.archive(at: now)
        dish.apply(state)
        _ = log(.archived, on: dish, at: now, context: context)
        save(context)
    }

    static func delete(_ dish: Dish, context: ModelContext) {
        context.delete(dish)
        save(context)
    }

    // MARK: Containers

    @discardableResult
    static func createContainer(name: String, tareGrams: Int, photo: Data?, context: ModelContext) -> FoodContainer {
        let c = FoodContainer(name: name, tareGrams: tareGrams, photo: photo)
        context.insert(c)
        save(context)
        return c
    }

    static func updateContainer(_ c: FoodContainer, name: String, tareGrams: Int, photo: Data?, context: ModelContext) {
        c.name = name
        c.tareGrams = tareGrams
        c.photo = photo
        save(context)
    }

    static func deleteContainer(_ c: FoodContainer, context: ModelContext) {
        guard !c.isInUse else { return }
        context.delete(c)
        save(context)
    }
}

/// Last shelf life per dish name, kept in UserDefaults (on device only).
enum ShelfLifeStore {
    private static let key = "shelfLifeByName"

    static func load() -> ShelfLifeMemory {
        ShelfLifeMemory(storage: UserDefaults.standard.dictionary(forKey: key) as? [String: Int] ?? [:])
    }

    static func remember(_ days: Int, for name: String) {
        var m = load()
        m.remember(days, for: name)
        UserDefaults.standard.set(m.storage, forKey: key)
    }
}
