import XCTest
@testable import PorcieCore

final class DishStateTests: XCTestCase {
    private func newDish(portions: Int = 4) -> DishState {
        DishState(input: T.input(portions: portions))
    }

    // MARK: Create

    func testNewDish() {
        let d = newDish()
        XCTAssertEqual(d.gramsPerPortion, 230)
        XCTAssertEqual(d.portionsLeft, 4)
        XCTAssertEqual(d.portionsEaten, 0)
        XCTAssertFalse(d.isArchived)
        // cooked Sat 5 Dec + 5 days (day 1 = cook day) → Wed 9 Dec
        XCTAssertEqual(d.eatBy, T.day(2026, 12, 9))
        XCTAssertEqual(d.daysLeft(now: T.today, calendar: T.cal), 1)
    }

    // MARK: Eat / archive / undo

    func testEatDecrementsAndLogsRoundedGrams() throws {
        var d = DishState(input: T.input(gross: 1421, portions: 4)) // 250.25 g → 250
        let out = try d.eat(at: T.today)
        XCTAssertEqual(out.grams, 250)
        XCTAssertEqual(out.portionsLeft, 3)
        XCTAssertFalse(out.archived)
        XCTAssertEqual(d.portionsEaten, 1)
    }

    func testArchiveOnLastPortion() throws {
        var d = newDish(portions: 2)
        _ = try d.eat(at: T.today)
        let last = try d.eat(at: T.today)
        XCTAssertTrue(last.archived)
        XCTAssertEqual(last.portionsLeft, 0)
        XCTAssertEqual(d.archivedAt, T.today)
        XCTAssertThrowsError(try d.eat(at: T.today)) { XCTAssertEqual($0 as? DishStateError, .archived) }
    }

    func testUndoGivesPortionBackAndUnarchives() throws {
        var d = newDish(portions: 1)
        let out = try d.eat(at: T.today)
        XCTAssertTrue(out.archived)
        let unarchived = d.undoEat(recalcSequence: 0)
        XCTAssertTrue(unarchived)
        XCTAssertNil(d.archivedAt)
        XCTAssertEqual(d.portionsLeft, 1)
        XCTAssertEqual(d.portionsEaten, 0)
    }

    func testUndoWithNothingEatenIsNoOp() {
        var d = newDish()
        XCTAssertFalse(d.undoEat(recalcSequence: 0))
        XCTAssertEqual(d.portionsLeft, 4)
        XCTAssertEqual(d.portionsEaten, 0)
    }

    func testManualArchive() {
        var d = newDish()
        d.archive(at: T.today)
        XCTAssertTrue(d.isArchived)
        d.archive(at: T.date(2026, 12, 9))
        XCTAssertEqual(d.archivedAt, T.today) // first archive date is kept
    }

    func testArchiveReasons() throws {
        var a = newDish(portions: 1)
        _ = try a.eat(at: T.today)
        XCTAssertEqual(a.archiveReason, .lastPortion)

        var m = newDish()
        m.archive(at: T.today)
        XCTAssertEqual(m.archiveReason, .manual)

        var e = newDish()
        _ = try e.eat(at: T.today)
        _ = try e.applyEdit(T.input(portions: 1), at: T.today)
        XCTAssertEqual(e.archiveReason, .edited)
    }

    func testUndoDoesNotReopenManualArchive() throws {
        // Eat a non-final portion, tap "Hotovo, zjedené" while the banner is visible, then "Späť".
        var d = newDish()
        let out = try d.eat(at: T.today)
        XCTAssertFalse(out.archived)
        d.archive(at: T.date(2026, 12, 8, 12, 1))
        XCTAssertFalse(d.undoEat(recalcSequence: out.recalcSequence))
        XCTAssertTrue(d.isArchived, "a manual archive stays archived")
        XCTAssertEqual(d.archiveReason, .manual)
        XCTAssertEqual(d.portionsEaten, 0, "the history count is still fixed")
        XCTAssertEqual(d.portionsLeft, 4)
    }

    func testUndoReopensOnlyLastPortionArchive() throws {
        var d = newDish(portions: 2)
        _ = try d.eat(at: T.today)
        let last = try d.eat(at: T.today)
        XCTAssertTrue(last.archived)
        XCTAssertTrue(d.undoEat(recalcSequence: last.recalcSequence))
        XCTAssertNil(d.archiveReason)
        XCTAssertFalse(d.isArchived)
    }

