import XCTest
@testable import PorcieCore

final class FreshnessTests: XCTestCase {
    func testCookDayCountsAsDayOne() {
        // Override 1: cooked Tue 8 Dec, default 5 days → eat by Sat 12 Dec ("dnes + 4").
        let eatBy = Freshness.eatBy(cookedDay: T.day(2026, 12, 8), shelfLifeDays: 5)
        XCTAssertEqual(eatBy, T.day(2026, 12, 12))
        XCTAssertEqual(Freshness.defaultShelfLifeDays, 5)
    }

    func testOneDayShelfLifeMeansEatToday() {
        let eatBy = Freshness.eatBy(cookedDay: T.day(2026, 12, 8), shelfLifeDays: 1)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.today, calendar: T.cal), 0)
    }

    func testRiceTwoDays() {
        let eatBy = Freshness.eatBy(cookedDay: T.day(2026, 12, 8), shelfLifeDays: 2)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.today, calendar: T.cal), 1)
    }

    func testShelfLifeRange() {
        XCTAssertEqual(Freshness.shelfLifeRange, 1...10)
    }

    func testDaysLeftAndUrgency() {
        let eatBy = T.day(2026, 12, 10)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.date(2026, 12, 8, 23, 59), calendar: T.cal), 2)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.date(2026, 12, 10, 23, 0), calendar: T.cal), 0)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.date(2026, 12, 11, 0, 1), calendar: T.cal), -1)
        XCTAssertEqual(Freshness.urgency(daysLeft: 3), .ok)
        XCTAssertEqual(Freshness.urgency(daysLeft: 1), .ok)
        XCTAssertEqual(Freshness.urgency(daysLeft: 0), .today)
        XCTAssertEqual(Freshness.urgency(daysLeft: -1), .expired)
    }

    func testDaysLeftAcrossDSTChange() {
        // Europe switches to summer time on 28 Mar 2027 (same time zone, no travel).
        let eatBy = Freshness.eatBy(cookedDay: T.day(2027, 3, 26), shelfLifeDays: 5)
        XCTAssertEqual(eatBy, T.day(2027, 3, 30))
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.date(2027, 3, 27, 23, 30), calendar: T.cal), 3)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.date(2027, 3, 28, 3, 30), calendar: T.cal), 2)
    }

    func testCopenhagenToNewYorkKeepsCookAndEatByDay() throws {
        var ny = Calendar(identifier: .gregorian)
        ny.timeZone = TimeZone(identifier: "America/New_York")!
        // Adam picks 8 Dec in Copenhagen right after midnight; in New York that instant is still 7 Dec.
        let picked = T.date(2026, 12, 8, 0, 10)
        XCTAssertEqual(ny.component(.day, from: picked), 7)
        let draft = DishDraft(name: "Ryža", containerName: "Malá", tareGrams: 180, grossGrams: 800,
                              portionsTotal: 4, cookedDate: CivilDate(picked, calendar: T.cal), shelfLifeDays: 5)
        let input = try DishValidation.validate(draft, now: picked, calendar: T.cal).get()
        let d = DishState(input: input)
        XCTAssertEqual(d.cookedDate, T.day(2026, 12, 8))
        XCTAssertEqual(d.eatBy, T.day(2026, 12, 12))

        // Stored as yyyymmdd and read back on the phone, now set to New York.
        let stored = d.cookedDate.yyyymmdd
        XCTAssertEqual(stored, 20261208)
        XCTAssertEqual(CivilDate(yyyymmdd: stored), T.day(2026, 12, 8))
        // Noon on 8 Dec in New York: still 4 days left, eat by Saturday 12 Dec.
        let nyNoon = ny.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 12))!
        XCTAssertEqual(d.daysLeft(now: nyNoon, calendar: ny), 4)
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: 4, eatBy: d.eatBy), "zjesť do soboty")
        XCTAssertEqual(SKFormat.shortDate(d.eatBy), "12.\u{00A0}12.")
        // The date picker shows the same day in New York.
        XCTAssertEqual(CivilDate(d.cookedDate.date(in: ny), calendar: ny), T.day(2026, 12, 8))
        // Editing later in New York: 8 Dec is today there too, so it is not "in the future".
        XCTAssertNotNil(try? DishValidation.validate(draft, now: nyNoon, calendar: ny).get())
    }

    func testCivilDateArithmetic() {
        XCTAssertEqual(T.day(2026, 12, 30).adding(days: 3), T.day(2027, 1, 2))
        XCTAssertEqual(T.day(2028, 2, 28).adding(days: 1), T.day(2028, 2, 29))
        XCTAssertEqual(T.day(2026, 12, 8).days(to: T.day(2026, 12, 1)), -7)
        XCTAssertEqual(T.day(2026, 12, 8).weekday, 3) // Tuesday
        XCTAssertNil(CivilDate(yyyymmdd: 20270231))
        XCTAssertNil(CivilDate(yyyymmdd: 0))
        XCTAssertTrue(T.day(2026, 12, 8) < T.day(2027, 1, 1))
    }
}

