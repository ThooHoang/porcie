import XCTest
@testable import PorcieCore

final class PortionMathTests: XCTestCase {
    func testSpecExample() {
        XCTAssertEqual(PortionMath.gramsPerPortion(grossGrams: 1340, tareGrams: 420, portions: 4), 230)
        XCTAssertEqual(PortionMath.exactGramsPerPortion(grossGrams: 1340, tareGrams: 420, portions: 4), 230.0)
    }

    func testRecalcSpecExample() {
        XCTAssertEqual(PortionMath.gramsPerPortion(grossGrams: 860, tareGrams: 420, portions: 2), 220)
    }

    func testRoundingHalfUpToWholeGrams() {
        XCTAssertEqual(PortionMath.roundedGrams(229.5), 230)
        XCTAssertEqual(PortionMath.roundedGrams(229.49), 229)
        XCTAssertEqual(PortionMath.roundedGrams(0.5), 1)
        // 1000 / 3 = 333.33 → 333; 1001 / 2 = 500.5 → 501
        XCTAssertEqual(PortionMath.gramsPerPortion(grossGrams: 1000, tareGrams: 0, portions: 3), 333)
        XCTAssertEqual(PortionMath.gramsPerPortion(grossGrams: 1001, tareGrams: 0, portions: 2), 501)
    }

    func testWeightEqualOrBelowTareIsInvalid() {
        XCTAssertNil(PortionMath.exactGramsPerPortion(grossGrams: 420, tareGrams: 420, portions: 4))
        XCTAssertNil(PortionMath.exactGramsPerPortion(grossGrams: 150, tareGrams: 180, portions: 4))
        XCTAssertNil(PortionMath.formula(grossGrams: 150, tareGrams: 180, portions: 4))
    }

    func testZeroOrNegativePortionsIsInvalid() {
        XCTAssertNil(PortionMath.exactGramsPerPortion(grossGrams: 1340, tareGrams: 420, portions: 0))
        XCTAssertNil(PortionMath.exactGramsPerPortion(grossGrams: 1340, tareGrams: 420, portions: -1))
    }

    func testFormulaString() {
        let nb = T.nb
        XCTAssertEqual(PortionMath.formula(grossGrams: 1340, tareGrams: 420, portions: 4),
                       "(1\(nb)340\(nb)g − 420\(nb)g dóza) ÷ 4 = 230\(nb)g / porcia")
    }

    func testFormulaShowsLessThanOneGramForPositivePortionThatRoundsToZero() {
        XCTAssertEqual(PortionMath.formula(grossGrams: 421, tareGrams: 420, portions: 3),
                       "(421\(T.nb)g − 420\(T.nb)g dóza) ÷ 3 = <1\(T.nb)g / porcia")
        XCTAssertEqual(PortionMath.gramsPerPortion(grossGrams: 421, tareGrams: 420, portions: 3), 0)
    }
}

final class FormatTests: XCTestCase {
    func testThousandsSeparatorIsNoBreakSpace() {
        XCTAssertEqual(SKFormat.number(0), "0")
        XCTAssertEqual(SKFormat.number(999), "999")
        XCTAssertEqual(SKFormat.number(1340), "1\u{00A0}340")
        XCTAssertEqual(SKFormat.number(20000), "20\u{00A0}000")
        XCTAssertEqual(SKFormat.number(1234567), "1\u{00A0}234\u{00A0}567")
    }

    func testMinusSign() {
        XCTAssertEqual(SKFormat.number(-5), "\u{2212}5")
    }

    func testGrams() {
        XCTAssertEqual(SKFormat.grams(230), "230\u{00A0}g")
        XCTAssertEqual(SKFormat.grams(0), "0\(T.nb)g")
    }

    func testPortionGrams() {
        XCTAssertEqual(SKFormat.portionGrams(0), "<1\(T.nb)g")
        XCTAssertEqual(SKFormat.portionGrams(1), "1\(T.nb)g")
        XCTAssertEqual(SKFormat.portionGrams(1340), "1\(T.nb)340\(T.nb)g")
        XCTAssertEqual(SlovakText.portionGramsSpoken(0), "menej ako 1 gram")
    }

    func testDatesAndTimes() {
        let d = T.date(2026, 12, 18, 8, 5)
        XCTAssertEqual(SKFormat.shortDate(d, calendar: T.cal), "18.\u{00A0}12.")
        XCTAssertEqual(SKFormat.time(d, calendar: T.cal), "08:05")
        XCTAssertEqual(SKFormat.time(T.date(2026, 12, 8, 18, 2), calendar: T.cal), "18:02")
    }

    func testWeekdays() {
        // 7 Dec 2026 is a Monday.
        let expected = ["pondelka", "utorka", "stredy", "štvrtka", "piatku", "soboty", "nedele"]
        let short = ["po", "ut", "st", "št", "pi", "so", "ne"]
        for i in 0..<7 {
            let d = T.date(2026, 12, 7 + i)
            XCTAssertEqual(SKFormat.weekdayGenitive(d, calendar: T.cal), expected[i])
            XCTAssertEqual(SKFormat.weekdayShort(d, calendar: T.cal), short[i])
        }
    }

    func testNumberInput() {
        XCTAssertEqual(NumberInput.value(""), nil)
        XCTAssertEqual(NumberInput.value("1 340"), 1340)
        XCTAssertEqual(NumberInput.value("12a3"), 123)
        XCTAssertEqual(NumberInput.sanitize("1234567"), "12345")
        XCTAssertEqual(NumberInput.value("0"), 0)
        XCTAssertEqual(NumberInput.value("1\u{00A0}340"), 1340)
        XCTAssertEqual(NumberInput.value("1\u{202F}340"), 1340)
    }

    func testSignedInputIsRejectedByParserAndSanitizer() {
        for signed in ["-420", "+420", " −1 340 ", "12-34", "＋420", "－420"] {
            XCTAssertNil(NumberInput.value(signed), signed)
            XCTAssertEqual(NumberInput.sanitize(signed), "", signed)
        }
    }

    func testImageSizing() {
        XCTAssertEqual(ImageSizing.fit(width: 4032, height: 3024).width, 1024)
        XCTAssertEqual(ImageSizing.fit(width: 4032, height: 3024).height, 768)
        XCTAssertEqual(ImageSizing.fit(width: 3024, height: 4032).height, 1024)
        XCTAssertEqual(ImageSizing.fit(width: 800, height: 600).width, 800) // never upscales
        XCTAssertEqual(ImageSizing.fit(width: 0, height: 600).width, 0)
    }
}
