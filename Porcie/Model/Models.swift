import Foundation
import SwiftData
import PorcieCore

/// A container ("Dóza") from Adam's kitchen: name, photo and empty weight (tare).
@Model
final class FoodContainer {
    var uid: UUID = UUID()
    var name: String = ""
    var tareGrams: Int = 0
    /// Downscaled JPEG (max 1024 px), stored outside the SQLite file.
    @Attribute(.externalStorage) var photo: Data?
    var createdAt: Date = Date()
    @Relationship(deleteRule: .nullify, inverse: \Dish.container) var dishes: [Dish] = []

    init(name: String, tareGrams: Int, photo: Data?, createdAt: Date = .now) {
        self.name = name
        self.tareGrams = tareGrams
        self.photo = photo
        self.createdAt = createdAt
    }

    var activeDish: Dish? {
        dishes.filter { $0.archivedAt == nil }.min { $0.createdAt < $1.createdAt }
    }

    var isInUse: Bool { activeDish != nil }
}

enum DishEventKind: String, Codable {
    case cooked, ate, recalculated, archived, edited
}

/// A cooked dish ("Jedlo"). Mutations always go through `DishState` (PorcieCore) via `state` / `apply`.
@Model
final class Dish {
    var uid: UUID = UUID()
    var name: String = ""
    /// Snapshot of the container name and tare when the dish was saved (later container edits don't change it).
    var containerName: String = ""
    var tareGrams: Int = 0
    var container: FoodContainer?
    /// Weight with container, as entered when cooking.
    var grossGrams: Int = 0
    var portionsTotal: Int = 0
    var portionsLeft: Int = 0
    var portionsEaten: Int = 0
    var gramsPerPortionExact: Double = 0
    /// Cook day as a civil date `yyyymmdd` (e.g. 20261208), so a time-zone change never moves it.
    var cookedDay: Int = 0
    var shelfLifeDays: Int = 5
    var archivedAt: Date?
    /// `ArchiveReason` raw value (lastPortion / manual / edited) while archived.
    var archiveReasonRaw: String?
    var createdAt: Date = Date()
    // Latest recalculation (Prepočítať), if any.
    var recalcDate: Date?
    var recalcGrossGrams: Int?
    var recalcPortionsLeft: Int?
    var recalcGramsExact: Double?
    /// Sequence number of the latest recalculation (0 = none). See `RecalcRecord.sequence`.
    var recalcSequence: Int = 0
    var eatenSinceRecalc: Int = 0
    @Relationship(deleteRule: .cascade, inverse: \DishEvent.dish) var events: [DishEvent] = []

    init(createdAt: Date = .now) {
        self.createdAt = createdAt
    }
}

@Model
final class DishEvent {
    var uid: UUID = UUID()
    var date: Date = Date()
    var kindRaw: String = DishEventKind.ate.rawValue
    /// Portion size at that moment (ate, cooked, recalculated/edited: new size).
    var grams: Int?
    /// Previous portion size (recalculated / edited).
    var oldGrams: Int?
    /// `.ate` only: the dish's recalculation sequence when this portion was eaten (undo rule).
    var recalcSequence: Int = 0
    var dish: Dish?

    init(kind: DishEventKind, date: Date, grams: Int? = nil, oldGrams: Int? = nil) {
        self.kindRaw = kind.rawValue
        self.date = date
        self.grams = grams
        self.oldGrams = oldGrams
    }

    var kind: DishEventKind {
        DishEventKind(rawValue: kindRaw) ?? .ate
    }
}

// MARK: - Bridge to the pure state machine

extension Dish {
    var state: DishState {
        var recalc: RecalcRecord?
        if let d = recalcDate, let g = recalcGrossGrams, let l = recalcPortionsLeft, let e = recalcGramsExact {
            recalc = RecalcRecord(date: d, grossGrams: g, portionsLeft: l, gramsPerPortionExact: e,
                                  sequence: max(1, recalcSequence))
        }
        return DishState(name: name, containerName: containerName, tareGrams: tareGrams, grossGrams: grossGrams,
                         portionsTotal: portionsTotal, portionsEaten: portionsEaten,
                         gramsPerPortionExact: gramsPerPortionExact, cookedDate: cookedDate,
                         shelfLifeDays: shelfLifeDays, archivedAt: archivedAt, lastRecalc: recalc,
                         eatenSinceRecalc: eatenSinceRecalc,
                         archiveReason: archiveReasonRaw.flatMap(ArchiveReason.init(rawValue:)))
    }

    func apply(_ s: DishState) {
        name = s.name
        containerName = s.containerName
        tareGrams = s.tareGrams
        grossGrams = s.grossGrams
        portionsTotal = s.portionsTotal
        portionsEaten = s.portionsEaten
        portionsLeft = s.portionsLeft
        gramsPerPortionExact = s.gramsPerPortionExact
        cookedDay = s.cookedDate.yyyymmdd
        shelfLifeDays = s.shelfLifeDays
        archivedAt = s.archivedAt
        archiveReasonRaw = s.archiveReason?.rawValue
        recalcDate = s.lastRecalc?.date
        recalcGrossGrams = s.lastRecalc?.grossGrams
        recalcPortionsLeft = s.lastRecalc?.portionsLeft
        recalcGramsExact = s.lastRecalc?.gramsPerPortionExact
        recalcSequence = s.recalcSequence
        eatenSinceRecalc = s.eatenSinceRecalc
    }

    var gramsPerPortion: Int { PortionMath.roundedGrams(gramsPerPortionExact) }
    var hasRecalc: Bool { recalcDate != nil }

    /// Cook day; falls back to the creation day if the stored value is not a valid date.
    var cookedDate: CivilDate {
        CivilDate(yyyymmdd: cookedDay) ?? CivilDate(createdAt, calendar: .current)
    }

    var eatBy: CivilDate {
        Freshness.eatBy(cookedDay: cookedDate, shelfLifeDays: shelfLifeDays)
    }

    func daysLeft(now: Date, calendar: Calendar = .current) -> Int {
        Freshness.daysLeft(eatBy: eatBy, now: now, calendar: calendar)
    }

    /// History rows, newest first (the internal `.archived` marker is not shown).
    var historyEvents: [DishEvent] {
        events.filter { $0.kind != .archived }.sorted { $0.date > $1.date }
    }
}
