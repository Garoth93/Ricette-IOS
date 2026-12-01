import Foundation

/// Simple import format for one recipe, meant to be written by a generic
/// AI (from a screenshot, a photo, a text or a link) or by hand:
///
/// ```json
/// {
///   "ricettario": "ricetta",
///   "titolo": "Pancake",
///   "persone": 4,
///   "ingredienti": [ { "nome": "Farina 00", "quantita": 200, "unita": "g" },
///                    { "nome": "Sale fino", "qb": true } ],
///   "passaggi": [ { "testo": "Mescola {1/2 Farina 00} con…", "timer_minuti": 5 } ]
/// }
/// ```
///
/// Parsing is tolerant: code fences and text around the JSON, English keys,
/// quantities as strings ("1/2", "1,5", "2-3"), unit aliases ("grammi",
/// "cucchiai", "cup"). Ingredient names are matched with the pool (density,
/// whole units, "non scala"); step references `{Nome}` / `{1/2 Nome}` become
/// real tokens, also when the AI writes a shorter name ("{farina}").
public enum RecipeImport {
    public static let marker = "ricetta"

    public enum ImportError: Error, Equatable, LocalizedError {
        case noJSON
        case invalidJSON
        case notARecipe

        public var errorDescription: String? {
            switch self {
            case .noJSON: return "Nel testo non c'è un JSON: incolla la risposta dell'IA così com'è, con le parentesi graffe."
            case .invalidJSON: return "Il JSON non è valido (forse è incompleto): chiedi all'IA di rigenerarlo completo."
            case .notARecipe: return "Il JSON non contiene una ricetta (manca il titolo o non ci sono né ingredienti né passaggi)."
            }
        }
    }

    public struct Result: Equatable, Sendable {
        public var recipe: Recipe
        /// Things the user should check (unknown units, unresolved references…).
        public var warnings: [String]
    }

    // MARK: Parsing

    /// Text pasted by the user (or file content) → recipe ready for the editor.
    public static func parse(_ text: String, pool: [CatalogIngredient], cupML: Double = UnitPreferences.defaultCupML,
                             now: Date = Date()) throws -> Result {
        guard let json = extractJSON(text) else { throw ImportError.noJSON }
        guard let obj = try? JSONSerialization.jsonObject(with: Data(json.utf8)) else { throw ImportError.invalidJSON }
        let dict: [String: Any]
        if let d = obj as? [String: Any] {
            // Wrapped: { "ricetta": { … } }.
            dict = (d["ricetta"] as? [String: Any]) ?? (d["recipe"] as? [String: Any]) ?? d
        } else if let arr = obj as? [[String: Any]], let first = arr.first {
            dict = first
        } else {
            throw ImportError.notARecipe
        }
        return try build(dict, pool: pool, cupML: cupML, now: now)
    }

    /// The JSON object in a text: inside ``` fences or from the first `{`
    /// to the matching last `}`. Typographic quotes are straightened.
    public static func extractJSON(_ text: String) -> String? {
        var s = text
        if let fence = s.range(of: "```") {
            let after = s[fence.upperBound...]
            if let end = after.range(of: "```") {
                var inner = String(after[after.startIndex..<end.lowerBound])
                if let nl = inner.firstIndex(of: "\n"), !inner[inner.startIndex..<nl].contains("{") {
                    inner = String(inner[inner.index(after: nl)...]) // drop "json" language tag
                }
                s = inner
            }
        }
        guard let start = s.firstIndex(where: { $0 == "{" || $0 == "[" }),
              let end = s.lastIndex(where: { $0 == "}" || $0 == "]" }), start < end else { return nil }
        let out = String(s[start...end])
            .replacingOccurrences(of: "\u{201C}", with: "\"")
            .replacingOccurrences(of: "\u{201D}", with: "\"")
            .replacingOccurrences(of: "\u{00A0}", with: " ")
        return out
    }

