import SwiftUI
import RicettarioCore

/// Weekly planner: recipes on days and meals, drag between days, the
/// week's shopping list in one tap, per-person nutrition of each day.
struct PlannerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @State private var weekStart = PlanDay.weekStart(Date())
    @State private var adding: AddTarget?
    @State private var dropTarget: String?
    @State private var confirmShopping = false
    @State private var openRecipe: UUID?

    struct AddTarget: Identifiable {
        let day: String
        var id: String { day }
    }

    private var days: [String] { PlanDay.week(weekStart) }
    private var today: String { PlanDay.key(Date()) }

    var body: some View {
        let plan = model.data.plan
        let weekEntries = plan.filter { days.contains($0.day) }
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                weekHeader
                if model.data.recipes.isEmpty {
                    EmptyStateView(icon: "calendar", title: "Prima crea qualche ricetta",
                                   message: "Poi le metti sui giorni della settimana e generi la spesa in un tocco.")
                } else {
                    shoppingButton(weekEntries)
                    ForEach(days, id: \.self) { day in dayCard(day) }
                    Text("Tieni premuta una ricetta e trascinala su un altro giorno per spostarla.")
                        .font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant).padding(.horizontal, 4)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 120)
        }
        .background(m3.surface)
        .navigationTitle("Settimana")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if PlanDay.key(weekStart) != PlanDay.key(PlanDay.weekStart(Date())) {
                    Button("Oggi") { withAnimation(.m3Spatial) { weekStart = PlanDay.weekStart(Date()) } }
                }
            }
        }
        .sheet(item: $adding) { t in PlanEntryForm(recipeID: nil, day: t.day) }
        .navigationDestination(item: $openRecipe) { RecipeDetailView(recipeID: $0) }
        .confirmationDialog("Aggiungere di nuovo alla spesa?", isPresented: $confirmShopping, titleVisibility: .visible) {
            Button("Solo le ricette nuove") { model.planShopping(days: days) }
            Button("Tutta la settimana di nuovo") { model.planShopping(days: days, again: true) }
        } message: {
            Text("Alcune ricette di questa settimana sono già nella lista della spesa.")
        }
    }

    private var weekHeader: some View {
        HStack {
            RoundIconButton(icon: "chevron.left", tones: m3.neutral, size: 40) { shiftWeek(-7) }
                .accessibilityLabel("Settimana precedente")
            Spacer()
            VStack(spacing: 2) {
                Text(weekTitle).font(.m3TitleMedium)
                Text(weekSubtitle).font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant)
            }
            Spacer()
            RoundIconButton(icon: "chevron.right", tones: m3.neutral, size: 40) { shiftWeek(7) }
                .accessibilityLabel("Settimana successiva")
        }
        .padding(.top, 4)
    }

    private func shiftWeek(_ days: Int) {
        withAnimation(.m3Spatial) {
            weekStart = Calendar.current.date(byAdding: .day, value: days, to: weekStart) ?? weekStart
        }
    }

    private var weekTitle: String {
        let current = PlanDay.weekStart(Date())
        let diff = Calendar.current.dateComponents([.day], from: current, to: weekStart).day ?? 0
        switch diff / 7 {
        case 0: return "Questa settimana"
        case 1: return "Prossima settimana"
        case -1: return "Settimana scorsa"
        default: return "Settimana"
        }
    }

    private var weekSubtitle: String {
        guard let a = PlanDay.date(days.first ?? ""), let b = PlanDay.date(days.last ?? "") else { return "" }
        return "\(a.formatted(.dateTime.day().month(.abbreviated))) – \(b.formatted(.dateTime.day().month(.abbreviated)))"
    }

    private func shoppingButton(_ entries: [PlanEntry]) -> some View {
        let pending = entries.filter { !$0.inShopping }.count
        return PillButton(title: entries.isEmpty ? "Spesa della settimana" : (pending > 0 ? "Spesa della settimana (\(pending) da aggiungere)" : "Spesa della settimana ✓"),
                          icon: "cart.fill.badge.plus", tones: m3.primaryTones, filled: pending > 0) {
            if pending == 0 { confirmShopping = true } else { model.planShopping(days: days) }
        }
        .disabled(entries.isEmpty)
        .opacity(entries.isEmpty ? 0.5 : 1)
    }

    private func dayCard(_ day: String) -> some View {
        let entries = Planner.entries(model.data.plan, day: day)
        let isToday = day == today
        let highlighted = dropTarget == day
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(dayTitle(day)).font(.m3TitleMedium).foregroundStyle(isToday ? m3.primary : m3.onSurface)
                if isToday { TagLabel(text: "oggi", tones: m3.primaryTones) }
                Spacer()
                Button { adding = AddTarget(day: day) } label: {
                    Image(systemName: "plus.circle.fill").font(.system(size: 24))
                }
                .accessibilityLabel("Aggiungi una ricetta a \(dayTitle(day))")
            }
            if entries.isEmpty {
                Text("Niente in programma").font(.m3BodySmall).foregroundStyle(m3.onSurfaceVariant)
            }
            ForEach(entries) { e in entryRow(e) }
            if !entries.isEmpty, model.data.settings.showNutrition { dayNutrition(day) }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(highlighted ? m3.secondaryContainer : m3.surfaceContainerLow, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(highlighted ? m3.primary : .clear, lineWidth: 2))
        .dropDestination(for: String.self) { items, _ in
            guard let s = items.first, let id = UUID(uuidString: s) else { return false }
            withAnimation(.m3Spatial) { model.movePlan(id, to: day) }
            return true
        } isTargeted: { on in
            withAnimation(.m3Effects) { dropTarget = on ? day : (dropTarget == day ? nil : dropTarget) }
        }
    }

    private func entryRow(_ e: PlanEntry) -> some View {
        let recipe = model.recipe(e.recipeID)
        return HStack(spacing: 10) {
            if let recipe { RecipeThumb(recipe: recipe, size: 44, corner: 12) }
            VStack(alignment: .leading, spacing: 2) {
                Text(recipe?.displayTitle ?? "Ricetta eliminata").font(.m3BodyLarge).lineLimit(1)
                HStack(spacing: 6) {
                    Label(e.meal.title, systemImage: e.meal.icon)
                    Text("·")
                    Text(peopleText(e.servings))
                    if e.inShopping { Image(systemName: "cart.fill").accessibilityLabel("già nella spesa") }
                }
                .font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant)
            }
            Spacer(minLength: 4)
            Menu {
                if let recipe {
                    Button { model.open(recipe, servings: e.servings) } label: { Label("Usa ricetta", systemImage: "frying.pan.fill") }
                    Button { openRecipe = recipe.id } label: { Label("Apri la scheda", systemImage: "book") }
                }
                Menu("Persone (\(Fmt.number(e.servings, digits: 1)))") {
                    ForEach([1.0, 2, 3, 4, 5, 6, 8, 10, 12], id: \.self) { n in
                        Button(peopleText(n)) { model.updatePlan(e.id) { $0.servings = n; $0.inShopping = false } }
                    }
                }
                Menu("Pasto") {
                    ForEach(Meal.allCases) { m in
                        Button { model.updatePlan(e.id) { $0.meal = m } } label: { Label(m.title, systemImage: m.icon) }
                    }
                }
                Menu("Sposta a…") {
                    ForEach(days.filter { $0 != e.day }, id: \.self) { d in
                        Button(dayTitle(d)) { withAnimation(.m3Spatial) { model.movePlan(e.id, to: d) } }
                    }
                    Button("Settimana dopo") { model.movePlan(e.id, to: PlanDay.adding(days: 7, to: e.day)) }
                }
                Divider()
                Button(role: .destructive) { withAnimation { model.removePlan(e.id) } } label: { Label("Togli dal piano", systemImage: "trash") }
            } label: {
                Image(systemName: "ellipsis.circle").font(.system(size: 22)).foregroundStyle(m3.onSurfaceVariant)
            }
        }
        .padding(8)
        .background(m3.surfaceContainerHigh, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .draggable(e.id.uuidString) {
            Text(recipe?.displayTitle ?? "Ricetta").font(.m3LabelLarge)
                .padding(10).background(m3.primaryContainer, in: Capsule())
        }
    }

    private func dayNutrition(_ day: String) -> some View {
        let n = model.dayNutrition(day)
        return Group {
            if n.counted > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "bolt.heart.fill").foregroundStyle(m3.primary)
                    Text("A persona: \(n.perPerson.shortText)\(n.incomplete ? " (parziale)" : "")")
                }
                .font(.m3LabelMedium)
                .foregroundStyle(m3.onSurfaceVariant)
                .padding(.top, 2)
            }
        }
    }

    private func dayTitle(_ day: String) -> String {
        guard let d = PlanDay.date(day) else { return day }
        return d.formatted(.dateTime.weekday(.wide).day()).capitalized
    }
}

