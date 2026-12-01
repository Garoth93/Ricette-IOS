import Foundation

/// Something at home (no quantities: "ce l'ho").
public struct PantryItem: Codable, Equatable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var catalogID: String?
    public var addedAt: Date

    public init(id: UUID = UUID(), name: String, catalogID: String? = nil, addedAt: Date = Date()) {
        self.id = id
        self.name = name
        self.catalogID = catalogID
        self.addedAt = addedAt
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, default: UUID())
        name = c.value(.name, default: "")
        catalogID = c.value(.catalogID, default: nil)
        addedAt = c.value(.addedAt, default: Date(timeIntervalSince1970: 0))
    }
}

public enum Pantry {
    /// Always considered at home.
    public static let staples: Set<String> = ["seed.acqua", "seed.acqua-frizzante", "seed.ghiaccio", "seed.sale-fino", "seed.sale-grosso", "seed.pepe-nero"]

    public static func contains(_ items: [PantryItem], name: String, catalogID: String?) -> Bool {
        let n = Search.normalize(name)
        return items.contains { ($0.catalogID != nil && $0.catalogID == catalogID) || Search.normalize($0.name) == n }
    }

    /// Adds an item if not already there.
    public static func adding(name: String, catalogID: String?, to items: [PantryItem], now: Date = Date()) -> [PantryItem] {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty, !contains(items, name: n, catalogID: catalogID) else { return items }
        return items + [PantryItem(name: n, catalogID: catalogID, addedAt: now)]
    }

    public static func removing(name: String, catalogID: String?, from items: [PantryItem]) -> [PantryItem] {
        let n = Search.normalize(name)
        return items.filter { !(($0.catalogID != nil && $0.catalogID == catalogID) || Search.normalize($0.name) == n) }
    }

    /// The ingredient is available (in the pantry, a staple, or "q.b.").
    public static func has(_ ing: RecipeIngredient, in items: [PantryItem]) -> Bool {
        if let id = ing.catalogID, staples.contains(id) { return true }
        return contains(items, name: ing.name, catalogID: ing.catalogID)
    }

    public struct Match: Equatable, Identifiable, Sendable {
        public var recipe: Recipe
        /// Required ingredients not at home (q.b. ones never required).
        public var missing: [RecipeIngredient]
        public var required: Int
        public var id: UUID { recipe.id }
        public var available: Int { required - missing.count }
        public var ratio: Double { required > 0 ? Double(available) / Double(required) : 0 }
        public var canCook: Bool { missing.isEmpty }

        /// "Puoi farla subito", "Manca solo latte intero", "Mancano uova e burro", "Mancano 4 ingredienti".
        public var summary: String {
            switch missing.count {
            case 0: return "Puoi farla subito"
            case 1: return "Manca solo \(StepRenderer.lowerFirst(missing[0].name))"
            case 2: return "Mancano \(StepRenderer.lowerFirst(missing[0].name)) e \(StepRenderer.lowerFirst(missing[1].name))"
            default: return "Mancano \(missing.count) ingredienti"
            }
        }
    }

    /// Recipes ordered by what can be cooked with the pantry: fewest missing
    /// first, then highest share available. Recipes without ingredients are
    /// left out.
    public static func rank(_ recipes: [Recipe], pantry: [PantryItem]) -> [Match] {
        recipes.compactMap { r -> Match? in
            let required = r.ingredients.filter { $0.amount != nil }
            guard !required.isEmpty else { return nil }
            return Match(recipe: r, missing: required.filter { !has($0, in: pantry) }, required: required.count)
        }
        .sorted {
            if $0.missing.count != $1.missing.count { return $0.missing.count < $1.missing.count }
            if $0.ratio != $1.ratio { return $0.ratio > $1.ratio }
            return $0.recipe.displayTitle.localizedCaseInsensitiveCompare($1.recipe.displayTitle) == .orderedAscending
        }
    }
}

/// Shopping list → Apple Reminders.
public enum ReminderExport {
    /// "Farina 00 — 500 g" for each item still to buy.
    public static func titles(_ items: [ShoppingItem], prefs: UnitPreferences) -> [String] {
        items.filter { !$0.checked }.map { item in
            if let q = ShoppingList.amountText(item, prefs: prefs) { return "\(item.name) — \(q)" }
            return item.name
        }
    }

    /// Titles not already in the list (same ingredient name, any quantity).
    public static func toAdd(_ titles: [String], existing: [String]) -> [String] {
        let have = Set(existing.map(key))
        var seen = Set<String>()
        return titles.filter { !have.contains(key($0)) && seen.insert(key($0)).inserted }
    }

    static func key(_ title: String) -> String {
        Search.normalize(title.components(separatedBy: " — ").first ?? title)
    }
}