    func testRestoreKeepsArchiveReason() {
        let d = DishState(name: "x", containerName: "y", tareGrams: 420, grossGrams: 1340, portionsTotal: 4,
                          portionsEaten: 1, gramsPerPortionExact: 230, cookedDate: T.day(2026, 12, 5),
                          shelfLifeDays: 5, archivedAt: T.today, lastRecalc: nil, eatenSinceRecalc: 0,
                          archiveReason: .manual)
        XCTAssertEqual(d.archiveReason, .manual)
        XCTAssertEqual(ArchiveReason(rawValue: "lastPortion"), .lastPortion)
    }

    // MARK: Recalc

    func testRecalcSpecExample() throws {
        var d = newDish()
        _ = try d.eat(at: T.date(2026, 12, 6))
        _ = try d.eat(at: T.date(2026, 12, 7))
        let r = try d.recalculate(grossGrams: 860, portionsLeft: 2, at: T.today)
        XCTAssertEqual(r, RecalcOutcome(oldGrams: 230, newGrams: 220))
        XCTAssertEqual(d.gramsPerPortion, 220)
        XCTAssertEqual(d.portionsLeft, 2)
        XCTAssertEqual(d.grossGrams, 1340, "cooking record is kept")
    }

    func testRecalcCanChangePortionsLeft() throws {
        var d = newDish()
        _ = try d.eat(at: T.date(2026, 12, 6))
        // 3 left on paper, but Adam sees only 2 in the box.
        _ = try d.recalculate(grossGrams: 860, portionsLeft: 2, at: T.today)
        XCTAssertEqual(d.portionsLeft, 2)
        let out = try d.eat(at: T.date(2026, 12, 8, 13, 0))
        XCTAssertEqual(out.grams, 220)
        XCTAssertEqual(out.portionsLeft, 1)
    }

    func testRecalcValidation() {
        var d = newDish()
        XCTAssertThrowsError(try d.recalculate(grossGrams: 420, portionsLeft: 2, at: T.today)) {
            XCTAssertEqual($0 as? DishStateError, .recalcWeightNotAboveTare(tareGrams: 420))
        }
        XCTAssertThrowsError(try d.recalculate(grossGrams: 860, portionsLeft: 0, at: T.today))
        XCTAssertThrowsError(try d.recalculate(grossGrams: 860, portionsLeft: 5, at: T.today))
        XCTAssertThrowsError(try d.recalculate(grossGrams: 20_001, portionsLeft: 2, at: T.today))
        XCTAssertEqual(d.gramsPerPortion, 230, "failed recalc changes nothing")
    }

    func testUndoAfterRecalcOnlyAffectsEatsAfterRecalc() throws {
        var d = newDish()
        let early = T.date(2026, 12, 6)
        _ = try d.eat(at: early)
        _ = try d.recalculate(grossGrams: 860, portionsLeft: 2, at: T.date(2026, 12, 7))
        let late = T.date(2026, 12, 8)
        _ = try d.eat(at: late)
        XCTAssertEqual(d.portionsLeft, 1)
        // Undo the eat after the re-weigh → portion back.
        d.undoEat(recalcSequence: 1)
        XCTAssertEqual(d.portionsLeft, 2)
        // Removing the eat from before the re-weigh only fixes the history counter.
        d.undoEat(recalcSequence: 0)
        XCTAssertEqual(d.portionsLeft, 2)
        XCTAssertEqual(d.portionsEaten, 0)
    }

    func testEatStoresRecalcSequence() throws {
        var d = newDish()
        XCTAssertEqual(try d.eat(at: T.date(2026, 12, 6)).recalcSequence, 0)
        _ = try d.recalculate(grossGrams: 860, portionsLeft: 2, at: T.date(2026, 12, 7))
        XCTAssertEqual(d.recalcSequence, 1)
        XCTAssertEqual(try d.eat(at: T.today).recalcSequence, 1)
        _ = try d.recalculate(grossGrams: 640, portionsLeft: 1, at: T.today)
        XCTAssertEqual(d.recalcSequence, 2)
    }

    func testUndoWithEqualTimestampsUsesSequence() throws {
        // An eat right before a re-weigh shares its timestamp with the re-weigh and with the next eat.
        var d = newDish()
        let t = T.today
        let before = try d.eat(at: t)
        _ = try d.recalculate(grossGrams: 1110, portionsLeft: 3, at: t)
        let after = try d.eat(at: t)
        XCTAssertEqual(d.portionsLeft, 2)
        // Undo of the older eat: no portion back (the re-weigh already counted it).
        d.undoEat(recalcSequence: before.recalcSequence)
        XCTAssertEqual(d.portionsLeft, 2)
        XCTAssertEqual(d.eatenSinceRecalc, 1)
        // Undo of the eat after the re-weigh: portion back.
        d.undoEat(recalcSequence: after.recalcSequence)
        XCTAssertEqual(d.portionsLeft, 3)
        XCTAssertEqual(d.portionsEaten, 0)
    }

