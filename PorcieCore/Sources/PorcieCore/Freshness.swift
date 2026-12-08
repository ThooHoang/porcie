import Foundation

public enum Urgency: Equatable, Sendable {
    /// More than 0 days left: neutral styling.
    case ok
    /// Last OK day is today: orange + clock icon.
    case today
    /// Past the eat-by date: red + warning icon.
    case expired
}

public enum Freshness {
    public static let defaultShelfLifeDays = 5
    /// Stepper range (Adam, 2026-12-08: quick to adjust, 1–10).
    public static let shelfLifeRange = 1...10

    /// Last day it is OK to eat the dish.
    ///
    /// The cook day counts as day 1 (Adam's decision, overrides SPEC §3):
    /// `eatBy = startOfDay(cookedDate) + (shelfLifeDays − 1)` days.
    /// Cooked Tue 8 Dec with 5 days → Sat 12 Dec ("dnes + 4").
    public static func eatBy(cookedDate: Date, shelfLifeDays: Int, calendar: Calendar) -> Date {
        let start = calendar.startOfDay(for: cookedDate)
        let offset = max(1, shelfLifeDays) - 1
        return calendar.date(byAdding: .day, value: offset, to: start) ?? start
    }

    /// Calendar days from today to `eatBy` (0 = today, negative = past).
    public static func daysLeft(eatBy: Date, now: Date, calendar: Calendar) -> Int {
        let from = calendar.startOfDay(for: now)
        let to = calendar.startOfDay(for: eatBy)
        return calendar.dateComponents([.day], from: from, to: to).day ?? 0
    }

    public static func urgency(daysLeft: Int) -> Urgency {
        if daysLeft < 0 { return .expired }
        if daysLeft == 0 { return .today }
        return .ok
    }
}