final class PluralAndTextTests: XCTestCase {
    func testPluralCategories() {
        XCTAssertEqual(SlovakPlural.category(1), .one)
        for n in 2...4 { XCTAssertEqual(SlovakPlural.category(n), .few) }
        for n in [0, 5, 11, 12, 21, 22, 100] { XCTAssertEqual(SlovakPlural.category(n), .other) }
    }

    func testPortionsLeftPhrase() {
        XCTAssertEqual(SlovakText.portionsLeftPhrase(1), "ostáva 1 porcia")
        XCTAssertEqual(SlovakText.portionsLeftPhrase(3), "ostávajú 3 porcie")
        XCTAssertEqual(SlovakText.portionsLeftPhrase(5), "ostáva 5 porcií")
        XCTAssertEqual(SlovakText.portionsLeftPhrase(0), "ostáva 0 porcií")
    }

    func testCountsAndDays() {
        XCTAssertEqual(SlovakText.portionsCount(2), "2 porcie")
        XCTAssertEqual(SlovakText.daysCount(1), "1 deň")
        XCTAssertEqual(SlovakText.daysCount(2), "2 dni")
        XCTAssertEqual(SlovakText.daysCount(5), "5 dní")
        XCTAssertEqual(SlovakText.shelfLifeLabel(5), "Vydrží 5 dní")
        XCTAssertEqual(SlovakText.shelfLifeLabel(1), "Vydrží 1 deň")
        XCTAssertEqual(SlovakText.gramsSpoken(180), "180 gramov")
        XCTAssertEqual(SlovakText.gramsSpoken(3), "3 gramy")
    }

