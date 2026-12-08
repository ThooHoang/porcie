import Foundation

/// Slovak plural categories (CLDR, integers only): one = 1, few = 2–4, other = 0 and 5+.
public enum PluralCategory: Equatable, Sendable {
    case one, few, other
}

public enum SlovakPlural {
    public static func category(_ n: Int) -> PluralCategory {
        let a = n.magnitude
        if a == 1 { return .one }
        if (2...4).contains(a) { return .few }
        return .other
    }

    public static func pick(_ n: Int, one: String, few: String, other: String) -> String {
        switch category(n) {
        case .one: return one
        case .few: return few
        case .other: return other
        }
    }
}

/// Number, weight and date formatting with Slovak conventions, implemented by hand so the
/// output is identical on every OS version and locale setting (and easy to test).
public enum SKFormat {
    /// No-break space (thousands separator and the space before units).
    public static let nbsp = "\u{00A0}"
    /// Real minus sign.
    public static let minus = "\u{2212}"

    /// `1340` → `1 340` (no-break space), `-5` → `−5`.
    public static func number(_ n: Int) -> String {
        let digits = String(n.magnitude)
        var out = ""
        let count = digits.count
        for (i, ch) in digits.enumerated() {
            if i > 0 && (count - i) % 3 == 0 { out += nbsp }
            out.append(ch)
        }
        return n < 0 ? minus + out : out
    }

    /// `230` → `230 g`.
    public static func grams(_ n: Int) -> String {
        number(n) + nbsp + "g"
    }

    /// Use only for positive portion weights already rounded to whole grams.
    public static func portionNumber(_ roundedGrams: Int) -> String {
        roundedGrams == 0 ? "<1" : number(roundedGrams)
    }

    public static func portionGrams(_ roundedGrams: Int) -> String {
        portionNumber(roundedGrams) + nbsp + "g"
    }

    /// `18. 12.` (day and month, no year).
    public static func shortDate(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.day, .month], from: date)
        return "\(c.day ?? 0)." + nbsp + "\(c.month ?? 0)."
    }

    /// `18. 12.` for a civil date (same in every time zone).
    public static func shortDate(_ day: CivilDate) -> String {
        "\(day.day)." + nbsp + "\(day.month)."
    }

    /// `12:40` (24 h).
    public static func time(_ date: Date, calendar: Calendar) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        let h = c.hour ?? 0
        let m = c.minute ?? 0
        return (h < 10 ? "0\(h)" : "\(h)") + ":" + (m < 10 ? "0\(m)" : "\(m)")
    }

    /// Weekday in genitive, used after "do": pondelka … nedele.
    public static func weekdayGenitive(_ date: Date, calendar: Calendar) -> String {
        // Calendar weekday: 1 = Sunday … 7 = Saturday.
        let names = ["nedele", "pondelka", "utorka", "stredy", "štvrtka", "piatku", "soboty"]
        let w = calendar.component(.weekday, from: date)
        return names[(w - 1 + 7) % 7]
    }

    public static func weekdayGenitive(_ day: CivilDate) -> String {
        let names = ["nedele", "pondelka", "utorka", "stredy", "štvrtka", "piatku", "soboty"]
        return names[(day.weekday - 1 + 7) % 7]
    }

    /// Short weekday for history rows: po, ut, st, št, pi, so, ne.
    public static func weekdayShort(_ date: Date, calendar: Calendar) -> String {
        let names = ["ne", "po", "ut", "st", "št", "pi", "so"]
        let w = calendar.component(.weekday, from: date)
        return names[(w - 1 + 7) % 7]
    }

    public static func weekdayShort(_ day: CivilDate) -> String {
        let names = ["ne", "po", "ut", "st", "št", "pi", "so"]
        return names[(day.weekday - 1 + 7) % 7]
    }
}
