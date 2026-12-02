# CLAUDE.md — regole di lavoro per questa repo

App iOS **nativa (Swift + SwiftUI)** sviluppata senza Mac: il codice viene
scritto su Linux (Claude Code) e compilato **solo** su GitHub Actions con
runner macOS. Non va su App Store: l'app arriva sull'iPhone con **TestFlight**
(account Apple a pagamento, firma automatica in CI, `testflight.yml`); il
`.ipa` non firmato per Sideloadly (`build-ipa.yml`) resta come ripiego.

Stessa impostazione di `Garoth93/tessere-IOS` (procedure TestFlight e backup
iCloud descritte nel suo CLAUDE.md), `Garoth93/montagna-360` (Cresta),
`Garoth93/valigia-IOS`.

## Vincoli fissi

- Nativo vero: Swift/SwiftUI. Niente WebView, niente cross-platform.
- Nessun `.xcodeproj` committato: generato in CI da `apps/<app>/project.yml`
  con XcodeGen.
- Mai committare segreti, certificati, profili, `.p8`, Team ID (solo nei
  secrets della repo).
- **Privacy**: mai committare dati personali (ricette dell'utente, backup,
  file `.ricetta`, foto). I test usano solo dati sintetici
  (`Synthetic.swift`, nomi `... TEST`). Nell'app non c'è nessun "genera dati
  di prova".
- Tutto locale, nessun server. Unica rete: le **mappe Apple** (MapKit, gratis,
  nessuna chiave) nel globo delle ricette. iCloud solo come **backup in iCloud
  Drive** (niente CloudKit).
- La funzione principale è la **ricetta**: globo, statistiche, piano, dispensa
  sono secondari e non devono complicare creare/usare/cucinare una ricetta.
- Firma solo in `testflight.yml`. Non modificare impostazioni della repo o
  secrets: spiegare all'utente cosa configurare.

## Struttura

| App        | Package logica  | Bundle ID                  | Deployment target |
|------------|-----------------|----------------------------|-------------------|
| Ricettario | RicettarioCore  | `com.garoth93.ricettario`  | iOS 26.0 |

Niente widget e niente App Group (scelta: un'app di ricette non ne ha
bisogno; i timer avvisano con notifiche locali). Container iCloud
`iCloud.com.garoth93.backup` (solo app), spuntato a mano su
developer.apple.com sull'App ID `com.garoth93.ricettario`.

```
apps/Ricettario/            app SwiftUI (project.yml per XcodeGen)
  Sources/                  schermate, AppModel, backup iCloud, timer, foto
  Shared/Theme.swift        tema Material 3 (seme scelto dall'utente)
  Ricettario.entitlements   iCloud (TestFlight)
  Ricettario.sideload.entitlements  vuoto (build-ipa, account gratuito)
packages/RicettarioCore/    logica Foundation-only, testata su Linux
scripts/                    asc_bundle_ids.py, asc_revoke_certs.py (TestFlight)
```

### Package `RicettarioCore` (tutto testato)

- `Units.swift`: `CookUnit` (massa, volume, pezzi), `QuantityKind`,
  `UnitPreferences` (sistema come inserite/metrico/imperiale, tieni cucchiai,
  converti volumi in peso con la densità, tazza 240/250 ml),
  `UnitConverter.display`, `Fmt` (numeri italiani, frazioni ½ ¼ ⅓, durate,
  `parseAmount` per "1 1/2", "½", "1,5").
- `Models.swift`: `CatalogIngredient` (pool: `seed.<slug>` / `user.<uuid>`,
  densità, `wholeOnly`, `scales`), `RecipeIngredient` (quantità in **unità
  base** g/ml/pezzi, `nil` = q.b., unità inserita = preferenza di
  visualizzazione), `RecipeStep` (testo con token, foto, timer), `Recipe`,
  `ShoppingItem`, `RicettarioSettings`, `RicettarioData` (revision),
  `RecipeOps.sanitized` (pulizia prima del salvataggio). Decodifica
  tollerante ovunque (campo mancante = default).
