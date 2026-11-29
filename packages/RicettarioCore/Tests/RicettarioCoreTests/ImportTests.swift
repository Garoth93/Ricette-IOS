import XCTest
@testable import RicettarioCore

final class ImportTests: XCTestCase {
    let pool = Catalog.seed

    let sample = """
    Ecco la ricetta convertita:
    ```json
    {
      "ricettario": "ricetta",
      "titolo": "Pancake TEST",
      "emoji": "🥞",
      "persone": 2,
      "preparazione_minuti": 10,
      "tag": ["colazione", "Colazione", "veloce"],
      "fonte": "https://example.com/pancake",
      "ingredienti": [
        { "nome": "Farina 00", "quantita": 200, "unita": "grammi" },
        { "nome": "Uova", "quantita": "2", "unita": "pz" },
        { "nome": "Latte intero", "quantita": "1 1/2", "unita": "tazze" },
        { "nome": "Burro", "quantita": 30, "unita": "g", "nota": "fuso" },
        { "nome": "Sale fino", "qb": true },
        { "nome": "Zucchero TEST", "quantita": "2-3", "unita": "cucchiai" },
        { "nome": "Burro di cacao TEST", "quantita": 1, "unita": "noce" }
      ],
      "passaggi": [
        { "testo": "Sbatti {Uova} con {1/2 farina}." },
        { "testo": "Unisci {latte intero}, {Burro} e {cannella}.", "timer_minuti": 5 },
        "Cuoci i pancake."
      ]
    }
    ```
    Buon appetito!
    """

    func testParseSample() throws {
        let res = try RecipeImport.parse(sample, pool: pool)
        let r = res.recipe
        XCTAssertEqual(r.title, "Pancake TEST")
        XCTAssertEqual(r.emoji, "🥞")
        XCTAssertEqual(r.servings, 2)
        XCTAssertEqual(r.prepMinutes, 10)
        XCTAssertEqual(r.tags, ["colazione", "veloce"])
        XCTAssertEqual(r.source, "https://example.com/pancake")
        XCTAssertEqual(r.ingredients.count, 7)

        let flour = r.ingredients[0]
        XCTAssertEqual(flour.catalogID, "seed.farina-00")
        XCTAssertEqual(flour.amount, 200)
        XCTAssertEqual(flour.density, 0.53)

        let eggs = r.ingredients[1]
        XCTAssertEqual(eggs.unit, .piece)
        XCTAssertEqual(eggs.amount, 2)
        XCTAssertTrue(eggs.wholeOnly)

        let milk = r.ingredients[2]
        XCTAssertEqual(milk.unit, .cup)
        XCTAssertEqual(milk.amount ?? 0, 360, accuracy: 1e-9)

        XCTAssertEqual(r.ingredients[3].note, "fuso")
        let salt = r.ingredients[4]
        XCTAssertNil(salt.amount)
        XCTAssertFalse(salt.scales)
        XCTAssertEqual(r.ingredients[5].amount, 30)
        XCTAssertEqual(r.ingredients[6].unit, .piece)
        XCTAssertEqual(r.ingredients[6].note, "noce")

        XCTAssertEqual(r.steps.count, 3)
        XCTAssertEqual(StepText.parse(r.steps[0].text), [
            .text("Sbatti "), .ingredient(id: eggs.id, fraction: 1), .text(" con "), .ingredient(id: flour.id, fraction: 0.5), .text(".")
        ])
        XCTAssertEqual(r.steps[1].timerSeconds, 300)
        XCTAssertTrue(r.steps[1].text.hasSuffix(" e cannella."), r.steps[1].text)
        XCTAssertEqual(r.steps[2].text, "Cuoci i pancake.")

        XCTAssertTrue(res.warnings.contains { $0.contains("cannella") }, "\(res.warnings)")
        XCTAssertTrue(res.warnings.contains { $0.contains("noce") }, "\(res.warnings)")
        XCTAssertTrue(res.warnings.contains { $0.contains("intervallo") }, "\(res.warnings)")

        // Scaling works on the imported recipe and its references.
        var s = ScaleSession(recipe: r)
        s.setServings(4)
        XCTAssertEqual(StepRenderer.plain(r.steps[0].text, session: s, prefs: UnitPreferences()), "Sbatti 4 uova con 200 g di farina 00.")
    }

