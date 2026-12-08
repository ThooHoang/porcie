import Foundation

/// All dynamic Slovak UI texts (SPEC §11) that depend on numbers or dates.
/// Static labels live directly in the views; everything with a plural or a date is built here
/// so it can be unit-tested.
public enum SlovakText {

    // MARK: Plurals

    /// `ostáva 1 porcia` · `ostávajú 3 porcie` · `ostáva 5 porcií`
    public static func portionsLeftPhrase(_ n: Int) -> String {
        SlovakPlural.pick(n, one: "ostáva 1 porcia", few: "ostávajú \(n) porcie", other: "ostáva \(n) porcií")
    }

    /// `1 porcia` · `2 porcie` · `5 porcií`
    public static func portionsCount(_ n: Int) -> String {
        SlovakPlural.pick(n, one: "1 porcia", few: "\(n) porcie", other: "\(n) porcií")
    }

    /// `1 deň` · `2 dni` · `5 dní`
    public static func daysCount(_ n: Int) -> String {
        SlovakPlural.pick(n, one: "1 deň", few: "\(n) dni", other: "\(n) dní")
    }

    /// `1 gram` · `2 gramy` · `5 gramov` (VoiceOver)
    public static func gramsSpoken(_ n: Int) -> String {
        SlovakPlural.pick(n, one: "1 gram", few: "\(n) gramy", other: "\(n) gramov")
    }

    public static func portionGramsSpoken(_ roundedGrams: Int) -> String {
        roundedGrams == 0 ? "menej ako 1 gram" : gramsSpoken(roundedGrams)
    }

    /// Stepper label: `Vydrží 1 deň` · `Vydrží 2 dni` · `Vydrží 5 dní`
    public static func shelfLifeLabel(_ days: Int) -> String {
        "Vydrží " + daysCount(days)
    }

    // MARK: Freshness texts

    /// Meta line on Prehľad (SPEC §3).
    public static func homeEatBy(daysLeft: Int, eatBy: CivilDate) -> String {
        switch daysLeft {
        case ..<0: return "po dátume " + daysCount(-daysLeft)
        case 0: return "zjesť dnes"
        case 1: return "zjesť zajtra"
        case 2...6: return "zjesť do " + SKFormat.weekdayGenitive(eatBy)
        default: return "zjesť do " + SKFormat.shortDate(eatBy)
        }
    }

    /// Detail "ZJESŤ DO" cell: big value + small subtitle.
    /// e.g. (`štvrtka`, `10. 12. · ešte 2 dni`), (`dnes`, `8. 12.`), (`po dátume`, `od 11. 12.`).
    public static func detailEatBy(daysLeft: Int, eatBy: CivilDate) -> (value: String, subtitle: String) {
        let date = SKFormat.shortDate(eatBy)
        switch daysLeft {
        case ..<0:
            return ("po dátume", "od " + SKFormat.shortDate(eatBy.adding(days: 1)))
        case 0:
            return ("dnes", date)
        case 1:
            return ("zajtra", date + " · ešte " + daysCount(1))
        case 2...6:
            return (SKFormat.weekdayGenitive(eatBy), date + " · ešte " + daysCount(daysLeft))
        default:
            return (date, "ešte " + daysCount(daysLeft))
        }
    }

    /// Footer under the shelf-life stepper: `Zjesť do nedele 13. 12.`
    public static func formEatBy(daysLeft: Int, eatBy: CivilDate) -> String {
        let date = SKFormat.shortDate(eatBy)
        switch daysLeft {
        case ..<0: return "Už po dátume (od " + SKFormat.shortDate(eatBy.adding(days: 1)) + ")"
        case 0: return "Zjesť dnes " + date
        case 1: return "Zjesť zajtra " + date
        default: return "Zjesť do " + SKFormat.weekdayGenitive(eatBy) + " " + date
        }
    }

    // MARK: Banner / dialogs

    /// Undo banner: `Porcia zapísaná · ostávajú 2`, `… · ostáva 1`, or `Posledná porcia zjedená`.
    public static func bannerText(portionsLeft: Int) -> String {
        if portionsLeft <= 0 { return "Posledná porcia zjedená" }
        let verb = SlovakPlural.pick(portionsLeft, one: "ostáva", few: "ostávajú", other: "ostáva")
        return "Porcia zapísaná · \(verb) \(portionsLeft)"
    }

