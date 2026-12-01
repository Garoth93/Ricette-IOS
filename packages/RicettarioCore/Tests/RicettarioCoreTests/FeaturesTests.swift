import XCTest
@testable import RicettarioCore

final class NutritionTests: XCTestCase {
    func testEverySeedHasNutrition() {
        let missing = Catalog.seed.filter { $0.nutrition == nil }.map(\.name)
        XCTAssertEqual(missing, [], "Senza valori: \(missing)")
        // Counted ingredients with a weight per unit.
        XCTAssertEqual(Catalog.seed.first { $0.id == "seed.uova" }?.unitGrams, 55)
        XCTAssertEqual(Catalog.seed.first { $0.id == "seed.aglio" }?.unitGrams, 5)
        // Table lines must all match a seed (no typos in names).
        let ids = Set(Catalog.seed.map(\.id))
        XCTAssertEqual(Set(Catalog.seedNutrition.keys).subtracting(ids), [])
    }

    func testRecipeNutrition() {
        let pool = Catalog.seed
        let r = Recipe(title: "Frittata TEST", servings: 2, ingredients: [
            RecipeIngredient(catalogID: "seed.uova", name: "Uova", amount: 4, unit: .piece, wholeOnly: true),
            RecipeIngredient(catalogID: "seed.parmigiano-reggiano", name: "Parmigiano Reggiano", amount: 30, unit: .g),
            RecipeIngredient(catalogID: "seed.latte-intero", name: "Latte intero", amount: 100, unit: .ml, density: 1.03),
            RecipeIngredient(catalogID: "seed.sale-fino", name: "Sale fino", amount: nil, unit: .g),
            RecipeIngredient(name: "Erbe misteriose TEST", amount: 10, unit: .g)
        ])
        let lookup: (RecipeIngredient) -> CatalogIngredient? = { ing in ing.catalogID.flatMap { id in pool.first { $0.id == id } } }
        var s = ScaleSession(recipe: r)
        let n = NutritionCalculator.summary(s, catalog: lookup)
        // 220 g eggs × 1.30 + 30 g × 3.95 + 103 g × 0.64
        XCTAssertEqual(n.total.kcal, 220 * 1.30 + 30 * 3.95 + 103 * 0.64, accuracy: 0.01)
        XCTAssertEqual(n.total.protein, 220 * 0.125 + 30 * 0.33 + 103 * 0.033, accuracy: 0.01)
        XCTAssertEqual(n.perServing.kcal, n.total.kcal / 2, accuracy: 0.01)
        XCTAssertEqual(n.missing, ["Erbe misteriose TEST"])
        // Per 100 g of raw ingredients: total / (220 + 30 + 103 g) × 100.
        XCTAssertEqual(n.grams, 353, accuracy: 0.01)
        XCTAssertEqual(n.per100g?.kcal ?? 0, n.total.kcal / 353 * 100, accuracy: 0.01)
        XCTAssertNil(NutritionSummary(total: .zero, servings: 1, missing: [], counted: 0, grams: 0).per100g)
        XCTAssertEqual(n.counted, 3)

        // Scaling: same per-person values (eggs stay whole), double total.
        s.setServings(4)
        let doubled = NutritionCalculator.summary(s, catalog: lookup)
        XCTAssertEqual(doubled.total.kcal, n.total.kcal * 2, accuracy: 0.01)
        XCTAssertEqual(doubled.perServing.kcal, n.perServing.kcal, accuracy: 0.01)

        // Per-ingredient override wins over the pool.
        var r2 = r
        r2.ingredients[1].nutrition = Nutrition(kcal: 100, protein: 0, carbs: 0, fat: 0)
        let o = NutritionCalculator.summary(ScaleSession(recipe: r2), catalog: lookup)
        XCTAssertEqual(o.total.kcal, 220 * 1.30 + 30 * 1.0 + 103 * 0.64, accuracy: 0.01)
    }

    func testGrams() {
        let cup = RecipeIngredient(name: "x", amount: 240, unit: .cup)
        XCTAssertNil(NutritionCalculator.grams(cup, amount: 240, catalog: nil))
        XCTAssertEqual(NutritionCalculator.grams(cup, amount: 240, catalog: CatalogIngredient(id: "u", name: "x", category: .other, density: 0.5)), 120)
        let clove = RecipeIngredient(name: "Aglio", amount: 2, unit: .piece)
        // Different counted unit than the pool (piece vs clove): unknown.
        XCTAssertNil(NutritionCalculator.grams(clove, amount: 2, catalog: Catalog.seed.first { $0.id == "seed.aglio" }))
        XCTAssertEqual(NutritionCalculator.grams(RecipeIngredient(name: "s", amount: 2, unit: .pinch), amount: 2, catalog: nil), 0.8)
    }

