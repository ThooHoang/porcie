import Foundation

/// The latest "Prepočítať" (re-weigh) of a dish.
public struct RecalcRecord: Equatable, Sendable {
    public var date: Date
    public var grossGrams: Int
    /// Effective count baseline; edits and undo can cap it without changing the weighed grams.
    public var portionsLeft: Int
    public var gramsPerPortionExact: Double
    /// 1 for the first recalculation of the dish, 2 for the second, … (0 = no recalculation).
    /// Each eat stores the sequence current at that moment; undo compares numbers, never clocks.
    public var sequence: Int

    public init(date: Date, grossGrams: Int, portionsLeft: Int, gramsPerPortionExact: Double, sequence: Int = 1) {
        self.date = date
        self.grossGrams = grossGrams
        self.portionsLeft = portionsLeft
        self.gramsPerPortionExact = gramsPerPortionExact
        self.sequence = sequence
    }
}

/// Why a dish moved to "Zjedené". Only `.lastPortion` can be reopened by undoing an eat.
public enum ArchiveReason: String, Equatable, Sendable {
    /// The last portion was eaten.
    case lastPortion
    /// "Hotovo, zjedené" (Adam decided, maybe with portions left).
    case manual
    /// An edit made the eaten portions cover the whole dish.
    case edited
}

public enum DishStateError: Error, Equatable, Sendable {
    case archived
    case noPortionsLeft
    case invalid(DishInputError)
    case recalcWeightNotAboveTare(tareGrams: Int)
    case recalcWeightTooHigh
    case recalcPortionsOutOfRange
}

public struct EatOutcome: Equatable, Sendable {
    /// Rounded grams of the portion that was eaten (logged in history).
    public var grams: Int
    public var portionsLeft: Int
    /// `true` when this was the last portion and the dish moved to "hotové".
    public var archived: Bool
    /// Recalculation sequence at the time of eating; store it on the eat event for undo.
    public var recalcSequence: Int
}

public struct RecalcOutcome: Equatable, Sendable {
    public var oldGrams: Int
    public var newGrams: Int
}

public struct EditOutcome: Equatable, Sendable {
    public var portionsLeft: Int
    public var archived: Bool
    /// `true` when the portion size was kept from the latest recalculation.
    public var keptRecalc: Bool
}

/// Pure state machine of one dish.
///
/// Rules (SPEC §2, §4, §6, §7 + Adam's overrides 2026-12-08):
/// * `portionsLeft` is **always derived**, never edited directly:
///   - no recalculation: `max(0, portionsTotal − portionsEaten)`
///   - after a recalculation: `max(0, min(portionsTotal, recalc.portionsLeft − eatenSinceRecalc))`
///     (the re-weigh is the newest truth about what is in the box).
/// * Eating logs the current rounded grams, and archives the dish when the last portion is eaten.
/// * Undo of an eat logged **after** the latest recalculation (same recalc sequence number) gives
///   the portion back; undo of an older eat only fixes the history counter (the re-weigh already
///   saw the real amount). Sequence numbers, not timestamps, so equal times or clock changes can't
///   confuse it.
/// * Edit (Upraviť) replaces name, container, weight, portions, cooked date and shelf life.
///   Without a recalculation the portion size is recomputed from the edited original entry.
///   With a recalculation the latest recalc portion size is kept (the form says so).
///   Eaten portions are never forgotten; if they now cover all portions the dish is archived.
///   Edit and post-recalc undo cap the effective baseline at `portionsTotal + eatenSinceRecalc`,
///   so the next eat always subtracts exactly one.
public struct DishState: Equatable, Sendable {
    public var name: String
    public var containerName: String
    public var tareGrams: Int
    public var grossGrams: Int
    public var portionsTotal: Int
    public var portionsEaten: Int
    public private(set) var portionsLeft: Int
    public var gramsPerPortionExact: Double
    /// Cook day (civil date: a time-zone change never moves it).
    public var cookedDate: CivilDate
    public var shelfLifeDays: Int
    public var archivedAt: Date?
    public var archiveReason: ArchiveReason?
    public var lastRecalc: RecalcRecord?
    public var eatenSinceRecalc: Int

