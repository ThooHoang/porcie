import Foundation

/// Fields of the Nové jedlo / Upraviť jedlo form, in tap order.
public enum DishField: Hashable, Sendable, CaseIterable {
    case name, container, weight, portions, cookedDate, shelfLife
}

public enum DishInputError: Error, Equatable, Sendable {
    case nameEmpty
    case nameTooLong
    case containerMissing
    case weightMissing
    case weightTooHigh
    case weightNotAboveTare(tareGrams: Int)
    case portionsTooFew
    case portionsTooMany
    case cookedInFuture
    case shelfLifeOutOfRange

    /// Inline error text (SPEC §5/§11). A few texts the spec did not name are marked "new".
    public var message: String {
        switch self {
        case .nameEmpty: return "Zadaj názov jedla."
        case .nameTooLong: return "Najviac \(DishValidation.nameMaxLength) znakov." // new
        case .containerMissing: return "Vyber dózu."
        case .weightMissing: return "Zadaj váhu jedla aj s dózou." // new
        case .weightTooHigh: return "Najviac \(SKFormat.grams(PortionMath.maxGrossGrams))." // new
        case .weightNotAboveTare(let tare): return SlovakText.weightBelowTare(tareGrams: tare)
        case .portionsTooFew: return "Zadaj aspoň 1 porciu."
        case .portionsTooMany: return "Najviac \(PortionMath.portionsRange.upperBound) porcií."
        case .cookedInFuture: return "Dátum uvarenia nemôže byť v budúcnosti." // new
        case .shelfLifeOutOfRange: return "Trvanlivosť je 1 až \(Freshness.shelfLifeRange.upperBound) dní." // new
        }
    }
}

/// Raw form values; numbers are optional because the text fields can be empty.
public struct DishDraft: Equatable, Sendable {
    public var name: String
    public var containerName: String?
    public var tareGrams: Int?
    public var grossGrams: Int?
    public var portionsTotal: Int?
    /// The day picked in the form (a civil date, see `CivilDate`).
    public var cookedDate: CivilDate
    public var shelfLifeDays: Int

    public init(name: String = "", containerName: String? = nil, tareGrams: Int? = nil, grossGrams: Int? = nil,
                portionsTotal: Int? = nil, cookedDate: CivilDate, shelfLifeDays: Int = Freshness.defaultShelfLifeDays) {
        self.name = name
        self.containerName = containerName
        self.tareGrams = tareGrams
        self.grossGrams = grossGrams
        self.portionsTotal = portionsTotal
        self.cookedDate = cookedDate
        self.shelfLifeDays = shelfLifeDays
    }
}

/// Validated values ready to be stored.
public struct DishInput: Equatable, Sendable {
    public var name: String
    public var containerName: String
    public var tareGrams: Int
    public var grossGrams: Int
    public var portionsTotal: Int
    public var cookedDate: CivilDate
    public var shelfLifeDays: Int

    public init(name: String, containerName: String, tareGrams: Int, grossGrams: Int, portionsTotal: Int,
                cookedDate: CivilDate, shelfLifeDays: Int) {
        self.name = name
        self.containerName = containerName
        self.tareGrams = tareGrams
        self.grossGrams = grossGrams
        self.portionsTotal = portionsTotal
        self.cookedDate = cookedDate
        self.shelfLifeDays = shelfLifeDays
    }
}

public enum DishValidation {
    public static let nameMaxLength = 40

    public static func trimmed(_ s: String) -> String {
        s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// All errors of a draft, keyed by field. Empty dictionary = valid.
    public static func errors(_ d: DishDraft, now: Date, calendar: Calendar) -> [DishField: DishInputError] {
        var e: [DishField: DishInputError] = [:]
        let name = trimmed(d.name)
        if name.isEmpty { e[.name] = .nameEmpty } else if name.count > nameMaxLength { e[.name] = .nameTooLong }

        if d.containerName == nil || d.tareGrams == nil { e[.container] = .containerMissing }

        if let gross = d.grossGrams, gross > 0 {
            if gross > PortionMath.maxGrossGrams {
                e[.weight] = .weightTooHigh
            } else if let tare = d.tareGrams, gross <= tare {
                e[.weight] = .weightNotAboveTare(tareGrams: tare)
            }
        } else {
            e[.weight] = .weightMissing
        }

        if let p = d.portionsTotal, p >= PortionMath.portionsRange.lowerBound {
            if p > PortionMath.portionsRange.upperBound { e[.portions] = .portionsTooMany }
        } else {
            e[.portions] = .portionsTooFew
        }

        if d.cookedDate > CivilDate(now, calendar: calendar) { e[.cookedDate] = .cookedInFuture }
        if !Freshness.shelfLifeRange.contains(d.shelfLifeDays) { e[.shelfLife] = .shelfLifeOutOfRange }
        return e
    }

    /// Validated input, or the first error in tap order.
    public static func validate(_ d: DishDraft, now: Date, calendar: Calendar) -> Result<DishInput, DishInputError> {
        let e = errors(d, now: now, calendar: calendar)
        for field in DishField.allCases {
            if let err = e[field] { return .failure(err) }
        }
        guard let container = d.containerName, let tare = d.tareGrams, let gross = d.grossGrams,
              let portions = d.portionsTotal else {
            return .failure(.containerMissing)
        }
        return .success(DishInput(name: trimmed(d.name), containerName: container, tareGrams: tare,
                                  grossGrams: gross, portionsTotal: portions,
                                  cookedDate: d.cookedDate,
                                  shelfLifeDays: d.shelfLifeDays))
    }
}

/// Container (Dóza) form validation (SPEC §9).
public enum ContainerValidation {
    public static let nameMaxLength = 30
    public static let tareRange = 1...5_000

    public enum Failure: Error, Equatable, Sendable {
        case nameEmpty, nameTooLong, tareOutOfRange

        public var message: String {
            switch self {
            case .nameEmpty: return "Zadaj názov dózy."
            case .nameTooLong: return "Najviac \(ContainerValidation.nameMaxLength) znakov."
            case .tareOutOfRange: return "Zadaj váhu v gramoch (1–5\u{00A0}000 g)."
            }
        }
    }

    public static func nameError(_ name: String) -> Failure? {
        let t = DishValidation.trimmed(name)
        if t.isEmpty { return .nameEmpty }
        if t.count > nameMaxLength { return .nameTooLong }
        return nil
    }

    public static func tareError(_ tare: Int?) -> Failure? {
        guard let tare, tareRange.contains(tare) else { return .tareOutOfRange }
        return nil
    }
}
