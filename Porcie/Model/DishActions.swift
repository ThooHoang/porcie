import Foundation
import SwiftData
import SwiftUI
import PorcieCore

/// All writes to the store. Views call these; the rules themselves live in `DishState` (PorcieCore).
///
/// Every mutation is saved right away. When `context.save()` fails, the context is rolled back
/// (nothing stays pending) and the error is thrown, so the view can keep its form open and show
/// the "Nepodarilo sa uložiť" alert. Rule violations (e.g. eating an archived dish) are silent no-ops.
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

    /// Saves, or rolls back every pending change and rethrows.
    private static func commit(_ context: ModelContext) throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            print("Porcie: save failed, rolled back: \(error)")
            throw error
        }
    }

    // MARK: Create / edit

    @discardableResult
    static func create(_ input: DishInput, container: FoodContainer, context: ModelContext,
                       now: Date = .now) throws -> Dish {
        let state = DishState(input: input)
        let dish = Dish(createdAt: now)
        context.insert(dish)
        dish.apply(state)
        dish.container = container
        _ = log(.cooked, on: dish, at: now, grams: state.gramsPerPortion, context: context)
        try commit(context)
        return dish
    }

    @discardableResult
    /// `container == nil` keeps the dish's container link (its name + tare snapshot come from `input`).
    static func edit(_ dish: Dish, input: DishInput, container: FoodContainer?, context: ModelContext,
                     now: Date = .now) throws -> EditOutcome? {
        var state = dish.state
        let old = state.gramsPerPortion
        guard let outcome = try? state.applyEdit(input, at: now) else { return nil }
        dish.apply(state)
        if let container { dish.container = container }
        _ = log(.edited, on: dish, at: now, grams: state.gramsPerPortion, oldGrams: old, context: context)
        if outcome.archived { _ = log(.archived, on: dish, at: now, context: context) }
        try commit(context)
        return outcome
    }

    // MARK: Eat / undo

    /// "Zjedol som porciu": commits immediately, then shows the undo banner (only after a successful save).
    static func eat(_ dish: Dish, context: ModelContext, router: AppRouter, now: Date = .now) throws {
        var state = dish.state
        guard let outcome = try? state.eat(at: now) else { return }
        dish.apply(state)
        let event = log(.ate, on: dish, at: now, grams: outcome.grams, context: context)
        event.recalcSequence = outcome.recalcSequence
        if outcome.archived { _ = log(.archived, on: dish, at: now, context: context) }
        try commit(context)
        router.didEat(dishUID: dish.uid, eventUID: event.uid, portionsLeft: outcome.portionsLeft)
    }

    /// Undo banner "Späť".
    static func undo(_ banner: UndoBanner, context: ModelContext) throws {
        guard let dish = try findDish(banner.dishUID, context: context),
              let event = dish.events.first(where: { $0.uid == banner.eventUID }) else { return }
        try undoEat(event, of: dish, context: context)
    }

    /// Removes one `.ate` event and gives the portion back (rules in `DishState.undoEat`).
    static func undoEat(_ event: DishEvent, of dish: Dish, context: ModelContext) throws {
        guard event.kind == .ate else { return }
        var state = dish.state
        let unarchived = state.undoEat(recalcSequence: event.recalcSequence)
        dish.apply(state)
        dish.events.removeAll { $0.uid == event.uid }
        context.delete(event)
        if unarchived {
            let markers = dish.events.filter { $0.kind == .archived }
            dish.events.removeAll { $0.kind == .archived }
            markers.forEach { context.delete($0) }
        }
        try commit(context)
    }

    // MARK: Recalc / archive / delete

    /// Returns `false` when the re-weigh is invalid (nothing changed); throws when saving failed.
    @discardableResult
    static func recalculate(_ dish: Dish, grossGrams: Int, portionsLeft: Int, context: ModelContext,
                            now: Date = .now) throws -> Bool {
        var state = dish.state
        guard let outcome = try? state.recalculate(grossGrams: grossGrams, portionsLeft: portionsLeft, at: now) else {
            return false
        }
        dish.apply(state)
        _ = log(.recalculated, on: dish, at: now, grams: outcome.newGrams, oldGrams: outcome.oldGrams, context: context)
        try commit(context)
        return true
    }

    /// "Hotovo, zjedené".
    static func archive(_ dish: Dish, context: ModelContext, now: Date = .now) throws {
        var state = dish.state
        state.archive(at: now)
        dish.apply(state)
        _ = log(.archived, on: dish, at: now, context: context)
        try commit(context)
    }

    private static func findDish(_ uid: UUID, context: ModelContext) throws -> Dish? {
        var descriptor = FetchDescriptor<Dish>(predicate: #Predicate { $0.uid == uid })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    static func delete(_ uid: UUID, context: ModelContext) throws {
        guard let dish = try findDish(uid, context: context) else { return }
        context.delete(dish)
        try commit(context)
    }

    // MARK: Containers

    @discardableResult
    static func createContainer(name: String, tareGrams: Int, photo: Data?, context: ModelContext) throws -> FoodContainer {
        let c = FoodContainer(name: name, tareGrams: tareGrams, photo: photo)
        context.insert(c)
        try commit(context)
        return c
    }

    static func updateContainer(_ c: FoodContainer, name: String, tareGrams: Int, photo: Data?,
                                context: ModelContext) throws {
        c.name = name
        c.tareGrams = tareGrams
        c.photo = photo
        try commit(context)
    }

    static func deleteContainer(_ uid: UUID, context: ModelContext) throws {
        var descriptor = FetchDescriptor<FoodContainer>(predicate: #Predicate { $0.uid == uid })
        descriptor.fetchLimit = 1
        guard let c = try context.fetch(descriptor).first, !c.isInUse else { return }
        context.delete(c)
        try commit(context)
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