    func testUndoWithClockMovingBackward() throws {
        // The phone clock jumps back: the eat after the re-weigh has an *earlier* timestamp.
        var d = newDish()
        _ = try d.recalculate(grossGrams: 1110, portionsLeft: 3, at: T.date(2026, 12, 8, 18, 0))
        let after = try d.eat(at: T.date(2026, 12, 8, 9, 0))
        XCTAssertEqual(d.portionsLeft, 2)
        d.undoEat(recalcSequence: after.recalcSequence)
        XCTAssertEqual(d.portionsLeft, 3, "still gives the portion back")
    }

    func testUndoOfEatFromAnOlderRecalc() throws {
        var d = newDish()
        _ = try d.recalculate(grossGrams: 1110, portionsLeft: 3, at: T.date(2026, 12, 7))
        let first = try d.eat(at: T.date(2026, 12, 7, 13, 0))
        _ = try d.recalculate(grossGrams: 860, portionsLeft: 2, at: T.date(2026, 12, 8))
        d.undoEat(recalcSequence: first.recalcSequence)
        XCTAssertEqual(d.portionsLeft, 2, "the newer re-weigh already saw the real amount")
    }

    // MARK: Edit

    func testEditWithoutRecalcRecomputesFromOriginalEntry() throws {
        var d = newDish()
        _ = try d.eat(at: T.today)
        // Typo fix: it was 5 portions and 1 420 g.
        let out = try d.applyEdit(T.input(gross: 1420, portions: 5), at: T.today)
        XCTAssertFalse(out.keptRecalc)
        XCTAssertEqual(d.gramsPerPortion, 200)
        XCTAssertEqual(d.portionsLeft, 4, "left = total − eaten")
        XCTAssertEqual(out.portionsLeft, 4)
        XCTAssertFalse(out.archived)
    }

    func testNameOnlyEditWithSnapshotKeepsPortion() throws {
        // The edit form sends the dish's saved snapshot (420 g) even if the library tare changed since.
        var d = newDish()
        _ = try d.eat(at: T.today)
        var input = T.input(name: "Bolognese")
        input.containerName = d.containerName
        input.tareGrams = d.tareGrams
        _ = try d.applyEdit(input, at: T.today)
        XCTAssertEqual(d.name, "Bolognese")
        XCTAssertEqual(d.tareGrams, 420)
        XCTAssertEqual(d.gramsPerPortion, 230, "a name-only edit never changes the portion")
        XCTAssertEqual(d.portionsLeft, 3)
    }

    func testEditContainerChangesTare() throws {
        var d = newDish()
        var input = T.input(tare: 180)
        input.containerName = "Malá okrúhla"
        _ = try d.applyEdit(input, at: T.today)
        XCTAssertEqual(d.containerName, "Malá okrúhla")
        XCTAssertEqual(d.gramsPerPortion, 290) // (1340 − 180) / 4
    }

    func testEditAfterEatenPortionsNeverBelowZeroAndArchives() throws {
        var d = newDish()
        _ = try d.eat(at: T.today)
        _ = try d.eat(at: T.today)
        _ = try d.eat(at: T.today)
        XCTAssertEqual(d.previewEdit(portionsTotal: 2), 0)
        let out = try d.applyEdit(T.input(portions: 2), at: T.today)
        XCTAssertEqual(out.portionsLeft, 0)
        XCTAssertTrue(out.archived)
        XCTAssertTrue(d.isArchived)
        XCTAssertEqual(d.portionsEaten, 3, "eaten portions are never forgotten")
        // Undo one eat: still covered (2 total, 2 eaten) → stays archived.
        d.undoEat(recalcSequence: 0)
        XCTAssertEqual(d.portionsLeft, 0)
        XCTAssertTrue(d.isArchived)
    }

