import Foundation

public enum PortionMath {
    public static let maxGrossGrams = 20_000
    public static let portionsRange = 1...20

    /// `(gross − tare) / portions` as an exact value, or `nil` when the inputs make no sense
    /// (no portions, or the weight is not above the empty container).
    public static func exactGramsPerPortion(grossGrams: Int, tareGrams: Int, portions: Int) -> Double? {
        guard portions > 0, grossGrams > tareGrams, tareGrams >= 0 else { return nil }
        return Double(grossGrams - tareGrams) / Double(portions)
    }

    /// Whole grams, half rounds up (away from zero): 229.5 → 230, 229.49 → 229.
    public static func roundedGrams(_ exact: Double) -> Int {
        Int(exact.rounded(.toNearestOrAwayFromZero))
    }

    /// Rounded grams per portion, or `nil` when inputs are invalid.
    public static func gramsPerPortion(grossGrams: Int, tareGrams: Int, portions: Int) -> Int? {
        exactGramsPerPortion(grossGrams: grossGrams, tareGrams: tareGrams, portions: portions).map(roundedGrams)
    }

    /// Live formula: `(1 340 g − 420 g dóza) ÷ 4 = 230 g / porcia`. `nil` when inputs are invalid.
    public static func formula(grossGrams: Int, tareGrams: Int, portions: Int) -> String? {
        guard let g = gramsPerPortion(grossGrams: grossGrams, tareGrams: tareGrams, portions: portions) else {
            return nil
        }
        return "(\(SKFormat.grams(grossGrams)) − \(SKFormat.grams(tareGrams)) dóza) ÷ \(portions) = \(SKFormat.portionGrams(g)) / porcia"
    }
}
