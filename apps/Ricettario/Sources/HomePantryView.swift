import SwiftUI
import RicettarioCore

/// Spesa tab: shopping list or pantry ("Dispensa").
struct ShoppingHomeView: View {
    enum Part: String, CaseIterable { case shopping, pantry }
    @AppStorage("shopping.section") private var section: Part = .shopping

    var body: some View {
        Group {
            switch section {
            case .shopping: ShoppingView()
            case .pantry: HomePantryView()
            }
        }
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Sezione", selection: $section) {
                    Text("Spesa").tag(Part.shopping)
                    Text("Dispensa").tag(Part.pantry)
                }
                .pickerStyle(.segmented)
                .frame(width: 220)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// What is at home and what can be cooked with it.
struct HomePantryView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @State private var picking = false
    @State private var showAll = false
    @State private var confirmClear = false

    var body: some View {
        let pantry = model.data.pantry
        let matches = Pantry.rank(model.data.recipes, pantry: pantry)
        let visible = showAll ? matches : Array(matches.prefix(8))
        List {
            Section {
                if pantry.isEmpty {
                    EmptyStateView(icon: "refrigerator.fill", title: "Dispensa vuota",
                                   message: "Aggiungi quello che hai in casa: ti dico cosa puoi cucinare. Quando spunti un articolo della spesa, finisce qui da solo.")
                        .listRowBackground(Color.clear)
                }
                Button { picking = true } label: { Label("Aggiungi quello che hai", systemImage: "plus.circle.fill") }
            }
            if !matches.isEmpty, !pantry.isEmpty {
                Section {
                    ForEach(visible) { m in
                        NavigationLink(value: m.recipe.id) { MatchRow(match: m) }
                    }
                    if matches.count > visible.count {
                        Button("Mostra tutte (\(matches.count))") { showAll = true }
                    }
                } header: {
                    Text("Cosa cucino con quello che ho")
                } footer: {
                    Text("Acqua, sale e pepe contano sempre come presenti; gli ingredienti «q.b.» non sono obbligatori.")
                }
            }
            if !pantry.isEmpty {
                Section("In casa (\(pantry.count))") {
                    ForEach(pantry.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }) { item in
                        Label(item.name, systemImage: categoryIcon(item))
                            .swipeActions {
                                Button(role: .destructive) { model.removeFromPantry(name: item.name, catalogID: item.catalogID) } label: {
                                    Label("Finito", systemImage: "trash")
                                }
                            }
                    }
                }
            }
        }
        .navigationTitle("Dispensa")
        .toolbar {
            if !pantry.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button(role: .destructive) { confirmClear = true } label: { Label("Svuota la dispensa", systemImage: "trash") }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
            }
        }
        .sheet(isPresented: $picking) { PantryPickerView() }
        .confirmationDialog("Svuotare la dispensa?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Svuota", role: .destructive) { model.mutate { $0.pantry = [] } }
        }
    }

    private func categoryIcon(_ item: PantryItem) -> String {
        item.catalogID.flatMap { model.ingredient($0)?.category.icon } ?? "basket.fill"
    }
}

struct MatchRow: View {
    @Environment(\.m3) private var m3
    let match: Pantry.Match

    var body: some View {
        HStack(spacing: 12) {
            RecipeThumb(recipe: match.recipe, size: 48, corner: 14)
            VStack(alignment: .leading, spacing: 3) {
                Text(match.recipe.displayTitle).font(.m3BodyLarge).lineLimit(1)
                Text(match.summary).font(.m3LabelMedium)
                    .foregroundStyle(match.canCook ? m3.success : (match.missing.count == 1 ? m3.warning : m3.onSurfaceVariant))
            }
            Spacer()
            Text("\(match.available)/\(match.required)").font(.m3LabelLarge).monospacedDigit().foregroundStyle(m3.onSurfaceVariant)
        }
    }
}

/// Tick what is at home, from the pool (or typed).
struct PantryPickerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                let trimmed = search.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty, Catalog.existing(named: trimmed, in: model.pool) == nil {
                    Button {
                        model.addToPantry(name: trimmed.prefix(1).uppercased() + trimmed.dropFirst(), catalogID: nil)
                        search = ""
                    } label: { Label("Aggiungi «\(trimmed)»", systemImage: "plus.circle.fill") }
                }
                let results = Catalog.search(search, in: model.pool)
                if trimmed.isEmpty {
                    ForEach(IngredientCategory.allCases) { cat in
                        let items = results.filter { $0.category == cat }
                        if !items.isEmpty { Section(cat.title) { ForEach(items) { row($0) } } }
                    }
                } else {
                    ForEach(results.prefix(80)) { row($0) }
                }
            }
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Cerca ingrediente")
            .autocorrectionDisabled()
            .navigationTitle("In casa ho…")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fatto") { dismiss() } } }
        }
    }

    private func row(_ item: CatalogIngredient) -> some View {
        let on = model.inPantry(name: item.name, catalogID: item.id)
        return Button {
            if on { model.removeFromPantry(name: item.name, catalogID: item.id) } else { model.addToPantry(name: item.name, catalogID: item.id) }
        } label: {
            HStack {
                Text(item.name).foregroundStyle(m3.onSurface)
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? m3.primary : m3.outline)
            }
        }
    }
}