    func testEditAfterRecalcKeepsLatestRecalc() throws {
        var d = newDish()
        _ = try d.eat(at: T.date(2026, 12, 6))
        _ = try d.eat(at: T.date(2026, 12, 7))
        _ = try d.recalculate(grossGrams: 860, portionsLeft: 2, at: T.date(2026, 12, 7, 18, 0))
        let out = try d.applyEdit(T.input(name: "Bolognese", gross: 1500, portions: 5, shelf: 3), at: T.today)
        XCTAssertTrue(out.keptRecalc)
        XCTAssertEqual(d.gramsPerPortion, 220, "latest recalc wins")
        XCTAssertEqual(d.portionsLeft, 2)
        XCTAssertEqual(d.name, "Bolognese")
        XCTAssertEqual(d.grossGrams, 1500)
        XCTAssertEqual(d.shelfLifeDays, 3)
    }

    func testEditAfterRecalcClampsLeftToNewTotal() throws {
        var d = newDish()
        _ = try d.recalculate(grossGrams: 1200, portionsLeft: 4, at: T.today)
        _ = try d.applyEdit(T.input(portions: 3), at: T.today)
        XCTAssertEqual(d.portionsLeft, 3)
        XCTAssertEqual(d.lastRecalc?.grossGrams, 1200, "recorded weigh-in is kept")
        XCTAssertEqual(d.gramsPerPortion, 195, "(1200 − 420) / 4 from the weigh-in")

        // Every eat subtracts exactly one.
        let t1 = T.date(2026, 12, 8, 13, 0)
        XCTAssertEqual(try d.eat(at: t1).portionsLeft, 2)
        // Undo gives exactly one back.
        d.undoEat(recalcSequence: 1)
        XCTAssertEqual(d.portionsLeft, 3)

        XCTAssertEqual(try d.eat(at: T.date(2026, 12, 8, 14, 0)).portionsLeft, 2)
        XCTAssertEqual(try d.eat(at: T.date(2026, 12, 8, 15, 0)).portionsLeft, 1)
        let lastAt = T.date(2026, 12, 8, 16, 0)
        let last = try d.eat(at: lastAt)
        XCTAssertEqual(last.portionsLeft, 0)
        XCTAssertTrue(last.archived, "three eats for three shown portions")

        // Undo of the last portion reopens the dish with one portion.
        XCTAssertTrue(d.undoEat(recalcSequence: 1))
        XCTAssertFalse(d.isArchived)
        XCTAssertEqual(d.portionsLeft, 1)
        XCTAssertTrue(try d.eat(at: lastAt).archived)
    }

    func testEditAfterRecalcWithEatsBeforeEdit() throws {
        var d = newDish()
        _ = try d.recalculate(grossGrams: 1200, portionsLeft: 4, at: T.date(2026, 12, 7, 18, 0))
        let e1 = T.date(2026, 12, 8, 12, 0)
        let e2 = T.date(2026, 12, 8, 13, 0)
        _ = try d.eat(at: e1)
        _ = try d.eat(at: e2)
        XCTAssertEqual(d.portionsLeft, 2)
        // It was only 3 portions: 2 eaten, so 1 is left.
        XCTAssertEqual(d.previewEdit(portionsTotal: 3), 2)
        XCTAssertEqual(d.previewEdit(portionsTotal: 1), 1)
        let out = try d.applyEdit(T.input(portions: 1), at: T.date(2026, 12, 8, 14, 0))
        XCTAssertEqual(out.portionsLeft, 1)
        XCTAssertFalse(out.archived)
        XCTAssertEqual(d.lastRecalc?.portionsLeft, 3, "baseline = new total + eaten since recalc")
        XCTAssertEqual(d.lastRecalc?.grossGrams, 1200)

        let e3 = T.date(2026, 12, 8, 19, 0)
        let last = try d.eat(at: e3)
        XCTAssertEqual(last.portionsLeft, 0)
        XCTAssertTrue(last.archived, "one eat for the one shown portion")
        XCTAssertTrue(d.undoEat(recalcSequence: 1), "undo of the last portion reopens")
        XCTAssertEqual(d.portionsLeft, 1)
        // Undoing the eats from before the edit can never show more than the total.
        d.undoEat(recalcSequence: 1)
        d.undoEat(recalcSequence: 1)
        XCTAssertEqual(d.portionsLeft, 1)
        XCTAssertEqual(d.portionsEaten, 0)
    }