- `SeedIngredients.swift` + `Catalog.swift`: ~340 ingredienti comuni
  (`nome|categoria|unità|densità|flag`, flag `w` solo interi, `n` non scala);
  l'id deriva dal nome: **non rinominare** una riga, aggiungerne una nuova.
  Pool = seed (con `seedOverrides`, meno `hiddenSeeds`) + `customIngredients`.
  Ricerca, `RecipeQuery` (testo senza accenti, tag, preferite, ordinamenti),
  `Tags`, `TimerDetector` (propone il timer dal testo: "30 minuti", "1 ora e
  mezza", "mezz'ora").
- `StepText.swift`: token salvati `{{ing:<uuid>}}` / `{{ing:<uuid>|0.5}}`;
  nell'editor forma leggibile `{Farina 00}` / `{1/2 Farina 00}` / `{30% Farina}`
  (`editable` ↔ `stored`, nomi doppi → "Zucchero (2)").
- `Scaling.swift`: `ScaleSession` (originale immutabile, `factor`,
  `setServings`, `setAnchor` = nuova qta / vecchia qta, `step` ±1 sui pezzi),
  `PieceRounding` (interi o metà, mai sotto 1, `isRounded` segnala la
  differenza), q.b. e "non scala" fissi, `makeVariant`, `StepRenderer`
  (token → "125 g di farina", "3 uova", "sale q.b.").
- `Shopping.swift`: `ShoppingList.add` (somma stesse voci non spuntate, massa
  e volume uniti con la densità), raggruppamento per categoria, testo;
  `RecipeText.plain`.
- `RecipeImport.swift`: formato di importazione **semplice** di una ricetta
  (chiavi in italiano: `titolo`, `persone`, `ingredienti` con
  `nome/quantita/unita/qb/nota/non_scala/solo_interi`, `passaggi` con
  `testo` e `timer_minuti`, riferimenti `{Nome}` / `{1/2 Nome}`), pensato per
  essere scritto da un'IA qualsiasi da screenshot/link: `aiPrompt` (prompt da
  copiare, il suo esempio è coperto da un test), `parse` tollerante (blocchi
  ```json, testo intorno, chiavi inglesi, quantità "1/2" "2-3", alias delle
  unità, virgolette tipografiche), abbinamento al pool, riferimenti con nome
  parziale ("{farina}" → "Farina 00"), `warnings` per l'utente.
- `Nutrition.swift` + `NutritionTable.swift`: `Nutrition` (kcal, proteine,
  carboidrati, grassi per 100 g), valori indicativi di **tutti** i seed
  (`nome|kcal|P|C|G|grammi di un'unità`, un test verifica che nessuno manchi e
  che ogni riga corrisponda a un seed), `NutritionCalculator` (grammi da
  massa / volume con densità / pezzi con `unitGrams` dell'unità del pool,
  pizzico 0,4 g; q.b. ignorati; ingredienti senza dati in `missing`),
  valori per ingrediente della ricetta che vincono sul pool.
- `Planner.swift`: `PlanEntry` (giorno "yyyy-MM-dd", `Meal`, persone,
  `inShopping`), `PlanDay` (settimana da lunedì), `Planner` (sposta, spesa
  dei giorni scelti senza doppioni, nutrizione del giorno a persona, pulizia).
- `Pantry.swift`: `PantryItem`, `Pantry.rank` ("cosa cucino": meno mancanti
  prima; acqua/sale/pepe sempre presenti, q.b. non obbligatori),
  `ReminderExport` (titoli per Promemoria senza doppioni).
- `Geo.swift`: ~200 paesi (ISO, nome italiano, punto centrale, continente,
  bandiera), 20 regioni italiane, `country(matching:)` (nomi, codici,
  inglese, aggettivi "giapponese"), `WorldStats` (per paese/regione: ricette,
  volte cucinate, voto medio, prima volta; continenti). `Recipe.country` (ISO,
  facoltativo), `Recipe.region` (solo IT), `firstCookedAt`; import IA con
  `stato`/`regione`.
- Note di cottura: `CookLog` (voto 1-5, nota, persone) in `Recipe.logs`,
  `logCooking`, `lastNote`, `averageRating`; tolte da duplicati e condivisioni.
