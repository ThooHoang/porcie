import Foundation
@testable import PorcieCore

enum T {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
        c.locale = Locale(identifier: "sk_SK")
        return c
    }()

    static func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    static func day(_ y: Int, _ m: Int, _ d: Int) -> CivilDate {
        CivilDate(year: y, month: m, day: d)
    }

    /// Tuesday 8 Dec 2026 = "today" in the mockup.
    static let today = date(2026, 12, 8, 12, 0)

    static let nb = "\u{00A0}"

    static func input(name: String = "Cestoviny bolognese", tare: Int = 420, gross: Int = 1340, portions: Int = 4,
                      cooked: CivilDate = day(2026, 12, 5), shelf: Int = 5) -> DishInput {
        DishInput(name: name, containerName: "Veľká sklenená", tareGrams: tare, grossGrams: gross,
                  portionsTotal: portions, cookedDate: cooked, shelfLifeDays: shelf)
    }
}
