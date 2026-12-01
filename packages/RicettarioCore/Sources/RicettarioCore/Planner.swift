import Foundation

public enum Meal: String, Codable, CaseIterable, Identifiable, Sendable {
    case breakfast, lunch, snack, dinner

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .breakfast: return "Colazione"
        case .lunch: return "Pranzo"
        case .snack: return "Spuntino"
        case .dinner: return "Cena"
        }
    }

    public var icon: String {
        switch self {
        case .breakfast: return "cup.and.saucer.fill"
        case .lunch: return "sun.max.fill"
        case .snack: return "carrot.fill"
        case .dinner: return "moon.stars.fill"
        }
    }
}

/// A recipe planned on a day, for a number of people.
public struct PlanEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    /// "yyyy-MM-dd" in the phone's calendar (no time zone surprises).
    public var day: String
    public var meal: Meal
    public var recipeID: UUID
    public var servings: Double
    /// Added to the shopping list already.
    public var inShopping: Bool

    public init(id: UUID = UUID(), day: String, meal: Meal, recipeID: UUID, servings: Double, inShopping: Bool = false) {
        self.id = id
        self.day = day
        self.meal = meal
        self.recipeID = recipeID
        self.servings = max(0.5, servings)
        self.inShopping = inShopping
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, default: UUID())
        day = c.value(.day, default: "")
        meal = c.value(.meal, default: .dinner)
        recipeID = try c.decode(UUID.self, forKey: .recipeID)
        servings = max(0.5, c.value(.servings, default: 2))
        inShopping = c.value(.inShopping, default: false)
    }
}

public enum PlanDay {
    static func calendar(_ tz: TimeZone) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = tz
        c.firstWeekday = 2 // Monday
        c.locale = Locale(identifier: "it_IT")
        return c
    }

    public static func key(_ date: Date, timeZone: TimeZone = .current) -> String {
        let c = calendar(timeZone).dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    /// Noon of the day (safe for formatting and adding days).
    public static func date(_ key: String, timeZone: TimeZone = .current) -> Date? {
        let p = key.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendar(timeZone).date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }

    /// Monday of the week containing `date`.
    public static func weekStart(_ date: Date, timeZone: TimeZone = .current) -> Date {
        let cal = calendar(timeZone)
        let noon = cal.date(bySettingHour: 12, minute: 0, second: 0, of: date) ?? date
        let weekday = cal.component(.weekday, from: noon) // 1 = Sunday
        let back = (weekday + 5) % 7
        return cal.date(byAdding: .day, value: -back, to: noon) ?? noon
    }

    /// The 7 day keys from Monday.
    public static func week(_ start: Date, timeZone: TimeZone = .current) -> [String] {
        let cal = calendar(timeZone)
        return (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: start) }.map { key($0, timeZone: timeZone) }
    }

    public static func adding(days: Int, to key: String, timeZone: TimeZone = .current) -> String {
        guard let d = date(key, timeZone: timeZone), let n = calendar(timeZone).date(byAdding: .day, value: days, to: d) else { return key }
        return Self.key(n, timeZone: timeZone)
    }
}

public enum Planner {
    static let mealOrder = Dictionary(uniqueKeysWithValues: Meal.allCases.enumerated().map { ($1, $0) })

    public static func entries(_ plan: [PlanEntry], day: String) -> [PlanEntry] {
        plan.filter { $0.day == day }.sorted { mealOrder[$0.meal]! < mealOrder[$1.meal]! }
    }

    /// Moves an entry to another day (drag and drop) keeping the meal.
    public static func move(_ id: UUID, to day: String, meal: Meal? = nil, in plan: [PlanEntry]) -> [PlanEntry] {
        plan.map { e in
            guard e.id == id else { return e }
            var m = e
            m.day = day
            if let meal { m.meal = meal }
            return m
        }
    }

    /// Adds the ingredients of the entries of `days` to the shopping list
    /// (scaled to their people, summed with what is already there). Entries
    /// already sent are skipped unless `again`.
    public static func shopping(_ plan: [PlanEntry], days: Set<String>, recipes: [UUID: Recipe], list: [ShoppingItem],
                                again: Bool = false, categories: (RecipeIngredient) -> IngredientCategory)
        -> (list: [ShoppingItem], plan: [PlanEntry], recipes: Int) {
        var out = list
        var newPlan = plan
        var count = 0
        for (i, e) in plan.enumerated() where days.contains(e.day) && (again || !e.inShopping) {
            guard let r = recipes[e.recipeID], !r.ingredients.isEmpty else { continue }
            var s = ScaleSession(recipe: r)
            s.setServings(e.servings)
            out = ShoppingList.add(s.ingredients, recipeTitle: r.displayTitle, to: out, categories: categories)
            newPlan[i].inShopping = true
            count += 1
        }
        return (out, newPlan, count)
    }

    /// Nutrition of one person for a day: sum of the per-person values of
    /// the planned recipes. `incomplete` when some recipe lacks data.
    public static func dayNutrition(_ entries: [PlanEntry], recipes: [UUID: Recipe],
                                    catalog: (RecipeIngredient) -> CatalogIngredient?) -> (perPerson: Nutrition, incomplete: Bool, counted: Int) {
        var total = Nutrition.zero
        var incomplete = false
        var counted = 0
        for e in entries {
            guard let r = recipes[e.recipeID] else { continue }
            var s = ScaleSession(recipe: r)
            s.setServings(e.servings)
            let n = NutritionCalculator.summary(s, catalog: catalog)
            if n.hasData {
                total = total + n.perServing
                counted += 1
            }
            if !n.isComplete || !n.hasData { incomplete = true }
        }
        return (total, incomplete, counted)
    }

    /// Drops entries of deleted recipes and those older than `keepFrom`.
    public static func pruned(_ plan: [PlanEntry], recipeIDs: Set<UUID>, keepFrom: String) -> [PlanEntry] {
        plan.filter { recipeIDs.contains($0.recipeID) && $0.day >= keepFrom }
    }
}