- `Backup.swift`: `JSONFileStore`, `BackupFile` (versione, foto base64 solo
  nell'export manuale), `RecipeShareFile` (`.ricetta`), `DataMerge`
  (merge per id + più recente / replace / import ricetta condivisa),
  `CloudBackupPlan`.

### App

- `AppModel` (`@Observable`, `@MainActor`): `mutate` unico punto di modifica
  (salvataggio differito 0,5 s in `ricettario-data.json`, `.bak` della
  versione precedente, file illeggibile messo da parte), pool in cache, foto
  JPEG max 1600 px in `Application Support/Ricettario/Photos` (orfane rimosse),
  import/export, file `.ricetta` aperti da altre app (`onOpenURL`).
  Mai leggere `data` dentro la closure di `mutate` (accesso esclusivo).
- Schermate: Ricette (ricerca, tag, preferite, ordinamento), scheda ricetta,
  editor (ingredienti dal pool con quantità/unità/q.b./densità, pagine con
  `TextEditor` + menu "Inserisci ingrediente" con frazioni, al cursore),
  **Usa ricetta** (`UseRecipeView`, sessione solo in memoria, persone ±,
  àncora toccando una quantità, ± sui pezzi, arrotondamenti segnalati, salva
  come variante, spesa), **modalità cottura** (`CookingModeView`: pagine,
  testo grande regolabile, `isIdleTimerDisabled`, checklist ingredienti,
  timer), Spesa, Ingredienti (pool), Impostazioni, **Importa ricetta**
  (`ImportRecipeView`: copia prompt, incolla risposta o scegli file,
  anteprima con avvisi, poi editor; anche da Impostazioni › Importa e da file
  JSON aperti con l'app).
- Tab: Ricette, **Settimana** (`PlannerView`: giorni con trascinamento,
  menu Persone/Pasto/Sposta, "Spesa della settimana", kcal del giorno),
  **Spesa** (`ShoppingHomeView`: Spesa | Dispensa con "Cosa cucino";
  spuntare = in dispensa; "Invia a Promemoria" con `RemindersService`,
  EventKit, lista "Spesa" condivisibile), Ingredienti, Impostazioni.
  `NutritionCard` nella scheda e in Usa ricetta (scalata), nascondibile con
  `showNutrition` (Impostazioni, anche le sezioni degli editor e la settimana); fine cottura con
  voto e nota (`LastNoteCard` in cima alla ricetta la volta dopo).
- Globo (`GlobeView`, da Ricette › 🌍, rotte `RecipesRoute`): `Map` MapKit
  satellite con rilievi, rotazione automatica a segmenti (ferma al tocco,
  rispetta Riduci movimento), bolle in vetro (`glassEffect`) con bandiera e
  numero, regioni quando lo zoom è sull'Italia, tocco = volo + foglio con le
  ricette. `WorldStatsView`: giro del mondo, continenti, classifica, regioni,
  passaporto, da provare. Origine nell'editor (`CountryPickerView`).
- `TimerCenter`: più timer insieme, pausa/+1 min, notifica locale alla fine.
- `CloudBackupService`: come Cresta (vedi tessere-IOS), cartella
  `Ricettario`, foto in `photos/`, BGAppRefresh `com.garoth93.ricettario.backup`.

## Convenzioni di codice

- Swift 5 language mode (`SWIFT_VERSION: 5.0`), tools-version 5.9 nel package
  (Linux `swift:6.0` e Xcode 26 compilano lo stesso codice).
- Logica nel package (struct value-type, `Codable`, `Equatable`, `Sendable`,
  niente SwiftUI/UIKit), ogni regola ha un test.
- App: `@Observable` + `@MainActor`, `.environment(...)`; testi e permessi in
  italiano; target iOS 26 (API SwiftUI di iOS 26 senza `#available`).
- Grafica Material 3 Expressive come Cresta (seme "Pomodoro" di default).
- Commit piccoli e descrittivi; niente identificatori di modello AI nei commit.

## Xcode, CI e TestFlight

- Runner `macos-26`, `XCODE_VERSION: "26.6"` in ogni workflow; Linux
  `swift:6.0-noble`.
- `build-simulator.yml` (ogni push), `test-linux.yml` (ogni push),
  `build-ipa.yml` (main e `claude/**`, `.ipa` non firmato con
  `Ricettario.sideload.entitlements`), `testflight.yml` (manuale, push su main
  e `claude/**`, ogni 2 mesi). Build number = `github.run_number`.
- `MARKETING_VERSION` in `project.yml` da alzare a mano per le nuove versioni.
- Lo step "App ID capabilities" stampa le capability e cancella i profili
  senza il container iCloud (`--container`), così Xcode li ricrea.

## Regole di lavoro (per Claude)

1. Dopo **ogni push** controllare la CI e correggere da soli gli errori fino
   a build verde. Mai dichiarare "funziona" se la CI non è verde.
2. Non si vede l'interfaccia: nelle scelte grafiche ambigue usare il
   comportamento standard e dire all'utente cosa verificare sul telefono.
3. Test del package in locale:
   `docker run --rm -v "$PWD":/src -w /src swift:6.0-noble swift test --package-path packages/RicettarioCore`
   (avviare `dockerd` se non è attivo).
