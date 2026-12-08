import Foundation

/// Remembers the last used shelf life per dish name (Adam, 2026-12-08: e.g. ryža → 2).
/// Names are matched case- and diacritics-insensitively with collapsed whitespace.
public struct ShelfLifeMemory: Equatable, Sendable {
    public private(set) var storage: [String: Int]

    public init(storage: [String: Int] = [:]) {
        self.storage = storage
    }

    public static func key(for name: String) -> String {
        let folded = name.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "sk_SK"))
        return folded.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// Remembered days for this name, or the default (5). Always inside the stepper range.
    public func days(for name: String) -> Int {
        let k = Self.key(for: name)
        guard !k.isEmpty, let d = storage[k] else { return Freshness.defaultShelfLifeDays }
        return min(max(d, Freshness.shelfLifeRange.lowerBound), Freshness.shelfLifeRange.upperBound)
    }

    public mutating func remember(_ days: Int, for name: String) {
        let k = Self.key(for: name)
        guard !k.isEmpty, Freshness.shelfLifeRange.contains(days) else { return }
        storage[k] = days
    }
}

/// One past use of a dish name (from active or archived dishes).
public struct NameUse: Equatable, Sendable {
    public var name: String
    public var date: Date
    /// Identifier of the container used that time (opaque to the core).
    public var containerKey: String?

    public init(name: String, date: Date, containerKey: String?) {
        self.name = name
        self.date = date
        self.containerKey = containerKey
    }
}

public enum RecentNames {
    /// Up to `limit` distinct names used in the last `windowDays` days, newest first.
    /// Each result is the newest use of that name, so its container can be preselected.
    public static func suggestions(from uses: [NameUse], now: Date, calendar: Calendar,
                                   limit: Int = 6, windowDays: Int = 60) -> [NameUse] {
        let cutoff = calendar.date(byAdding: .day, value: -windowDays, to: calendar.startOfDay(for: now)) ?? now
        var seen = Set<String>()
        var out: [NameUse] = []
        for use in uses.sorted(by: { $0.date > $1.date }) where use.date >= cutoff {
            let k = ShelfLifeMemory.key(for: use.name)
            guard !k.isEmpty, !seen.contains(k) else { continue }
            seen.insert(k)
            out.append(use)
            if out.count == limit { break }
        }
        return out
    }
}

public enum ImageSizing {
    /// Size that fits inside `maxSide` × `maxSide` keeping the aspect ratio. Never upscales.
    public static func fit(width: Int, height: Int, maxSide: Int = 1024) -> (width: Int, height: Int) {
        guard width > 0, height > 0, maxSide > 0 else { return (0, 0) }
        let longest = max(width, height)
        guard longest > maxSide else { return (width, height) }
        let scale = Double(maxSide) / Double(longest)
        let w = max(1, Int((Double(width) * scale).rounded()))
        let h = max(1, Int((Double(height) * scale).rounded()))
        return (w, h)
    }
}

/// Rejects signed input, then strips grouping and other nondigits and caps the length.
public enum NumberInput {
    public static func sanitize(_ text: String, maxDigits: Int = 5) -> String {
        let signs: Set<Character> = ["+", "-", "−", "＋", "－"]
        guard !text.contains(where: signs.contains) else { return "" }
        return String(text.filter(\.isASCIIDigit).prefix(maxDigits))
    }

    public static func value(_ text: String) -> Int? {
        let s = sanitize(text)
        return s.isEmpty ? nil : Int(s)
    }
}

extension Character {
    var isASCIIDigit: Bool { ("0"..."9").contains(self) }
}
