import SwiftUI
import RicettarioCore

/// Statistics by country and Italian region: tour of the world, ranking,
/// continents, regions, passport of the countries cooked.
struct WorldStatsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3

    var body: some View {
        let recipes = model.data.recipes
        let countries = WorldStats.countries(recipes)
        let regions = WorldStats.regions(recipes)
        let cooked = countries.filter(\.cooked)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                hero(countries: countries, cooked: cooked.count, withOrigin: recipes.filter { $0.country != nil }.count, total: recipes.count)
                if countries.isEmpty {
                    EmptyStateView(icon: "globe.europe.africa.fill", title: "Nessuna ricetta con lo stato",
                                   message: "In Modifica › Origine scegli il paese (e per l'Italia la regione): qui vedrai il tuo giro del mondo.")
                } else {
                    SectionTitle("Continenti")
                    M3Card {
                        VStack(spacing: 12) {
                            ForEach(WorldStats.continents(recipes), id: \.0) { c in
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(c.0.title).font(.m3TitleSmall)
                                        Spacer()
                                        Text("\(c.cooked) cucinati · \(c.saved) con ricette · \(c.total) paesi")
                                            .font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant)
                                    }
                                    M3Progress(value: Double(c.cooked) / Double(max(1, c.total)), height: 8)
                                }
                            }
                        }
                    }
                    SectionTitle("Classifica", trailing: "ricette · volte cucinate")
                    M3Card {
                        VStack(spacing: 10) {
                            let top = countries.map(\.recipes.count).max() ?? 1
                            ForEach(countries) { p in
                                NavigationLink(value: RecipesRoute.place(p.id)) { rankRow(p, max: top) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                    if !regions.isEmpty || countries.contains(where: { $0.id == "IT" }) {
                        SectionTitle("Regioni italiane", trailing: "\(regions.count) su 20")
                        regionGrid(regions)
                    }
                    if !cooked.isEmpty {
                        SectionTitle("Passaporto", trailing: "\(cooked.count) timbri")
                        passport(cooked)
                    }
                    let toTry = countries.filter { !$0.cooked }
                    if !toTry.isEmpty {
                        SectionTitle("Da provare")
                        FlowLayout(spacing: 8) {
                            ForEach(toTry) { p in
                                NavigationLink(value: RecipesRoute.place(p.id)) {
                                    TagLabel(text: "\(p.flag) \(p.name) · \(p.recipes.count)", tones: m3.tertiaryTones)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
        }
        .background(m3.surface)
        .navigationTitle("Statistiche per stato")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func hero(countries: [PlaceStat], cooked: Int, withOrigin: Int, total: Int) -> some View {
        let share = Double(cooked) / Double(Geo.countries.count)
        return M3Card(color: m3.primaryContainer) {
            HStack(spacing: 18) {
                ZStack {
                    Circle().stroke(m3.onPrimaryContainer.opacity(0.15), lineWidth: 12)
                    Circle().trim(from: 0, to: max(0.01, share))
                        .stroke(m3.primary, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(cooked)").font(.m3HeadlineLarge).monospacedDigit()
                        Text("su \(Geo.countries.count)").font(.m3LabelMedium)
                    }
                }
                .frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Giro del mondo").font(.m3TitleLarge)
                    Text("\(cooked) \(cooked == 1 ? "paese cucinato" : "paesi cucinati"), \(countries.count) con ricette salvate.")
                        .font(.m3BodyMedium)
                    Text("\(withOrigin) ricette su \(total) hanno lo stato.").font(.m3LabelMedium).opacity(0.75)
                }
            }
            .foregroundStyle(m3.onPrimaryContainer)
        }
        .padding(.top, 6)
    }

    private func rankRow(_ p: PlaceStat, max top: Int) -> some View {
        HStack(spacing: 10) {
            Text(p.flag).font(.system(size: 26))
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(p.name).font(.m3BodyLarge)
                    if let r = p.averageRating { StarsLabel(rating: Int(r.rounded())) }
                    Spacer()
                    Text("\(p.recipes.count) · \(p.timesCooked)×").font(.m3LabelLarge).monospacedDigit().foregroundStyle(m3.onSurfaceVariant)
                }
                GeometryReader { g in
                    Capsule().fill(p.cooked ? m3.primary : m3.outlineVariant)
                        .frame(width: max(6, g.size.width * Double(p.recipes.count) / Double(max(1, top))))
                }
                .frame(height: 6)
            }
        }
        .contentShape(Rectangle())
    }

    private func regionGrid(_ regions: [PlaceStat]) -> some View {
        let byName = Dictionary(uniqueKeysWithValues: regions.map { ($0.name, $0) })
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
            ForEach(Geo.regions) { r in
                let s = byName[r.name]
                let tones = s == nil ? m3.neutral : (s!.cooked ? m3.primaryTones : m3.tertiaryTones)
                Group {
                    if let s {
                        NavigationLink(value: RecipesRoute.place(s.id)) { regionTile(r.name, s, tones) }.buttonStyle(.plain)
                    } else {
                        regionTile(r.name, nil, tones).opacity(0.55)
                    }
                }
            }
        }
    }

    private func regionTile(_ name: String, _ s: PlaceStat?, _ tones: Tones) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name).font(.m3LabelLarge).lineLimit(1).minimumScaleFactor(0.7)
            Text(s.map { "\($0.recipes.count) ric. · \($0.timesCooked)×" } ?? "—").font(.m3LabelSmall).monospacedDigit()
        }
        .foregroundStyle(tones.onContainer)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tones.container, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func passport(_ cooked: [PlaceStat]) -> some View {
        let sorted = cooked.sorted { ($0.firstCooked ?? .distantFuture) < ($1.firstCooked ?? .distantFuture) }
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
            ForEach(Array(sorted.enumerated()), id: \.element.id) { i, p in
                VStack(spacing: 4) {
                    Text(p.flag).font(.system(size: 34))
                    Text(p.name).font(.m3LabelMedium).lineLimit(1).minimumScaleFactor(0.7)
                    if let d = p.firstCooked {
                        Text(d.formatted(.dateTime.day().month(.abbreviated).year(.twoDigits))).font(.m3LabelSmall).monospacedDigit()
                    }
                }
                .foregroundStyle(m3.primary)
                .padding(10)
                .frame(maxWidth: .infinity)
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(m3.primary.opacity(0.7), style: StrokeStyle(lineWidth: 2, dash: [5, 3])))
                .rotationEffect(.degrees(Double((i * 37) % 9) - 4))
            }
        }
        .padding(.vertical, 4)
    }
}

