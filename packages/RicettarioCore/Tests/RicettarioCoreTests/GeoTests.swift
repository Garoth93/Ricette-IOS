import XCTest
@testable import RicettarioCore

final class GeoTests: XCTestCase {
    func testTables() {
        XCTAssertGreaterThanOrEqual(Geo.countries.count, 195)
        XCTAssertEqual(Set(Geo.countries.map(\.code)).count, Geo.countries.count)
        XCTAssertEqual(Geo.regions.count, 20)
        for c in Geo.countries {
            XCTAssertEqual(c.code.count, 2, c.name)
            XCTAssertTrue((-90...90).contains(c.latitude) && (-180...180).contains(c.longitude), c.name)
        }
        for r in Geo.regions { // inside Italy's bounding box
            XCTAssertTrue((35...48).contains(r.latitude) && (6...19).contains(r.longitude), r.name)
        }
        XCTAssertEqual(Geo.country("it")?.flag, "🇮🇹")
        XCTAssertEqual(Geo.country("JP")?.name, "Giappone")
    }

    func testMatching() {
        XCTAssertEqual(Geo.country(matching: "Giappone")?.code, "JP")
        XCTAssertEqual(Geo.country(matching: "japan")?.code, "JP")
        XCTAssertEqual(Geo.country(matching: "messicana")?.code, "MX")
        XCTAssertEqual(Geo.country(matching: "Perù")?.code, "PE")
        XCTAssertEqual(Geo.country(matching: "fr")?.code, "FR")
        XCTAssertNil(Geo.country(matching: "Atlantide"))
        XCTAssertEqual(Geo.region(matching: "Emilia Romagna")?.id, "emilia-romagna")
        XCTAssertEqual(Geo.region(matching: "Valle d'Aosta")?.id, "valle-d-aosta")
        XCTAssertEqual(Geo.region(matching: "Alto Adige")?.id, "trentino-alto-adige")
        XCTAssertEqual(Geo.label(country: "IT", region: "sicilia"), "🇮🇹 Italia · Sicilia")
        XCTAssertEqual(Geo.label(country: "JP", region: "sicilia"), "🇯🇵 Giappone")
    }

    func testSanitizeAndSearch() {
        var r = Recipe(title: "Arancini TEST", ingredients: [RecipeIngredient(name: "Riso", amount: 100, unit: .g)])
        r.country = "it"
        r.region = "sicilia"
        let clean = RecipeOps.sanitized(r)
        XCTAssertEqual(clean.country, "IT")
        XCTAssertEqual(clean.region, "sicilia")
        var jp = r
        jp.country = "JP"
        XCTAssertNil(RecipeOps.sanitized(jp).region)
        var bad = r
        bad.country = "ZZ"
        XCTAssertNil(RecipeOps.sanitized(bad).country)
        XCTAssertEqual(RecipeQuery(text: "sicilia").apply([clean]).count, 1)
        XCTAssertEqual(RecipeQuery(text: "italia").apply([clean]).count, 1)
    }

    func testStats() {
        var a = Recipe(title: "A TEST")
        a.country = "IT"; a.region = "sicilia"
        a.logCooking(CookLog(date: Date(timeIntervalSince1970: 100), rating: 4))
        a.logCooking(CookLog(date: Date(timeIntervalSince1970: 200), rating: 2))
        var b = Recipe(title: "B TEST")
        b.country = "IT"; b.region = "lombardia"
        var c = Recipe(title: "C TEST")
        c.country = "JP"
        let d = Recipe(title: "Senza origine TEST")

        let countries = WorldStats.countries([a, b, c, d])
        XCTAssertEqual(countries.map(\.id), ["IT", "JP"])
        XCTAssertEqual(countries[0].recipes.count, 2)
        XCTAssertEqual(countries[0].timesCooked, 2)
        XCTAssertEqual(countries[0].averageRating, 3)
        XCTAssertEqual(countries[0].firstCooked, Date(timeIntervalSince1970: 100))
        XCTAssertFalse(countries[1].cooked)

        let regions = WorldStats.regions([a, b, c])
        XCTAssertEqual(Set(regions.map(\.name)), ["Sicilia", "Lombardia"])
        XCTAssertEqual(regions.first { $0.name == "Sicilia" }?.timesCooked, 2)

        let europe = WorldStats.continents([a, b, c]).first { $0.0 == .europe }!
        XCTAssertEqual(europe.cooked, 1)
        XCTAssertEqual(europe.saved, 1)
        XCTAssertGreaterThan(europe.total, 40)
        XCTAssertNil(a.duplicated().firstCookedAt)
    }

    func testImportOrigin() throws {
        let t = #"{"titolo":"Caponata TEST","stato":"Italia","regione":"Sicilia","passaggi":["Friggi."]}"#
        let r = try RecipeImport.parse(t, pool: Catalog.seed).recipe
        XCTAssertEqual(r.country, "IT")
        XCTAssertEqual(r.region, "sicilia")
        let j = try RecipeImport.parse(#"{"titolo":"Ramen TEST","paese":"Japan","passaggi":["Cuoci."]}"#, pool: Catalog.seed)
        XCTAssertEqual(j.recipe.country, "JP")
        let x = try RecipeImport.parse(#"{"titolo":"X TEST","stato":"Narnia","passaggi":["x"]}"#, pool: Catalog.seed)
        XCTAssertNil(x.recipe.country)
        XCTAssertTrue(x.warnings.contains { $0.contains("Narnia") })
    }
}
