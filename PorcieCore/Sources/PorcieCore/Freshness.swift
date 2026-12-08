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
    /// `eatBy = cookedDay + (shelfLifeDays − 1)` days.
    /// Cooked Tue 8 Dec with 5 days → Sat 12 Dec ("dnes + 4").
    /// Civil dates, so a time-zone change never moves the day.
    public static func eatBy(cookedDay: CivilDate, shelfLifeDays: Int) -> CivilDate {
        cookedDay.adding(days: max(1, shelfLifeDays) - 1)
    }

    /// Days from today to `eatBy` (0 = today, negative = past).
    public static func daysLeft(eatBy: CivilDate, today: CivilDate) -> Int {
        today.days(to: eatBy)
    }

    /// Days from the device's local "today" (`now` in `calendar`) to `eatBy`.
    public static func daysLeft(eatBy: CivilDate, now: Date, calendar: Calendar) -> Int {
        daysLeft(eatBy: eatBy, today: CivilDate(now, calendar: calendar))
    }

    /// Calendar days between two instants in `calendar` (used for history timestamps).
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