/// Recipes of one place (from the statistics).
struct PlaceRecipesView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    let placeID: String

    var body: some View {
        let all = WorldStats.countries(model.data.recipes) + WorldStats.regions(model.data.recipes)
        Group {
            if let place = all.first(where: { $0.id == placeID }) {
                PlaceRecipesSheet(place: place) { model.recipesPath.append($0) }
                    .navigationTitle(place.name)
            } else {
                EmptyStateView(icon: "globe", title: "Nessuna ricetta", message: "Non ci sono più ricette per questo luogo.")
            }
        }
        .background(m3.surface)
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Country of a recipe: search, flags, countries already used on top.
struct CountryPickerView: View {
    @Binding var country: String?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        let used = WorldStats.countries(model.data.recipes).compactMap { Geo.country($0.id) }
        let results = search.isEmpty ? Geo.countries : Geo.countries.filter { Search.normalize($0.name).contains(Search.normalize(search)) }
            + [Geo.country(matching: search)].compactMap { $0 }.filter { c in !Search.normalize(c.name).contains(Search.normalize(search)) }
        List {
            if search.isEmpty {
                Section {
                    Button("Nessuno") { country = nil; dismiss() }
                }
                if !used.isEmpty {
                    Section("Già usati") { ForEach(used) { row($0) } }
                }
            }
            Section(search.isEmpty ? "Tutti" : "Risultati") { ForEach(results) { row($0) } }
        }
        .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Cerca un paese")
        .autocorrectionDisabled()
        .navigationTitle("Stato")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ c: Country) -> some View {
        Button {
            country = c.code
            dismiss()
        } label: {
            HStack {
                Text(c.flag)
                Text(c.name).foregroundStyle(.primary)
                Spacer()
                if country == c.code { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
        }
    }
}