    static func build(_ d: [String: Any], pool: [CatalogIngredient], cupML: Double, now: Date) throws -> Result {
        var warnings: [String] = []
        let title = string(d, "titolo", "title", "nome", "name") ?? ""
        let rawIngredients = array(d, "ingredienti", "ingredients")
        let rawSteps = array(d, "passaggi", "procedimento", "steps", "istruzioni", "instructions")
        guard !title.trimmingCharacters(in: .whitespaces).isEmpty || !rawIngredients.isEmpty || !rawSteps.isEmpty else {
            throw ImportError.notARecipe
        }
        guard !rawIngredients.isEmpty || !rawSteps.isEmpty else { throw ImportError.notARecipe }

        var r = Recipe(title: title.trimmingCharacters(in: .whitespacesAndNewlines), createdAt: now, updatedAt: now)
        if let e = string(d, "emoji"), !e.isEmpty, e.count <= 2 { r.emoji = e }
        if let p = number(d["persone"] ?? d["porzioni"] ?? d["servings"] ?? d["dosi"]), p >= 1 { r.servings = max(1, Int(p.rounded())) }
        r.prepMinutes = number(d["preparazione_minuti"] ?? d["prep_minuti"] ?? d["prepMinutes"]).map { Int($0.rounded()) }.flatMap { $0 > 0 ? $0 : nil }
        r.cookMinutes = number(d["cottura_minuti"] ?? d["cookMinutes"]).map { Int($0.rounded()) }.flatMap { $0 > 0 ? $0 : nil }
        r.tags = Tags.clean(stringArray(d["tag"] ?? d["tags"]))
        r.notes = string(d, "note", "notes") ?? ""
        r.source = string(d, "fonte", "source", "link", "url") ?? ""
        if let s = string(d, "stato", "paese", "nazione", "country", "origine"), !s.isEmpty {
            if let c = Geo.country(matching: s) { r.country = c.code } else { warnings.append("Stato «\(s)» non riconosciuto.") }
        }
        if let s = string(d, "regione", "region"), !s.isEmpty {
            if let reg = Geo.region(matching: s) {
                r.region = reg.id
                if r.country == nil { r.country = "IT" }
            } else if r.country == "IT" {
                warnings.append("Regione «\(s)» non riconosciuta.")
            }
        }

        // Ingredients.
        for (i, raw) in rawIngredients.enumerated() {
            if let name = raw as? String {
                // Plain string: "200 g farina" is kept as name only.
                let n = name.trimmingCharacters(in: .whitespaces)
                if !n.isEmpty {
                    r.ingredients.append(ingredient(name: n, amount: nil, unitText: nil, toTaste: true, extra: [:], pool: pool, cupML: cupML, warnings: &warnings))
                    warnings.append("«\(n)»: quantità da controllare.")
                }
                continue
            }
            guard let o = raw as? [String: Any], let name = string(o, "nome", "name", "ingrediente")?.trimmingCharacters(in: .whitespaces), !name.isEmpty else {
                warnings.append("Ingrediente \(i + 1) senza nome: saltato.")
                continue
            }
            let qtyRaw = o["quantita"] ?? o["quantità"] ?? o["quantity"] ?? o["qta"] ?? o["amount"]
            let qtyString = (qtyRaw as? String)?.trimmingCharacters(in: .whitespaces).lowercased()
            let toTaste = bool(o["qb"] ?? o["q.b."]) ?? false || qtyString.map { ["q.b.", "qb", "q.b", "quanto basta", "a piacere", "to taste"].contains($0) } ?? false
            var amount: Double?
            if !toTaste {
                amount = number(qtyRaw)
                if amount == nil, qtyRaw != nil, !(qtyRaw is NSNull) {
                    warnings.append("«\(name)»: quantità «\(qtyString ?? "?")» non capita, messa a q.b.")
                } else if qtyString?.contains("-") == true || qtyString?.contains(" o ") == true {
                    warnings.append("«\(name)»: era un intervallo (\(qtyString!)), uso il primo valore.")
                }
            }
            let ing = ingredient(name: name, amount: amount, unitText: string(o, "unita", "unità", "unit", "um"),
                                 toTaste: toTaste || amount == nil, extra: o, pool: pool, cupML: cupML, warnings: &warnings)
            r.ingredients.append(ing)
        }

        // Steps.
        for raw in rawSteps {
            var text: String?
            var timer: Int?
            if let s = raw as? String {
                text = s
            } else if let o = raw as? [String: Any] {
                text = string(o, "testo", "text", "descrizione", "passaggio")
                if let m = number(o["timer_minuti"] ?? o["minuti"] ?? o["timerMinutes"]), m > 0 { timer = Int((m * 60).rounded()) }
                if let sec = number(o["timer_secondi"] ?? o["secondi"] ?? o["timerSeconds"]), sec > 0 { timer = Int(sec.rounded()) }
            }
            let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty || timer != nil else { continue }
            let (stored, unresolved) = resolveReferences(t, ingredients: r.ingredients)
            for u in unresolved { warnings.append("Passaggio \(r.steps.count + 1): «\(u)» non è tra gli ingredienti, lasciato come testo.") }
            r.steps.append(RecipeStep(text: stored, timerSeconds: timer))
        }

        if r.title.isEmpty {
            r.title = "Ricetta importata"
            warnings.append("Manca il titolo.")
        }
        var seen = Set<String>()
        return Result(recipe: RecipeOps.sanitized(r), warnings: warnings.filter { seen.insert($0).inserted })
    }

