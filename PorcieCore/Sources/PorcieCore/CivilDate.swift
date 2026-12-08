import Foundation

/// A Gregorian calendar day (year, month, day) with no time and no time zone.
///
/// The cook day and the eat-by day are civil dates: "cooked on 8 Dec" must stay 8 Dec
/// when the phone moves from Copenhagen to New York. Stored as `Int` `yyyymmdd`.
/// Only "today" depends on the device: `CivilDate(now, calendar: .current)`.
public struct CivilDate: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    /// Fixed calendar for day arithmetic: Gregorian in UTC has no DST and no time-zone shifts.
    private static let utc: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }()

    /// Normalises out-of-range values (e.g. 32 Dec → 1 Jan) like `Calendar` does.
    public init(year: Int, month: Int, day: Int) {
        let comps = DateComponents(year: year, month: month, day: day, hour: 12)
        if let d = Self.utc.date(from: comps) {
            let n = Self.utc.dateComponents([.year, .month, .day], from: d)
            self.year = n.year ?? year
            self.month = n.month ?? month
            self.day = n.day ?? day
        } else {
            self.year = year
            self.month = month
            self.day = day
        }
    }

    /// The local day of `date` in `calendar` (the device calendar for "today", the picker's day).
    public init(_ date: Date, calendar: Calendar) {
        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = calendar.timeZone
        let c = greg.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    /// `20261208` → 8 Dec 2026. `nil` for values that are not a real date.
    public init?(yyyymmdd: Int) {
        let y = yyyymmdd / 10_000, m = (yyyymmdd / 100) % 100, d = yyyymmdd % 100
        guard y >= 1, (1...12).contains(m), (1...31).contains(d) else { return nil }
        let c = CivilDate(year: y, month: m, day: d)
        guard c.year == y, c.month == m, c.day == d else { return nil } // e.g. 31 Feb
        self = c
    }

    public var yyyymmdd: Int { year * 10_000 + month * 100 + day }

    private var utcNoon: Date {
        Self.utc.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date(timeIntervalSince1970: 0)
    }

    public func adding(days: Int) -> CivilDate {
        let d = Self.utc.date(byAdding: .day, value: days, to: utcNoon) ?? utcNoon
        let c = Self.utc.dateComponents([.year, .month, .day], from: d)
        return CivilDate(year: c.year ?? year, month: c.month ?? month, day: c.day ?? day)
    }

    /// Whole days from `self` to `other` (negative when `other` is earlier).
    public func days(to other: CivilDate) -> Int {
        Self.utc.dateComponents([.day], from: utcNoon, to: other.utcNoon).day ?? 0
    }

    /// 1 = Sunday … 7 = Saturday (same numbering as `Calendar`).
    public var weekday: Int { Self.utc.component(.weekday, from: utcNoon) }

    /// Noon of this day in `calendar` (for `DatePicker`; noon is never skipped by a DST change).
    public func date(in calendar: Calendar) -> Date {
        var greg = Calendar(identifier: .gregorian)
        greg.timeZone = calendar.timeZone
        return greg.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? utcNoon
    }

    public static func < (a: CivilDate, b: CivilDate) -> Bool { a.yyyymmdd < b.yyyymmdd }

    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }
}