    /// New dish from validated input.
    public init(input: DishInput) {
        name = input.name
        containerName = input.containerName
        tareGrams = input.tareGrams
        grossGrams = input.grossGrams
        portionsTotal = input.portionsTotal
        portionsEaten = 0
        portionsLeft = input.portionsTotal
        gramsPerPortionExact = PortionMath.exactGramsPerPortion(
            grossGrams: input.grossGrams, tareGrams: input.tareGrams, portions: input.portionsTotal) ?? 0
        cookedDate = input.cookedDate
        shelfLifeDays = input.shelfLifeDays
        archivedAt = nil
        archiveReason = nil
        lastRecalc = nil
        eatenSinceRecalc = 0
    }

    /// Restore from storage. `portionsLeft` is re-derived, so a stored value can never drift.
    public init(name: String, containerName: String, tareGrams: Int, grossGrams: Int, portionsTotal: Int,
                portionsEaten: Int, gramsPerPortionExact: Double, cookedDate: CivilDate, shelfLifeDays: Int,
                archivedAt: Date?, lastRecalc: RecalcRecord?, eatenSinceRecalc: Int,
                archiveReason: ArchiveReason? = nil) {
        self.name = name
        self.containerName = containerName
        self.tareGrams = tareGrams
        self.grossGrams = grossGrams
        self.portionsTotal = portionsTotal
        self.portionsEaten = portionsEaten
        self.portionsLeft = 0
        self.gramsPerPortionExact = gramsPerPortionExact
        self.cookedDate = cookedDate
        self.shelfLifeDays = shelfLifeDays
        self.archivedAt = archivedAt
        self.archiveReason = archivedAt == nil ? nil : archiveReason
        self.lastRecalc = lastRecalc
        self.eatenSinceRecalc = eatenSinceRecalc
        self.portionsLeft = derivedPortionsLeft()
    }

    // MARK: Derived

    public var gramsPerPortion: Int { PortionMath.roundedGrams(gramsPerPortionExact) }
    public var isArchived: Bool { archivedAt != nil }
    /// Sequence number of the latest recalculation (0 = none yet).
    public var recalcSequence: Int { lastRecalc?.sequence ?? 0 }

    public var eatBy: CivilDate {
        Freshness.eatBy(cookedDay: cookedDate, shelfLifeDays: shelfLifeDays)
    }

    /// Days left from the device's local today (`now` in `calendar`).
    public func daysLeft(now: Date, calendar: Calendar) -> Int {
        Freshness.daysLeft(eatBy: eatBy, now: now, calendar: calendar)
    }

    func derivedPortionsLeft() -> Int {
        if let r = lastRecalc {
            return max(0, min(portionsTotal, r.portionsLeft - eatenSinceRecalc))
        }
        return max(0, portionsTotal - portionsEaten)
    }

    private mutating func refresh() {
        portionsLeft = derivedPortionsLeft()
    }

    private mutating func capRecalcBaseline() {
        guard var recalc = lastRecalc, recalc.portionsLeft - eatenSinceRecalc > portionsTotal else { return }
        // Change only the effective count baseline, not the weigh-in date, weight, size or sequence.
        recalc.portionsLeft = portionsTotal + eatenSinceRecalc
        lastRecalc = recalc
    }

    // MARK: Actions

    /// "Zjedol som porciu".
    public mutating func eat(at date: Date) throws -> EatOutcome {
        guard !isArchived else { throw DishStateError.archived }
        guard portionsLeft > 0 else { throw DishStateError.noPortionsLeft }
        let grams = gramsPerPortion
        portionsEaten += 1
        if lastRecalc != nil { eatenSinceRecalc += 1 }
        refresh()
        var archivedNow = false
        if portionsLeft == 0 {
            archivedAt = date
            archiveReason = .lastPortion
            archivedNow = true
        }
        return EatOutcome(grams: grams, portionsLeft: portionsLeft, archived: archivedNow,
                          recalcSequence: recalcSequence)
    }