    /// VoiceOver announcement: `Porcia zapísaná, ostávajú 2`.
    public static func bannerAnnouncement(portionsLeft: Int) -> String {
        if portionsLeft <= 0 { return "Posledná porcia zjedená" }
        let verb = SlovakPlural.pick(portionsLeft, one: "ostáva", few: "ostávajú", other: "ostáva")
        return "Porcia zapísaná, \(verb) \(portionsLeft)"
    }

    /// Archive confirmation: `Ostávajú ešte 2 porcie.`
    public static func archiveConfirmMessage(portionsLeft: Int) -> String {
        SlovakPlural.pick(portionsLeft,
                          one: "Ostáva ešte 1 porcia.",
                          few: "Ostávajú ešte \(portionsLeft) porcie.",
                          other: "Ostáva ešte \(portionsLeft) porcií.")
    }

    public static func deleteDishMessage(name: String) -> String {
        "Vymazať „\(name)“? Záznam zmizne aj z histórie."
    }

    public static func weightBelowTare(tareGrams: Int) -> String {
        "Váha je menšia ako dóza (\(SKFormat.grams(tareGrams))). Váž jedlo aj s dózou."
    }

    /// Edit form footer: what happens with portions already eaten.
    /// `Už zjedené: 2 porcie · po uložení ostávajú 2 porcie`
    public static func editPortionsNote(eaten: Int, leftAfterSave: Int) -> String {
        let after = leftAfterSave <= 0 ? "po uložení sa jedlo presunie do hotových" : "po uložení " + portionsLeftPhrase(leftAfterSave)
        return "Už zjedené: " + portionsCount(eaten) + " · " + after
    }

    /// Edit form footer when a recalculation exists.
    public static func editRecalcNote(grams: Int) -> String {
        "Porcia sa riadi posledným prepočtom (\(SKFormat.portionGrams(grams))). Zmena váhy ani porcií ju neprepíše, na to použi Prepočítať."
    }

    // MARK: Accessibility

    /// `Kuracie prsia, 180 gramov na porciu, ostávajú 2 porcie, zjesť dnes`
    public static func dishAccessibilityLabel(name: String, grams: Int, portionsLeft: Int, eatByText: String) -> String {
        "\(name), \(portionGramsSpoken(grams)) na porciu, \(portionsLeftPhrase(portionsLeft)), \(eatByText)"
    }

    // MARK: History

    /// `dnes 12:40` · `včera 12:30` · `ut 8. 12. · 18:02`
    public static func historyTimestamp(_ date: Date, now: Date, calendar: Calendar) -> String {
        let t = SKFormat.time(date, calendar: calendar)
        switch Freshness.daysLeft(eatBy: date, now: now, calendar: calendar) {
        case 0: return "dnes " + t
        case -1: return "včera " + t
        default: return historyDay(date, now: now, calendar: calendar) + " · " + t
        }
    }

    /// `dnes` · `včera` · `so 5. 12.`
    public static func historyDay(_ date: Date, now: Date, calendar: Calendar) -> String {
        switch Freshness.daysLeft(eatBy: date, now: now, calendar: calendar) {
        case 0: return "dnes"
        case -1: return "včera"
        default: return SKFormat.weekdayShort(date, calendar: calendar) + " " + SKFormat.shortDate(date, calendar: calendar)
        }
    }

    /// Cook day in history: `dnes` · `včera` · `so 5. 12.` (civil date, time-zone independent).
    public static func historyDay(_ day: CivilDate, today: CivilDate) -> String {
        switch today.days(to: day) {
        case 0: return "dnes"
        case -1: return "včera"
        default: return SKFormat.weekdayShort(day) + " " + SKFormat.shortDate(day)
        }
    }

    /// Row in the "Zjedené" list: `včera · zjedené 4 porcie`.
    public static func finishedSubtitle(archivedAt: Date, eaten: Int, now: Date, calendar: Calendar) -> String {
        historyDay(archivedAt, now: now, calendar: calendar) + " · zjedené " + portionsCount(eaten)
    }

    /// `230 → 220 g`
    public static func recalcChange(old: Int, new: Int) -> String {
        "\(SKFormat.portionNumber(old)) → \(SKFormat.portionGrams(new))"
    }

    /// `1 340 g s dózou`
    public static func grossWithContainer(_ grams: Int) -> String {
        SKFormat.grams(grams) + " s dózou"
    }
}
