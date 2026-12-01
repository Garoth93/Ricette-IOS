import Foundation

/// Energy and macronutrients (per 100 g in the pool, totals in a recipe).
public struct Nutrition: Codable, Equatable, Hashable, Sendable {
    public var kcal: Double
    public var protein: Double
    public var carbs: Double
    public var fat: Double

    public init(kcal: Double, protein: Double, carbs: Double, fat: Double) {
        self.kcal = kcal
        self.protein = protein
        self.carbs = carbs
        self.fat = fat
    }

    public static let zero = Nutrition(kcal: 0, protein: 0, carbs: 0, fat: 0)

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kcal = c.value(.kcal, default: 0)
        protein = c.value(.protein, default: 0)
        carbs = c.value(.carbs, default: 0)
        fat = c.value(.fat, default: 0)
    }

    public static func + (a: Nutrition, b: Nutrition) -> Nutrition {
        Nutrition(kcal: a.kcal + b.kcal, protein: a.protein + b.protein, carbs: a.carbs + b.carbs, fat: a.fat + b.fat)
    }

    public static func * (a: Nutrition, k: Double) -> Nutrition {
        Nutrition(kcal: a.kcal * k, protein: a.protein * k, carbs: a.carbs * k, fat: a.fat * k)
    }

    /// Share of the energy from each macro (4/4/9 kcal per g), 0…1.
    public var energySplit: (protein: Double, carbs: Double, fat: Double) {
        let p = protein * 4, c = carbs * 4, f = fat * 9
        let t = p + c + f
        guard t > 0 else { return (0, 0, 0) }
        return (p / t, c / t, f / t)
    }

    /// "520 kcal · P 32 g · C 60 g · G 15 g".
    public var shortText: String {
        "\(Fmt.number(kcal, digits: 0)) kcal · P \(Fmt.number(protein, digits: 0)) g · C \(Fmt.number(carbs, digits: 0)) g · G \(Fmt.number(fat, digits: 0)) g"
    }
}

/// Totals of a (scaled) recipe.
public struct NutritionSummary: Equatable, Sendable {
    public var total: Nutrition
    public var servings: Double
    /// Ingredients with an amount but no data (nutrition or weight).
    public var missing: [String]
    /// Ingredients counted in the total.
    public var counted: Int
    /// Total weight of the counted ingredients (raw), g.
    public var grams: Double

    public var perServing: Nutrition { servings > 0 ? total * (1 / servings) : total }
    /// Per 100 g of raw ingredients (only those counted); nil without weight.
    public var per100g: Nutrition? { grams > 0 ? total * (100 / grams) : nil }
    public var isComplete: Bool { missing.isEmpty }
    public var hasData: Bool { counted > 0 }
}

public enum NutritionCalculator {
    /// Grams of an amount (base units) of an ingredient, or nil when the
    /// weight is unknown (volume without density, pieces without weight).
    public static func grams(_ ing: RecipeIngredient, amount: Double, catalog: CatalogIngredient?) -> Double? {
        switch ing.kind {
        case .mass:
            return amount
        case .volume:
            guard let d = ing.density ?? catalog?.density, d > 0 else { return nil }
            return amount * d
        case .count:
            if ing.unit == .pinch { return amount * 0.4 }
            if let g = ing.unitGrams, g > 0 { return amount * g }
            if let c = catalog, c.unit == ing.unit, let g = c.unitGrams, g > 0 { return amount * g }
            return nil
        }
    }

    /// Nutrition of the session (scaled amounts; q.b. ignored).
    /// `catalog` gives the pool entry of an ingredient (by id or name).
    public static func summary(_ session: ScaleSession, catalog: (RecipeIngredient) -> CatalogIngredient?) -> NutritionSummary {
        var total = Nutrition.zero
        var missing: [String] = []
        var counted = 0
        var grams = 0.0
        for s in session.ingredients {
            guard let amount = s.amount, amount > 0 else { continue }
            let c = catalog(s.ingredient)
            guard let n = s.ingredient.nutrition ?? c?.nutrition,
                  let g = Self.grams(s.ingredient, amount: amount, catalog: c) else {
                missing.append(s.ingredient.name)
                continue
            }
            total = total + n * (g / 100)
            grams += g
            counted += 1
        }
        return NutritionSummary(total: total, servings: session.servings, missing: missing, counted: counted, grams: grams)
    }
}

extension Catalog {
    /// Pool entry for a recipe ingredient: by id, else by exact name.
    public static func entry(for ing: RecipeIngredient, in data: RicettarioData, pool: [CatalogIngredient]) -> CatalogIngredient? {
        if let id = ing.catalogID, let c = item(id, in: data) { return c }
        return existing(named: ing.name, in: pool)
    }

    /// Seed nutrition table by seed id.
    static let seedNutrition: [String: (Nutrition, Double?)] = {
        var out: [String: (Nutrition, Double?)] = [:]
        for raw in NutritionTable.lines.split(separator: "\n") {
            let f = raw.split(separator: "|", omittingEmptySubsequences: false).map { String($0).trimmingCharacters(in: .whitespaces) }
            guard f.count >= 5, let k = Double(f[1]), let p = Double(f[2]), let c = Double(f[3]), let fat = Double(f[4]) else { continue }
            let unit = f.count > 5 ? Double(f[5]) : nil
            out["seed." + slug(f[0])] = (Nutrition(kcal: k, protein: p, carbs: c, fat: fat), unit)
        }
        return out
    }()
}