    /// Undo one eaten portion (undo banner "Späť", or swipe-delete of a history row).
    /// `recalcSequence` is the value stored on the eat event (`EatOutcome.recalcSequence`).
    /// Returns `true` when the dish was un-archived.
    @discardableResult
    public mutating func undoEat(recalcSequence eventSequence: Int) -> Bool {
        guard portionsEaten > 0 else { return false }
        portionsEaten -= 1
        if let r = lastRecalc, eventSequence == r.sequence, eatenSinceRecalc > 0 {
            eatenSinceRecalc -= 1
            capRecalcBaseline()
        }
        refresh()
        // Only an automatic "last portion" archive is reopened. A manual "Hotovo" or an edit
        // that archived the dish stays archived (undo only fixes the counts).
        if isArchived && archiveReason == .lastPortion && portionsLeft > 0 {
            archivedAt = nil
            archiveReason = nil
            return true
        }
        return false
    }

    /// Validates a re-weigh without changing anything.
    public func recalcPreview(grossGrams: Int, portionsLeft newLeft: Int) -> Result<Int, DishStateError> {
        guard grossGrams <= PortionMath.maxGrossGrams else { return .failure(.recalcWeightTooHigh) }
        guard grossGrams > tareGrams else { return .failure(.recalcWeightNotAboveTare(tareGrams: tareGrams)) }
        guard newLeft >= 1, newLeft <= portionsTotal else { return .failure(.recalcPortionsOutOfRange) }
        let exact = Double(grossGrams - tareGrams) / Double(newLeft)
        return .success(PortionMath.roundedGrams(exact))
    }

    /// "Prepočítať": `(currentGross − tare) / portionsLeft`. Keeps `grossGrams` as the cooking record.
    public mutating func recalculate(grossGrams current: Int, portionsLeft newLeft: Int, at date: Date) throws -> RecalcOutcome {
        guard !isArchived else { throw DishStateError.archived }
        if case .failure(let err) = recalcPreview(grossGrams: current, portionsLeft: newLeft) { throw err }
        let old = gramsPerPortion
        let exact = Double(current - tareGrams) / Double(newLeft)
        lastRecalc = RecalcRecord(date: date, grossGrams: current, portionsLeft: newLeft, gramsPerPortionExact: exact,
                                  sequence: recalcSequence + 1)
        eatenSinceRecalc = 0
        gramsPerPortionExact = exact
        refresh()
        return RecalcOutcome(oldGrams: old, newGrams: gramsPerPortion)
    }

    /// What `portionsLeft` would be after an edit (for the live note in the edit form).
    public func previewEdit(portionsTotal newTotal: Int) -> Int {
        var copy = self
        copy.portionsTotal = newTotal
        return copy.derivedPortionsLeft()
    }

    /// "Upraviť" (see the type documentation for the rules).
    public mutating func applyEdit(_ input: DishInput, at date: Date) throws -> EditOutcome {
        guard !isArchived else { throw DishStateError.archived }
        guard PortionMath.exactGramsPerPortion(grossGrams: input.grossGrams, tareGrams: input.tareGrams,
                                               portions: input.portionsTotal) != nil else {
            throw DishStateError.invalid(.weightNotAboveTare(tareGrams: input.tareGrams))
        }
        name = input.name
        containerName = input.containerName
        tareGrams = input.tareGrams
        grossGrams = input.grossGrams
        portionsTotal = input.portionsTotal
        cookedDate = input.cookedDate
        shelfLifeDays = input.shelfLifeDays
        let keptRecalc = lastRecalc != nil
        if !keptRecalc {
            gramsPerPortionExact = PortionMath.exactGramsPerPortion(
                grossGrams: grossGrams, tareGrams: tareGrams, portions: portionsTotal) ?? gramsPerPortionExact
        }
        capRecalcBaseline()
        refresh()
        var archivedNow = false
        if portionsLeft == 0 {
            archivedAt = date
            archiveReason = .edited
            archivedNow = true
        }
        return EditOutcome(portionsLeft: portionsLeft, archived: archivedNow, keptRecalc: keptRecalc)
    }

    /// "Hotovo, zjedené".
    public mutating func archive(at date: Date) {
        guard archivedAt == nil else { return }
        archivedAt = date
        archiveReason = .manual
    }
}
