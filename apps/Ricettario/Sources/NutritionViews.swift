import SwiftUI
import RicettarioCore

/// Per-person energy and macros of a (scaled) recipe.
struct NutritionCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    let summary: NutritionSummary
    var scaled = false
    @State private var mode: Mode = .serving

    enum Mode: Hashable { case serving, per100g, total }

    private var shown: Nutrition {
        switch mode {
        case .serving: return summary.perServing
        case .per100g: return summary.per100g ?? summary.perServing
        case .total: return summary.total
        }
    }

    var body: some View {
        if summary.hasData, model.data.settings.showNutrition {
            let n = shown
            M3Card {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Label("Valori nutrizionali", systemImage: "bolt.heart.fill").font(.m3TitleSmall).foregroundStyle(m3.primary)
                        Spacer()
                    }
                    Picker("Mostra", selection: $mode) {
                        Text("a persona").tag(Mode.serving)
                        if summary.per100g != nil { Text("100 g").tag(Mode.per100g) }
                        Text("totale").tag(Mode.total)
                    }
                    .pickerStyle(.segmented)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Fmt.number(n.kcal, digits: 0)).font(.m3DisplaySmall).monospacedDigit()
                            .contentTransition(.numericText(value: n.kcal))
                        Text("kcal").font(.m3TitleMedium).foregroundStyle(m3.onSurfaceVariant)
                        Spacer()
                        Text(caption).font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant)
                    }
                    MacroBar(nutrition: n)
                    HStack(spacing: 8) {
                        MacroTile(label: "Proteine", grams: n.protein, color: m3.primary)
                        MacroTile(label: "Carboidrati", grams: n.carbs, color: m3.tertiary)
                        MacroTile(label: "Grassi", grams: n.fat, color: m3.warning)
                    }
                    if !summary.isComplete {
                        Label("Senza dati: \(summary.missing.joined(separator: ", ")). Aggiungi valori o peso nell'ingrediente.",
                              systemImage: "info.circle")
                            .font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant)
                    }
                    Text("Valori indicativi da tabelle pubbliche, ingredienti crudi\(scaled ? ", con le quantità ricalcolate" : "").")
                        .font(.m3LabelSmall).foregroundStyle(m3.outline)
                }
            }
            .animation(.m3Effects, value: mode)
        }
    }

    private var caption: String {
        switch mode {
        case .serving: return "a persona (ricetta per \(peopleText(summary.servings)))"
        case .per100g: return "per 100 g di ingredienti crudi"
        case .total: return "su \(UnitConverter.display(base: summary.grams, entryUnit: .g, density: nil, prefs: UnitPreferences()).text) di ingredienti crudi"
        }
    }
}

/// Energy split protein / carbs / fat.
struct MacroBar: View {
    @Environment(\.m3) private var m3
    let nutrition: Nutrition

    var body: some View {
        let s = nutrition.energySplit
        GeometryReader { g in
            HStack(spacing: 3) {
                Capsule().fill(m3.primary).frame(width: max(4, (g.size.width - 6) * s.protein))
                Capsule().fill(m3.tertiary).frame(width: max(4, (g.size.width - 6) * s.carbs))
                Capsule().fill(m3.warning).frame(width: max(4, (g.size.width - 6) * s.fat))
            }
        }
        .frame(height: 8)
        .accessibilityLabel("Energia: proteine \(Int(s.protein * 100))%, carboidrati \(Int(s.carbs * 100))%, grassi \(Int(s.fat * 100))%")
    }
}