    func testEatAfterUndoAtEditedTotalDecrementsImmediately() throws {
        var d = newDish()
        let weighedAt = T.date(2026, 12, 7, 18, 0)
        _ = try d.recalculate(grossGrams: 1200, portionsLeft: 4, at: weighedAt)
        let first = try d.eat(at: T.date(2026, 12, 8, 12, 0))
        let second = try d.eat(at: T.date(2026, 12, 8, 13, 0))
        let edit = try d.applyEdit(T.input(portions: 3), at: T.date(2026, 12, 8, 14, 0))
        XCTAssertEqual(edit.portionsLeft, 2)

        XCTAssertFalse(d.undoEat(recalcSequence: second.recalcSequence))
        XCTAssertEqual(d.portionsLeft, 3)
        XCTAssertFalse(d.undoEat(recalcSequence: first.recalcSequence))
        XCTAssertEqual(d.portionsLeft, 3, "undo cannot exceed the edited total")
        XCTAssertEqual(d.portionsEaten, 0)
        XCTAssertEqual(d.eatenSinceRecalc, 0)
        XCTAssertEqual(d.lastRecalc?.date, weighedAt)
        XCTAssertEqual(d.lastRecalc?.grossGrams, 1200)
        XCTAssertEqual(d.lastRecalc?.gramsPerPortionExact, 195)

        let next = try d.eat(at: T.date(2026, 12, 8, 15, 0))
        XCTAssertEqual(next.portionsLeft, 2, "the first eat after undo must decrement the visible count")
        XCTAssertEqual(next.grams, 195)
        XCTAssertEqual(next.recalcSequence, first.recalcSequence)
        XCTAssertFalse(next.archived)
    }

    func testRecalcAfterEdit() throws {
        var d = newDish()
        _ = try d.applyEdit(T.input(tare: 400), at: T.today) // (1340 − 400) / 4 = 235
        XCTAssertEqual(d.gramsPerPortion, 235)
        let r = try d.recalculate(grossGrams: 900, portionsLeft: 2, at: T.today) // uses new tare 400
        XCTAssertEqual(r, RecalcOutcome(oldGrams: 235, newGrams: 250))
    }

    func testEditRejectsWeightNotAboveTare() {
        var d = newDish()
        XCTAssertThrowsError(try d.applyEdit(T.input(gross: 400), at: T.today))
        XCTAssertEqual(d.gramsPerPortion, 230)
    }

    func testEditArchivedDishFails() {
        var d = newDish()
        d.archive(at: T.today)
        XCTAssertThrowsError(try d.applyEdit(T.input(), at: T.today)) {
            XCTAssertEqual($0 as? DishStateError, .archived)
        }
    }

    // MARK: Restore

    func testRestoreDerivesPortionsLeft() {
        let r = RecalcRecord(date: T.today, grossGrams: 860, portionsLeft: 2, gramsPerPortionExact: 220, sequence: 1)
        let d = DishState(name: "x", containerName: "y", tareGrams: 420, grossGrams: 1340, portionsTotal: 4,
                          portionsEaten: 3, gramsPerPortionExact: 220, cookedDate: T.day(2026, 12, 8), shelfLifeDays: 5,
                          archivedAt: nil, lastRecalc: r, eatenSinceRecalc: 1)
        XCTAssertEqual(d.portionsLeft, 1)
        let plain = DishState(name: "x", containerName: "y", tareGrams: 420, grossGrams: 1340, portionsTotal: 4,
                              portionsEaten: 6, gramsPerPortionExact: 230, cookedDate: T.day(2026, 12, 8), shelfLifeDays: 5,
                              archivedAt: nil, lastRecalc: nil, eatenSinceRecalc: 0)
        XCTAssertEqual(plain.portionsLeft, 0, "never below 0")
    }
}

final class ValidationAndHelperTests: XCTestCase {
    private func draft(name: String = "Ryža", gross: Int? = 800, portions: Int? = 4, tare: Int? = 180,
                       cooked: CivilDate = T.day(2026, 12, 8), shelf: Int = 5) -> DishDraft {
        DishDraft(name: name, containerName: tare == nil ? nil : "Malá okrúhla", tareGrams: tare,
                  grossGrams: gross, portionsTotal: portions, cookedDate: cooked, shelfLifeDays: shelf)
    }

    func testValidDraft() throws {
        let r = DishValidation.validate(draft(name: "  Ryža  "), now: T.today, calendar: T.cal)
        let input = try r.get()
        XCTAssertEqual(input.name, "Ryža")
        XCTAssertEqual(input.cookedDate, T.day(2026, 12, 8))
    }