    static func ingredient(name: String, amount: Double?, unitText: String?, toTaste: Bool, extra: [String: Any],
                           pool: [CatalogIngredient], cupML: Double, warnings: inout [String]) -> RecipeIngredient {
        let match = Catalog.existing(named: name, in: pool)
        var unit = match?.unit ?? .g
        var note = string(extra, "nota", "note") ?? ""
        if let u = unitText?.trimmingCharacters(in: .whitespaces), !u.isEmpty {
            if let parsed = unitAlias(u) {
                unit = parsed
            } else {
                unit = .piece
                note = note.isEmpty ? u : "\(u), \(note)"
                if !toTaste { warnings.append("«\(name)»: unità «\(u)» non riconosciuta, messa come pezzi con nota.") }
            }
        } else if amount != nil, match == nil {
            unit = .piece
        }
        var ing = RecipeIngredient(catalogID: match?.id, name: match?.name ?? name,
                                   amount: toTaste ? nil : amount.map { UnitConverter.toBase($0, unit: unit, cupML: cupML) },
                                   unit: unit, scales: match?.scales ?? true, wholeOnly: match?.wholeOnly ?? false,
                                   density: match?.density, note: note)
        if let ns = bool(extra["non_scala"] ?? extra["nonScala"]) { ing.scales = !ns }
        if let w = bool(extra["solo_interi"] ?? extra["soloInteri"]) { ing.wholeOnly = w }
        if let d = number(extra["densita"] ?? extra["densità"]), d > 0 { ing.density = d }
        if ing.kind != .count { ing.wholeOnly = false }
        return ing
    }

    /// `{Nome}` / `{1/2 Nome}` → stored tokens. Names not matching exactly
    /// are matched by a unique ingredient whose name contains them (or that
    /// they contain): "{farina}" → "Farina 00". Unmatched braces are removed.
    static func resolveReferences(_ text: String, ingredients: [RecipeIngredient]) -> (String, [String]) {
        let names = StepText.editorNames(ingredients)
        var unresolved: [String] = []
        var out = ""
        var rest = Substring(text)
        while let o = rest.firstIndex(of: "{") {
            out += rest[rest.startIndex..<o]
            let after = rest[rest.index(after: o)...]
            guard let c = after.firstIndex(of: "}") else {
                out += rest[o...]
                rest = ""
                break
            }
            let inner = String(after[after.startIndex..<c]).trimmingCharacters(in: .whitespaces)
            var fraction: String?
            var name = inner
            let parts = inner.split(separator: " ", maxSplits: 1).map(String.init)
            if parts.count == 2, Fraction.parse(parts[0]) != nil { fraction = parts[0]; name = parts[1] }
            if let id = match(name, in: ingredients), let display = names[id] {
                out += "{" + (fraction.map { "\($0) " } ?? "") + display + "}"
            } else {
                unresolved.append(inner)
                out += inner
            }
            rest = after[after.index(after: c)...]
        }
        out += rest
        return (StepText.stored(out, ingredients: ingredients), unresolved)
    }

    static func match(_ name: String, in ingredients: [RecipeIngredient]) -> UUID? {
        let q = Search.normalize(name)
        guard !q.isEmpty else { return nil }
        if let exact = ingredients.first(where: { Search.normalize($0.name) == q }) { return exact.id }
        let contains = ingredients.filter { Search.normalize($0.name).contains(q) }
        if contains.count == 1 { return contains[0].id }
        let contained = ingredients.filter { q.contains(Search.normalize($0.name)) }
        if contained.count == 1 { return contained[0].id }
        // Singular/plural: "uovo" ↔ "uova", "patata" ↔ "patate".
        let stem = String(q.dropLast())
        let stems = ingredients.filter { Search.normalize($0.name).dropLast() == stem && stem.count >= 3 }
        return stems.count == 1 ? stems[0].id : nil
    }