struct MacroTile: View {
    @Environment(\.m3) private var m3
    let label: String
    let grams: Double
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(label).font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant)
            }
            Text("\(Fmt.number(grams, digits: grams < 10 ? 1 : 0)) g").font(.m3TitleMedium).monospacedDigit()
                .contentTransition(.numericText(value: grams))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(m3.surfaceContainer, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Editable per-100 g values (and weight of one unit for counted units).
struct NutritionFields: View {
    @Binding var nutrition: Nutrition?
    @Binding var unitGrams: Double?
    /// Values from the pool shown as placeholders (recipe ingredient).
    var inherited: Nutrition?
    var inheritedUnitGrams: Double?
    let counted: Bool
    let unitLabel: String

    var body: some View {
        Toggle("Valori personalizzati", isOn: Binding(
            get: { nutrition != nil },
            set: { nutrition = $0 ? (inherited ?? .zero) : nil }
        ))
        if let n = nutrition {
            field("Energia", "kcal", n.kcal) { nutrition?.kcal = $0 }
            field("Proteine", "g", n.protein) { nutrition?.protein = $0 }
            field("Carboidrati", "g", n.carbs) { nutrition?.carbs = $0 }
            field("Grassi", "g", n.fat) { nutrition?.fat = $0 }
        } else if let i = inherited {
            Text(i.shortText).font(.footnote).foregroundStyle(.secondary)
        } else {
            Text("Nessun valore: l'ingrediente non conta nel totale.").font(.footnote).foregroundStyle(.secondary)
        }
        if counted {
            HStack {
                Text("Peso di 1 \(unitLabel)")
                Spacer()
                TextField(inheritedUnitGrams.map { Fmt.number($0, digits: 1) } ?? "—", value: $unitGrams, format: .number)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 80)
                Text("g").foregroundStyle(.secondary)
            }
        }
    }

    private func field(_ title: String, _ unit: String, _ value: Double, set: @escaping (Double) -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: Binding(get: { value }, set: { set(max(0, $0)) }), format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 80)
            Text(unit).foregroundStyle(.secondary).frame(width: 34, alignment: .leading)
        }
    }
}

/// 1…5 stars; tapping the current value clears it.
struct StarRating: View {
    @Environment(\.m3) private var m3
    @Binding var rating: Int?
    var size: CGFloat = 28

    var body: some View {
        HStack(spacing: 6) {
            ForEach(1...5, id: \.self) { i in
                Button {
                    withAnimation(.m3Effects) { rating = rating == i ? nil : i }
                } label: {
                    Image(systemName: (rating ?? 0) >= i ? "star.fill" : "star")
                        .font(.system(size: size))
                        .foregroundStyle((rating ?? 0) >= i ? m3.warning : m3.outline)
                        .symbolEffect(.bounce, value: rating == i)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(i) stelle")
            }
        }
    }
}

struct StarsLabel: View {
    @Environment(\.m3) private var m3
    let rating: Int

    var body: some View {
        HStack(spacing: 1) {
            ForEach(1...5, id: \.self) { i in
                Image(systemName: i <= rating ? "star.fill" : "star").font(.system(size: 11))
            }
        }
        .foregroundStyle(m3.warning)
        .accessibilityLabel("\(rating) stelle su 5")
    }
}

/// "L'ultima volta": last cooking note on top of a recipe.
struct LastNoteCard: View {
    @Environment(\.m3) private var m3
    let log: CookLog
    var onShowAll: (() -> Void)?

    var body: some View {
        M3Card(color: m3.tertiaryContainer) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label("L'ultima volta · \(log.date.formatted(.dateTime.day().month(.abbreviated)))", systemImage: "note.text")
                        .font(.m3LabelLarge)
                    Spacer()
                    if let r = log.rating { StarsLabel(rating: r) }
                }
                if !log.note.isEmpty {
                    Text(log.note).font(.m3BodyLarge)
                }
                if let onShowAll {
                    Button("Tutte le note", action: onShowAll).font(.m3LabelLarge)
                }
            }
            .foregroundStyle(m3.onTertiaryContainer)
        }
    }
}

/// History of the cooking notes of a recipe.
struct CookLogsView: View {
    let recipeID: UUID
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                let logs: [CookLog] = (model.recipe(recipeID)?.logs ?? []).reversed()
                if logs.isEmpty { Text("Nessuna nota.").foregroundStyle(.secondary) }
                ForEach(logs) { log in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(log.date.formatted(date: .abbreviated, time: .omitted)).font(.subheadline.weight(.semibold))
                            if let s = log.servings { Text("· \(peopleText(s))").font(.subheadline).foregroundStyle(.secondary) }
                            Spacer()
                            if let r = log.rating { StarsLabel(rating: r) }
                        }
                        if !log.note.isEmpty { Text(log.note) }
                    }
                    .swipeActions {
                        Button(role: .destructive) { model.deleteLog(log.id, recipe: recipeID) } label: { Label("Elimina", systemImage: "trash") }
                    }
                }
            }
            .navigationTitle("Note di cottura")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fatto") { dismiss() } } }
        }
    }
}