/// Add a recipe to the plan: choose the recipe (from the planner) or the
/// day (from a recipe), the meal and the people.
struct PlanEntryForm: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var recipeID: UUID?
    @State private var date: Date
    @State private var meal: Meal = .dinner
    @State private var servings: Double = 2
    @State private var search = ""
    private let fixedDay: Bool

    init(recipeID: UUID?, day: String?) {
        _recipeID = State(initialValue: recipeID)
        _date = State(initialValue: day.flatMap { PlanDay.date($0) } ?? Date())
        fixedDay = day != nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if !fixedDay {
                        DatePicker("Giorno", selection: $date, displayedComponents: .date)
                    }
                    Picker("Pasto", selection: $meal) {
                        ForEach(Meal.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                    }
                    Stepper(value: $servings, in: 1...50, step: 1) {
                        Label(peopleText(servings), systemImage: "person.2.fill")
                    }
                }
                if let id = recipeID, let r = model.recipe(id) {
                    Section("Ricetta") {
                        HStack {
                            RecipeThumb(recipe: r, size: 44, corner: 12)
                            Text(r.displayTitle)
                            Spacer()
                            if fixedDay { Button("Cambia") { recipeID = nil } }
                        }
                    }
                } else {
                    Section("Scegli la ricetta") {
                        TextField("Cerca", text: $search)
                        ForEach(RecipeQuery(text: search, sort: .alphabetical).apply(model.data.recipes)) { r in
                            Button {
                                recipeID = r.id
                                servings = Double(r.servings)
                            } label: {
                                HStack {
                                    RecipeThumb(recipe: r, size: 36, corner: 10)
                                    Text(r.displayTitle).foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(fixedDay ? date.formatted(.dateTime.weekday(.wide).day().month()).capitalized : "Aggiungi al piano")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annulla") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Aggiungi") {
                        if let recipeID {
                            model.addToPlan(recipeID: recipeID, day: PlanDay.key(date), meal: meal, servings: servings)
                        }
                        dismiss()
                    }
                    .disabled(recipeID == nil)
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                if let id = recipeID, let r = model.recipe(id) { servings = Double(r.servings) }
                let hour = Calendar.current.component(.hour, from: Date())
                meal = hour < 10 ? .breakfast : (hour < 15 ? .lunch : .dinner)
            }
        }
    }
}