    // MARK: Units

    static let aliases: [String: CookUnit] = {
        var m: [String: CookUnit] = [:]
        func add(_ u: CookUnit, _ names: String...) { for n in names { m[n] = u } }
        add(.g, "g", "gr", "grammo", "grammi", "gram", "grams")
        add(.kg, "kg", "chilo", "chili", "chilogrammo", "chilogrammi", "kilo")
        add(.mg, "mg", "milligrammi")
        add(.ml, "ml", "millilitro", "millilitri", "cc")
        add(.cl, "cl", "centilitro", "centilitri")
        add(.dl, "dl", "decilitro", "decilitri")
        add(.l, "l", "lt", "litro", "litri", "liter", "liters", "litre")
        add(.tsp, "tsp", "cucchiaino", "cucchiaini", "teaspoon", "teaspoons", "cucchiaino raso", "cucchiaini rasi")
        add(.tbsp, "tbsp", "cucchiaio", "cucchiai", "tablespoon", "tablespoons", "cucchiaio raso", "cucchiai rasi")
        add(.cup, "tazza", "tazze", "cup", "cups", "tazzina", "tazzine")
        add(.floz, "fl oz", "floz", "oncia liquida", "once liquide")
        add(.oz, "oz", "oncia", "once", "ounce", "ounces")
        add(.lb, "lb", "lbs", "libbra", "libbre", "pound", "pounds")
        add(.piece, "pz", "pz.", "pezzo", "pezzi", "n", "n.", "unita", "unità", "piece", "pieces", "intero", "interi", "piccolo", "piccoli", "medio", "medi", "grande", "grandi")
        add(.clove, "spicchio", "spicchi", "clove", "cloves")
        add(.slice, "fetta", "fette", "slice", "slices")
        add(.leaf, "foglia", "foglie", "foglio", "fogli", "leaf", "leaves")
        add(.sprig, "rametto", "rametti", "ciuffo", "ciuffi", "sprig", "sprigs")
        add(.pinch, "pizzico", "pizzichi", "pinch", "presa", "prese")
        add(.can, "lattina", "lattine", "scatola", "scatole", "barattolo", "barattoli", "can", "cans")
        add(.pack, "confezione", "confezioni", "bustina", "bustine", "busta", "buste", "pacco", "pacchi", "vasetto", "vasetti", "panetto", "panetti", "cubetto", "cubetti", "pack")
        add(.bunch, "mazzetto", "mazzetti", "mazzo", "mazzi", "bunch")
        add(.glass, "bicchiere", "bicchieri", "glass")
        return m
    }()

    /// "grammi" → .g, "Cucchiai" → .tbsp, "g." → .g; nil when unknown.
    public static func unitAlias(_ raw: String) -> CookUnit? {
        let s = Search.normalize(raw)
        if let u = CookUnit(rawValue: s) { return u }
        if let u = aliases[s] { return u }
        let trimmed = s.trimmingCharacters(in: CharacterSet(charactersIn: ". "))
        return aliases[trimmed] ?? CookUnit(rawValue: trimmed)
    }

    // MARK: JSON helpers

    static func string(_ d: [String: Any], _ keys: String...) -> String? {
        for k in keys {
            if let s = d[k] as? String { return s }
            if let n = d[k] as? NSNumber { return n.stringValue }
        }
        return nil
    }

    static func array(_ d: [String: Any], _ keys: String...) -> [Any] {
        for k in keys { if let a = d[k] as? [Any] { return a } }
        return []
    }

    static func stringArray(_ v: Any?) -> [String] {
        if let a = v as? [String] { return a }
        if let s = v as? String { return Tags.parse(s) }
        return []
    }

    static func bool(_ v: Any?) -> Bool? {
        if let b = v as? Bool { return b }
        if let s = v as? String { return ["true", "si", "sì", "yes", "1"].contains(s.lowercased()) }
        return nil
    }

    /// 200, "200", "1,5", "1/2", "1 1/2", "½", "2-3" (first value), "200 g" (number only).
    static func number(_ v: Any?) -> Double? {
        if let n = v as? NSNumber, !(v is Bool) { return n.doubleValue }
        if let d = v as? Double { return d }
        if let i = v as? Int { return Double(i) }
        guard let raw = (v as? String)?.trimmingCharacters(in: .whitespaces), !raw.isEmpty else { return nil }
        if let d = Fmt.parseAmount(raw) { return d }
        let first = raw.split(whereSeparator: { $0 == "-" || $0 == "–" }).first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? raw
        if let d = Fmt.parseAmount(first) { return d }
        let o = first.components(separatedBy: " o ").first ?? first
        if let d = Fmt.parseAmount(o) { return d }
        // Leading number followed by text: "200 g".
        let num = o.prefix { $0.isNumber || $0 == "," || $0 == "." || $0 == "/" }
        return num.isEmpty ? nil : Fmt.parseAmount(String(num))
    }