    func testHomeEatByTexts() {
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: 0, eatBy: T.day(2026, 12, 8)), "zjesť dnes")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: 1, eatBy: T.day(2026, 12, 9)), "zjesť zajtra")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: 2, eatBy: T.day(2026, 12, 10)), "zjesť do štvrtka")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: 6, eatBy: T.day(2026, 12, 14)), "zjesť do pondelka")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: 10, eatBy: T.day(2026, 12, 18)), "zjesť do 18.\u{00A0}12.")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: -1, eatBy: T.day(2026, 12, 7)), "po dátume 1 deň")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: -2, eatBy: T.day(2026, 12, 6)), "po dátume 2 dni")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: -5, eatBy: T.day(2026, 12, 3)), "po dátume 5 dní")
    }

    func testDetailEatBy() {
        let r = SlovakText.detailEatBy(daysLeft: 2, eatBy: T.day(2026, 12, 10))
        XCTAssertEqual(r.value, "štvrtka")
        XCTAssertEqual(r.subtitle, "10.\u{00A0}12. · ešte 2 dni")
        let e = SlovakText.detailEatBy(daysLeft: -1, eatBy: T.day(2026, 12, 10))
        XCTAssertEqual(e.value, "po dátume")
        XCTAssertEqual(e.subtitle, "od 11.\u{00A0}12.")
        XCTAssertEqual(SlovakText.detailEatBy(daysLeft: 0, eatBy: T.day(2026, 12, 8)).value, "dnes")
    }

    func testFormEatBy() {
        XCTAssertEqual(SlovakText.formEatBy(daysLeft: 5, eatBy: T.day(2026, 12, 13)),
                       "Zjesť do nedele 13.\u{00A0}12.")
    }

    func testBanner() {
        XCTAssertEqual(SlovakText.bannerText(portionsLeft: 2), "Porcia zapísaná · ostávajú 2")
        XCTAssertEqual(SlovakText.bannerText(portionsLeft: 1), "Porcia zapísaná · ostáva 1")
        XCTAssertEqual(SlovakText.bannerText(portionsLeft: 5), "Porcia zapísaná · ostáva 5")
        XCTAssertEqual(SlovakText.bannerText(portionsLeft: 0), "Posledná porcia zjedená")
        XCTAssertEqual(SlovakText.bannerAnnouncement(portionsLeft: 2), "Porcia zapísaná, ostávajú 2")
        XCTAssertEqual(SlovakText.archiveConfirmMessage(portionsLeft: 2), "Ostávajú ešte 2 porcie.")
    }

    func testAccessibilityLabel() {
        XCTAssertEqual(SlovakText.dishAccessibilityLabel(name: "Kuracie prsia", grams: 180, portionsLeft: 2, eatByText: "zjesť dnes"),
                       "Kuracie prsia, 180 gramov na porciu, ostávajú 2 porcie, zjesť dnes")
    }

    func testHistoryTimestamps() {
        let c = T.cal
        XCTAssertEqual(SlovakText.historyTimestamp(T.date(2026, 12, 8, 12, 40), now: T.today, calendar: c), "dnes 12:40")
        XCTAssertEqual(SlovakText.historyTimestamp(T.date(2026, 12, 7, 12, 30), now: T.today, calendar: c), "včera 12:30")
        XCTAssertEqual(SlovakText.historyTimestamp(T.date(2026, 12, 1, 18, 2), now: T.today, calendar: c), "ut 1.\u{00A0}12. · 18:02")
        XCTAssertEqual(SlovakText.historyDay(T.date(2026, 12, 5), now: T.today, calendar: c), "so 5.\u{00A0}12.")
        XCTAssertEqual(SlovakText.historyDay(T.day(2026, 12, 5), today: T.day(2026, 12, 8)), "so 5.\u{00A0}12.")
        XCTAssertEqual(SlovakText.historyDay(T.day(2026, 12, 7), today: T.day(2026, 12, 8)), "včera")
        XCTAssertEqual(SlovakText.recalcChange(old: 230, new: 220), "230 → 220\u{00A0}g")
        XCTAssertEqual(SlovakText.grossWithContainer(1340), "1\u{00A0}340\u{00A0}g s dózou")
    }

    func testFinishedSubtitle() {
        XCTAssertEqual(SlovakText.finishedSubtitle(archivedAt: T.date(2026, 12, 7, 19, 0), eaten: 4, now: T.today,
                                                   calendar: T.cal), "včera · zjedené 4 porcie")
        XCTAssertEqual(SlovakText.finishedSubtitle(archivedAt: T.date(2026, 12, 5, 19, 0), eaten: 1, now: T.today,
                                                   calendar: T.cal), "so 5.\u{00A0}12. · zjedené 1 porcia")
    }

    func testWeightBelowTareMessage() {
        XCTAssertEqual(DishInputError.weightNotAboveTare(tareGrams: 180).message,
                       "Váha je menšia ako dóza (180\u{00A0}g). Váž jedlo aj s dózou.")
    }
}