    func testEnglishKeysWrappedAndPlainJSON() throws {
        let json = #"{"recipe":{"title":"Soup TEST","servings":"3","ingredients":[{"name":"Carota","quantity":2}],"steps":["Taglia {carote}."]}}"#
        let r = try RecipeImport.parse(json, pool: pool).recipe
        XCTAssertEqual(r.title, "Soup TEST")
        XCTAssertEqual(r.servings, 3)
        XCTAssertEqual(r.ingredients.first?.unit, .piece)
        XCTAssertEqual(StepText.references(r.steps[0].text), [r.ingredients[0].id])
    }

    func testOnlyStepsOrOnlyIngredients() throws {
        XCTAssertEqual(try RecipeImport.parse(#"{"titolo":"A TEST","passaggi":["Fai."]}"#, pool: pool).recipe.steps.count, 1)
        XCTAssertEqual(try RecipeImport.parse(#"{"titolo":"B TEST","ingredienti":[{"nome":"Acqua","quantita":1,"unita":"l"}]}"#, pool: pool)
            .recipe.ingredients.first?.amount, 1000)
    }

    func testErrors() {
        XCTAssertThrowsError(try RecipeImport.parse("ciao", pool: pool)) { XCTAssertEqual($0 as? RecipeImport.ImportError, .noJSON) }
        XCTAssertThrowsError(try RecipeImport.parse("{\"titolo\": \"x\",", pool: pool)) { XCTAssertEqual($0 as? RecipeImport.ImportError, .noJSON) }
        XCTAssertThrowsError(try RecipeImport.parse("{\"titolo\": \"x\", }}", pool: pool)) { XCTAssertEqual($0 as? RecipeImport.ImportError, .invalidJSON) }
        XCTAssertThrowsError(try RecipeImport.parse(#"{"titolo":"Vuota"}"#, pool: pool)) { XCTAssertEqual($0 as? RecipeImport.ImportError, .notARecipe) }
    }

    func testTypographicQuotes() throws {
        let t = "{\u{201C}titolo\u{201D}: \u{201C}Q TEST\u{201D}, \u{201C}passaggi\u{201D}: [\u{201C}Mescola.\u{201D}]}"
        XCTAssertEqual(try RecipeImport.parse(t, pool: pool).recipe.title, "Q TEST")
    }

    func testUnitAliases() {
        XCTAssertEqual(RecipeImport.unitAlias("Grammi"), .g)
        XCTAssertEqual(RecipeImport.unitAlias("g."), .g)
        XCTAssertEqual(RecipeImport.unitAlias("cucchiai"), .tbsp)
        XCTAssertEqual(RecipeImport.unitAlias("cucchiaino"), .tsp)
        XCTAssertEqual(RecipeImport.unitAlias("cups"), .cup)
        XCTAssertEqual(RecipeImport.unitAlias("spicchi"), .clove)
        XCTAssertEqual(RecipeImport.unitAlias("bustina"), .pack)
        XCTAssertNil(RecipeImport.unitAlias("noce"))
    }

    func testNumbers() {
        XCTAssertEqual(RecipeImport.number("1,5"), 1.5)
        XCTAssertEqual(RecipeImport.number("½"), 0.5)
        XCTAssertEqual(RecipeImport.number("2-3"), 2)
        XCTAssertEqual(RecipeImport.number("200 g"), 200)
        XCTAssertEqual(RecipeImport.number(3), 3)
        XCTAssertNil(RecipeImport.number("tanta"))
    }

    func testPromptExampleImports() throws {
        // The example inside the prompt must import cleanly.
        let res = try RecipeImport.parse(RecipeImport.aiPrompt, pool: pool)
        XCTAssertEqual(res.recipe.ingredients.count, 5)
        XCTAssertEqual(res.recipe.steps.count, 3)
        XCTAssertTrue(res.warnings.isEmpty, "\(res.warnings)")
        XCTAssertEqual(StepText.references(res.recipe.steps[1].text).count, 3)
    }
}