    // MARK: Prompt for the AI

    /// Ready-to-copy prompt for a generic AI (ChatGPT, Claude, Gemini…).
    public static let aiPrompt = """
    Converti la ricetta che ti allego (screenshot, foto, testo o link) nel formato di importazione dell'app «Ricettario».

    Rispondi SOLO con un blocco di codice JSON valido, senza commenti e senza altro testo, con questa struttura:

    ```json
    {
      "ricettario": "ricetta",
      "titolo": "Nome della ricetta",
      "emoji": "🍝",
      "persone": 4,
      "preparazione_minuti": 15,
      "cottura_minuti": 30,
      "tag": ["primi", "veloce"],
      "fonte": "link o libro da cui viene la ricetta",
      "stato": "Italia",
      "regione": "Emilia-Romagna",
      "note": "consigli, varianti, conservazione",
      "ingredienti": [
        { "nome": "Farina 00", "quantita": 250, "unita": "g" },
        { "nome": "Uova", "quantita": 3, "unita": "pz", "solo_interi": true },
        { "nome": "Latte intero", "quantita": 1.5, "unita": "tazze" },
        { "nome": "Burro", "quantita": 50, "unita": "g", "nota": "fuso" },
        { "nome": "Sale fino", "qb": true, "non_scala": true }
      ],
      "passaggi": [
        { "testo": "In una ciotola sbatti {Uova} e unisci {1/2 Farina 00} poco alla volta." },
        { "testo": "Aggiungi {Latte intero}, {Burro} e il resto della farina {1/2 Farina 00}." },
        { "testo": "Cuoci in forno a 180 °C.", "timer_minuti": 30 }
      ]
    }
    ```

    Regole:
    1. "quantita" è un numero con il punto decimale (1.5, non "1 e mezzo"). Se la ricetta dà un intervallo (2-3) usa il primo valore.
    2. "unita" è una di: g, kg, ml, cl, dl, l, cucchiaini, cucchiai, tazze, oz, lb, fl oz, pz, spicchi, fette, foglie, rametti, pizzichi, lattine, confezioni, mazzetti, bicchieri. Per ingredienti contati (uova, limoni, cipolle) usa "pz".
    3. Per "quanto basta" o "a piacere" scrivi "qb": true senza quantita. Sale e pepe hanno "non_scala": true.
    4. "solo_interi": true per gli ingredienti che non si dividono (uova, spicchi d'aglio, foglie di alloro).
    5. Nomi degli ingredienti in italiano, al plurale se contati, senza quantità nel nome (giusto: "Farina 00"; sbagliato: "250 g di farina"). Dettagli come "a temperatura ambiente" o "tritato" vanno in "nota".
    6. Un passaggio per fase, in italiano, alla seconda persona («mescola», «aggiungi»). Quando un passaggio usa un ingrediente scrivi il suo nome ESATTO tra parentesi graffe, es. {Farina 00}; se usa solo una parte scrivi prima la frazione: {1/2 Farina 00}, {1/3 Zucchero}, {3/4 Latte intero} oppure una percentuale {30% Burro}. Ogni ingrediente usato a pezzi deve sommare il totale.
    7. "timer_minuti" solo se il passaggio ha un tempo preciso di cottura, riposo o lievitazione.
    8. "persone" è il numero di porzioni indicato dalla ricetta; se non c'è, stimalo.
    9. "stato" è il paese di origine della ricetta, in italiano (Italia, Giappone, Messico…); per le ricette italiane aggiungi "regione" (es. Sicilia) se è una ricetta regionale. Se l'origine non è chiara, ometti i due campi.
    10. Non inventare nulla: se non riesci ad aprire il link o a leggere l'immagine dillo, invece di creare una ricetta. Lascia fuori i campi che non conosci.
    11. Se puoi creare file, allega anche lo stesso JSON come file «ricetta.json».

    Ricetta:
    [incolla qui il link o il testo, oppure allega lo screenshot]
    """
}