    func testSeedOverrideKeepsNutrition() throws {
        var d = RicettarioData()
        // An override saved by an older version (no nutrition).
        let json = #"{"id":"seed.burro","name":"Burro","category":"dairy","unit":"g","density":0.9}"#
        d.seedOverrides["seed.burro"] = try JSONDecoder().decode(CatalogIngredient.self, from: Data(json.utf8))
        XCTAssertEqual(Catalog.item("seed.burro", in: d)?.nutrition?.kcal, 750)
        XCTAssertEqual(Catalog.item("seed.burro", in: d)?.density, 0.9)
        XCTAssertEqual(Catalog.pool(d).first { $0.id == "seed.burro" }?.nutrition?.fat, 83)
    }
}

final class PlannerTests: XCTestCase {
    let tz = TimeZone(identifier: "Europe/Rome")!

    func testDays() {
        // Wednesday 2026-12-02 → week from Monday 2026-11-30.
        let wed = PlanDay.date("2026-12-02", timeZone: tz)!
        let week = PlanDay.week(PlanDay.weekStart(wed, timeZone: tz), timeZone: tz)
        XCTAssertEqual(week.first, "2026-11-30")
        XCTAssertEqual(week.last, "2026-12-06")
        XCTAssertEqual(PlanDay.weekStart(PlanDay.date("2026-11-30", timeZone: tz)!, timeZone: tz), PlanDay.date("2026-11-30", timeZone: tz))
        XCTAssertEqual(PlanDay.adding(days: 1, to: "2026-12-31", timeZone: tz), "2027-01-01")
        // Sunday belongs to the week that started on Monday.
        XCTAssertEqual(PlanDay.key(PlanDay.weekStart(PlanDay.date("2026-12-06", timeZone: tz)!, timeZone: tz), timeZone: tz), "2026-11-30")
    }

    func testShoppingAndMove() {
        let r = Synthetic.recipe(servings: 4)
        let plan = [
            PlanEntry(day: "2026-11-30", meal: .dinner, recipeID: r.id, servings: 2),
            PlanEntry(day: "2026-12-01", meal: .lunch, recipeID: r.id, servings: 4),
            PlanEntry(day: "2026-12-09", meal: .lunch, recipeID: r.id, servings: 4)
        ]
        let res = Planner.shopping(plan, days: ["2026-11-30", "2026-12-01"], recipes: [r.id: r], list: [], categories: { _ in .other })
        XCTAssertEqual(res.recipes, 2)
        XCTAssertEqual(res.list.first { $0.name == "Farina 00" }?.amount ?? 0, 450, accuracy: 1e-9)
        XCTAssertEqual(res.list.first { $0.name == "Uova" }?.amount, 6)
        XCTAssertEqual(res.plan.filter(\.inShopping).count, 2)
        // Already sent: not added twice.
        let again = Planner.shopping(res.plan, days: ["2026-11-30"], recipes: [r.id: r], list: res.list, categories: { _ in .other })
        XCTAssertEqual(again.recipes, 0)

        let moved = Planner.move(plan[0].id, to: "2026-12-03", in: plan)
        XCTAssertEqual(Planner.entries(moved, day: "2026-12-03").map(\.meal), [.dinner])
        XCTAssertEqual(Planner.pruned(plan, recipeIDs: [r.id], keepFrom: "2026-12-01").count, 2)
        XCTAssertEqual(Planner.pruned(plan, recipeIDs: [], keepFrom: "2000-01-01").count, 0)
    }

    func testDayNutritionAndDelete() {
        let pool = Catalog.seed
        let r = Recipe(title: "Pasta TEST", servings: 1, ingredients: [RecipeIngredient(catalogID: "seed.spaghetti", name: "Spaghetti", amount: 100, unit: .g)])
        let entries = [PlanEntry(day: "2026-12-01", meal: .lunch, recipeID: r.id, servings: 3),
                       PlanEntry(day: "2026-12-01", meal: .dinner, recipeID: r.id, servings: 1)]
        let n = Planner.dayNutrition(entries, recipes: [r.id: r], catalog: { i in pool.first { $0.id == i.catalogID } })
        XCTAssertEqual(n.perPerson.kcal, 710, accuracy: 0.01)
        XCTAssertFalse(n.incomplete)

        var d = RicettarioData(recipes: [r])
        d.plan = entries
        d.delete(recipe: r.id)
        XCTAssertTrue(d.plan.isEmpty)
    }
}

