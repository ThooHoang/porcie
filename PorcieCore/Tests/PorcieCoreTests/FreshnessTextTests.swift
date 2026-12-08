import XCTest
@testable import PorcieCore

final class FreshnessTests: XCTestCase {
    func testCookDayCountsAsDayOne() {
        // Override 1: cooked Tue 8 Dec, default 5 days → eat by Sat 12 Dec ("dnes + 4").
        let eatBy = Freshness.eatBy(cookedDate: T.date(2026, 12, 8, 19, 30), shelfLifeDays: 5, calendar: T.cal)
        XCTAssertEqual(eatBy, T.cal.startOfDay(for: T.date(2026, 12, 12)))
        XCTAssertEqual(Freshness.defaultShelfLifeDays, 5)
    }

    func testOneDayShelfLifeMeansEatToday() {
        let eatBy = Freshness.eatBy(cookedDate: T.today, shelfLifeDays: 1, calendar: T.cal)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.today, calendar: T.cal), 0)
    }

    func testRiceTwoDays() {
        let eatBy = Freshness.eatBy(cookedDate: T.today, shelfLifeDays: 2, calendar: T.cal)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.today, calendar: T.cal), 1)
    }

    func testShelfLifeRange() {
        XCTAssertEqual(Freshness.shelfLifeRange, 1...10)
    }

    func testDaysLeftAndUrgency() {
        let eatBy = T.date(2026, 12, 10, 0, 0)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.date(2026, 12, 8, 23, 59), calendar: T.cal), 2)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.date(2026, 12, 10, 23, 0), calendar: T.cal), 0)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.date(2026, 12, 11, 0, 1), calendar: T.cal), -1)
        XCTAssertEqual(Freshness.urgency(daysLeft: 3), .ok)
        XCTAssertEqual(Freshness.urgency(daysLeft: 1), .ok)
        XCTAssertEqual(Freshness.urgency(daysLeft: 0), .today)
        XCTAssertEqual(Freshness.urgency(daysLeft: -1), .expired)
    }

    func testDaysLeftAcrossDSTChange() {
        // Europe switches to summer time on 28 Mar 2027.
        let eatBy = T.date(2027, 3, 30, 0, 0)
        XCTAssertEqual(Freshness.daysLeft(eatBy: eatBy, now: T.date(2027, 3, 27, 23, 30), calendar: T.cal), 3)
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
        let c = T.cal
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: 0, eatBy: T.today, calendar: c), "zjesť dnes")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: 1, eatBy: T.date(2026, 12, 9), calendar: c), "zjesť zajtra")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: 2, eatBy: T.date(2026, 12, 10), calendar: c), "zjesť do štvrtka")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: 6, eatBy: T.date(2026, 12, 14), calendar: c), "zjesť do pondelka")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: 10, eatBy: T.date(2026, 12, 18), calendar: c), "zjesť do 18.\u{00A0}12.")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: -1, eatBy: T.date(2026, 12, 7), calendar: c), "po dátume 1 deň")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: -2, eatBy: T.date(2026, 12, 6), calendar: c), "po dátume 2 dni")
        XCTAssertEqual(SlovakText.homeEatBy(daysLeft: -5, eatBy: T.date(2026, 12, 3), calendar: c), "po dátume 5 dní")
    }

    func testDetailEatBy() {
        let c = T.cal
        let r = SlovakText.detailEatBy(daysLeft: 2, eatBy: T.date(2026, 12, 10), calendar: c)
        XCTAssertEqual(r.value, "štvrtka")
        XCTAssertEqual(r.subtitle, "10.\u{00A0}12. · ešte 2 dni")
        let e = SlovakText.detailEatBy(daysLeft: -1, eatBy: T.date(2026, 12, 10), calendar: c)
        XCTAssertEqual(e.value, "po dátume")
        XCTAssertEqual(e.subtitle, "od 11.\u{00A0}12.")
        XCTAssertEqual(SlovakText.detailEatBy(daysLeft: 0, eatBy: T.today, calendar: c).value, "dnes")
    }

    func testFormEatBy() {
        XCTAssertEqual(SlovakText.formEatBy(daysLeft: 5, eatBy: T.date(2026, 12, 13), calendar: T.cal),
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
        XCTAssertEqual(SlovakText.recalcChange(old: 230, new: 220), "230 → 220\u{00A0}g")
        XCTAssertEqual(SlovakText.grossWithContainer(1340), "1\u{00A0}340\u{00A0}g s dózou")
    }

    func testWeightBelowTareMessage() {
        XCTAssertEqual(DishInputError.weightNotAboveTare(tareGrams: 180).message,
                       "Váha je menšia ako dóza (180\u{00A0}g). Váž jedlo aj s dózou.")
    }
}