    func testPortionsNeverPrefilledMeansInvalid() {
        XCTAssertEqual(DishValidation.errors(draft(portions: nil), now: T.today, calendar: T.cal)[.portions], .portionsTooFew)
        XCTAssertEqual(DishValidation.errors(draft(portions: 0), now: T.today, calendar: T.cal)[.portions], .portionsTooFew)
        XCTAssertEqual(DishValidation.errors(draft(portions: 21), now: T.today, calendar: T.cal)[.portions], .portionsTooMany)
        XCTAssertNil(DishValidation.errors(draft(portions: 20), now: T.today, calendar: T.cal)[.portions])
    }

    func testWeightRules() {
        let e = { (g: Int?) in DishValidation.errors(self.draft(gross: g), now: T.today, calendar: T.cal)[.weight] }
        XCTAssertEqual(e(150), .weightNotAboveTare(tareGrams: 180))
        XCTAssertEqual(e(180), .weightNotAboveTare(tareGrams: 180))
        XCTAssertNil(e(181))
        XCTAssertEqual(e(nil), .weightMissing)
        XCTAssertEqual(e(0), .weightMissing)
        XCTAssertEqual(e(20_001), .weightTooHigh)
        XCTAssertNil(e(20_000))
    }

    func testNameContainerDateShelfRules() {
        let errs = DishValidation.errors(draft(name: "   ", tare: nil, cooked: T.day(2026, 12, 9), shelf: 11),
                                         now: T.today, calendar: T.cal)
        XCTAssertEqual(errs[.name], .nameEmpty)
        XCTAssertEqual(errs[.container], .containerMissing)
        XCTAssertEqual(errs[.cookedDate], .cookedInFuture)
        XCTAssertEqual(errs[.shelfLife], .shelfLifeOutOfRange)
        XCTAssertEqual(DishValidation.errors(draft(name: String(repeating: "a", count: 41)), now: T.today, calendar: T.cal)[.name], .nameTooLong)
        if case .failure(let first) = DishValidation.validate(draft(name: "", tare: nil), now: T.today, calendar: T.cal) {
            XCTAssertEqual(first, .nameEmpty, "first error in tap order")
        } else {
            XCTFail("expected failure")
        }
    }

    func testContainerValidation() {
        XCTAssertEqual(ContainerValidation.nameError(" "), .nameEmpty)
        XCTAssertNil(ContainerValidation.nameError("Veľká sklenená"))
        XCTAssertEqual(ContainerValidation.tareError(nil), .tareOutOfRange)
        XCTAssertEqual(ContainerValidation.tareError(0), .tareOutOfRange)
        XCTAssertEqual(ContainerValidation.tareError(5001), .tareOutOfRange)
        XCTAssertNil(ContainerValidation.tareError(420))
    }

    func testShelfLifeMemoryPerName() {
        var m = ShelfLifeMemory()
        XCTAssertEqual(m.days(for: "Ryža"), 5, "default")
        m.remember(2, for: "Ryža")
        XCTAssertEqual(m.days(for: "ryza"), 2, "case and diacritics insensitive")
        XCTAssertEqual(m.days(for: "  RYŽA "), 2)
        XCTAssertEqual(m.days(for: "Cestoviny"), 5)
        m.remember(11, for: "Ryža") // out of range is ignored
        XCTAssertEqual(m.days(for: "Ryža"), 2)
        m.remember(3, for: "")
        XCTAssertEqual(m.storage.count, 1)
    }

    func testRecentNames() {
        let uses = [
            NameUse(name: "Kuracie prsia", date: T.date(2026, 12, 7), containerKey: "A"),
            NameUse(name: "kuracie prsia", date: T.date(2026, 12, 1), containerKey: "B"),
            NameUse(name: "Ryža", date: T.date(2026, 12, 6), containerKey: nil),
            NameUse(name: "Staré", date: T.date(2026, 9, 1), containerKey: nil), // > 60 days
        ] + (1...8).map { NameUse(name: "Jedlo \($0)", date: T.date(2026, 11, $0), containerKey: nil) }
        let s = RecentNames.suggestions(from: uses, now: T.today, calendar: T.cal)
        XCTAssertEqual(s.count, 6)
        XCTAssertEqual(s[0].name, "Kuracie prsia")
        XCTAssertEqual(s[0].containerKey, "A", "container of the newest use")
        XCTAssertEqual(s[1].name, "Ryža")
        XCTAssertFalse(s.contains { $0.name == "Staré" })
        XCTAssertEqual(s.filter { ShelfLifeMemory.key(for: $0.name) == "kuracie prsia" }.count, 1)
    }
}