final class PantryTests: XCTestCase {
    func testRanking() {
        let a = Recipe(title: "A TEST", ingredients: [
            RecipeIngredient(catalogID: "seed.uova", name: "Uova", amount: 2, unit: .piece),
            RecipeIngredient(catalogID: "seed.sale-fino", name: "Sale fino", amount: 1, unit: .g),
            RecipeIngredient(name: "Pepe", amount: nil, unit: .g)
        ])
        let b = Recipe(title: "B TEST", ingredients: [
            RecipeIngredient(catalogID: "seed.uova", name: "Uova", amount: 2, unit: .piece),
            RecipeIngredient(catalogID: "seed.latte-intero", name: "Latte intero", amount: 100, unit: .ml)
        ])
        let c = Recipe(title: "C TEST", ingredients: [
            RecipeIngredient(name: "Burro", amount: 10, unit: .g),
            RecipeIngredient(name: "Latte intero", amount: 10, unit: .ml),
            RecipeIngredient(name: "Farina 00", amount: 10, unit: .g)
        ])
        let empty = Recipe(title: "Solo passaggi TEST", steps: [RecipeStep(text: "x")])
        var pantry = Pantry.adding(name: "uova", catalogID: "seed.uova", to: [])
        pantry = Pantry.adding(name: "Uova", catalogID: nil, to: pantry)
        XCTAssertEqual(pantry.count, 1)
        pantry = Pantry.adding(name: "burro", catalogID: nil, to: pantry)

        let ranked = Pantry.rank([c, b, a, empty], pantry: pantry)
        XCTAssertEqual(ranked.map(\.recipe.title), ["A TEST", "B TEST", "C TEST"])
        XCTAssertTrue(ranked[0].canCook)
        XCTAssertEqual(ranked[0].summary, "Puoi farla subito")
        XCTAssertEqual(ranked[1].summary, "Manca solo latte intero")
        XCTAssertEqual(ranked[2].summary, "Mancano latte intero e farina 00")

        XCTAssertEqual(Pantry.removing(name: "Burro", catalogID: nil, from: pantry).count, 1)
    }

    func testCookLog() {
        var r = Synthetic.recipe()
        r.logCooking(CookLog(date: Date(timeIntervalSince1970: 10), rating: 4, note: "meno sale"))
        r.logCooking(CookLog(date: Date(timeIntervalSince1970: 20)))
        r.logCooking(CookLog(date: Date(timeIntervalSince1970: 30), rating: 9))
        XCTAssertEqual(r.timesCooked, 3)
        XCTAssertEqual(r.lastCookedAt, Date(timeIntervalSince1970: 30))
        XCTAssertEqual(r.logs.count, 2)
        XCTAssertEqual(r.logs.last?.rating, 5)
        XCTAssertEqual(r.lastNote?.rating, 5)
        XCTAssertEqual(r.averageRating, 4.5)
        XCTAssertTrue(r.duplicated().logs.isEmpty)
        XCTAssertTrue(RecipeShareFile(recipe: r, data: RicettarioData(), photos: [:]).recipe.logs.isEmpty)
    }

    func testReminders() {
        let items = [ShoppingItem(name: "Farina 00", amount: 500, unit: .g),
                     ShoppingItem(name: "Limoni", amount: 2, unit: .piece),
                     ShoppingItem(name: "Sale", checked: true)]
        let titles = ReminderExport.titles(items, prefs: UnitPreferences())
        XCTAssertEqual(titles, ["Farina 00 — 500 g", "Limoni — 2"])
        XCTAssertEqual(ReminderExport.toAdd(titles, existing: ["farina 00 — 1 kg"]), ["Limoni — 2"])
    }

    func testOldDataDecodes() throws {
        let json = #"{"recipes":[{"title":"Vecchia TEST"}],"settings":{}}"#
        let d = try JSONFileStore<RicettarioData>.decoder.decode(RicettarioData.self, from: Data(json.utf8))
        XCTAssertEqual(d.plan, [])
        XCTAssertEqual(d.pantry, [])
        XCTAssertEqual(d.recipes[0].logs, [])
        XCTAssertTrue(d.settings.pantryFromShopping)
        XCTAssertTrue(d.settings.showNutrition)
    }
}
