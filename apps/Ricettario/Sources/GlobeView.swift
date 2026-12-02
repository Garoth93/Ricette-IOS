import SwiftUI
import MapKit
import RicettarioCore

/// Routes of the Ricette tab besides recipe ids.
enum RecipesRoute: Hashable {
    case globe
    case worldStats
    case place(String)
}

/// The world of your recipes: a satellite globe that turns by itself, a
/// glass bubble with flag and count on every country (Italian regions when
/// you zoom on Italy), tap to fly there and see the recipes.
struct GlobeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let farDistance: Double = 26_000_000
    @State private var position: MapCameraPosition = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: 28, longitude: 12),
                                                                      distance: GlobeView.farDistance, heading: 0, pitch: 0))
    @State private var distance: Double = GlobeView.farDistance
    @State private var center = CLLocationCoordinate2D(latitude: 28, longitude: 12)
    @State private var spinning = true
    @State private var spinTask: Task<Void, Never>?
    @State private var selected: PlaceStat?

    private var countries: [PlaceStat] { WorldStats.countries(model.data.recipes) }
    private var regions: [PlaceStat] { WorldStats.regions(model.data.recipes) }

    /// Zoomed on Italy: regions instead of the Italy bubble.
    private var showRegions: Bool {
        distance < 2_600_000 && (34...48).contains(center.latitude) && (4...21).contains(center.longitude) && !regions.isEmpty
    }

    var body: some View {
        let places = showRegions ? countries.filter { $0.id != "IT" } + regions : countries
        Map(position: $position, interactionModes: .all) {
            ForEach(places) { p in
                Annotation(p.name, coordinate: CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude), anchor: .center) {
                    PlaceBubble(place: p, isSelected: selected?.id == p.id, maxCount: places.map(\.recipes.count).max() ?? 1)
                        .onTapGesture { focus(p) }
                }
                .annotationTitles(.hidden)
            }
        }
        .mapStyle(.imagery(elevation: .realistic))
        .mapControls { MapCompass() }
        // Only the map goes under the tab bar: the overlays stay in the safe area.
        .ignoresSafeArea(edges: .bottom)
        .onMapCameraChange(frequency: .onEnd) { ctx in
            distance = ctx.camera.distance
            center = ctx.camera.centerCoordinate
        }
        .simultaneousGesture(DragGesture(minimumDistance: 6).onChanged { _ in stopSpin() })
        .simultaneousGesture(MagnifyGesture().onChanged { _ in stopSpin() })
        .animation(.m3Spatial, value: showRegions)
        .overlay(alignment: .top) { header(countries) }
        .overlay(alignment: .bottom) { if selected == nil { chips(countries) } }
        .navigationTitle("Il mondo in cucina")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { spinning ? stopSpin() : resetAndSpin() } label: {
                    Image(systemName: spinning ? "pause.fill" : "globe.europe.africa.fill")
                }
                .accessibilityLabel(spinning ? "Ferma la rotazione" : "Torna al globo")
                NavigationLink(value: RecipesRoute.worldStats) { Image(systemName: "chart.bar.xaxis") }
                    .accessibilityLabel("Statistiche per stato")
            }
        }
        .sheet(item: $selected, onDismiss: { selected = nil }) { place in
            PlaceRecipesSheet(place: place) { id in
                selected = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    model.recipesPath.append(id)
                }
            }
            .presentationDetents([.fraction(0.42), .large])
            .presentationBackgroundInteraction(.enabled(upThrough: .fraction(0.42)))
            .presentationCornerRadius(32)
        }
        .onAppear { if spinning { startSpin() } }
        .onDisappear { spinTask?.cancel() }
    }

    // MARK: Overlays

    private func header(_ countries: [PlaceStat]) -> some View {
        let recipes = countries.reduce(0) { $0 + $1.recipes.count }
        let cooked = countries.filter(\.cooked).count
        return HStack(spacing: 16) {
            stat("\(countries.count)", countries.count == 1 ? "paese" : "paesi")
            stat("\(recipes)", recipes == 1 ? "ricetta" : "ricette")
            stat("\(cooked)", "cucinati")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 10)
        .glassEffect(.regular, in: Capsule())
        .padding(.top, 8)
        .overlay(alignment: .bottom) {
            if countries.isEmpty {
                Text("Aggiungi lo stato alle ricette (Modifica › Origine) per vederle sul globo.")
                    .font(.m3LabelLarge)
                    .multilineTextAlignment(.center)
                    .padding(14)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .padding(.horizontal, 24)
                    .offset(y: 90)
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.m3TitleLarge).monospacedDigit().contentTransition(.numericText())
            Text(label).font(.m3LabelSmall).foregroundStyle(.secondary)
        }
    }

    private func chips(_ countries: [PlaceStat]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(countries.prefix(12)) { p in
                    Button { focus(p) } label: {
                        HStack(spacing: 6) {
                            Text(p.flag)
                            Text(p.name).font(.m3LabelLarge)
                            Text("\(p.recipes.count)").font(.m3LabelLarge).monospacedDigit().foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                    .glassEffect(.regular.interactive(), in: Capsule())
                }
            }
            .padding(.horizontal, 16)
        }
        .padding(.bottom, 12)
    }

    // MARK: Camera

    private func focus(_ p: PlaceStat) {
        stopSpin()
        let isRegion = p.id.hasPrefix("IT-")
        let d: Double = isRegion ? 450_000 : (p.id == "IT" ? 1_700_000 : 3_200_000)
        let camera = MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: p.latitude - (isRegion ? 0.9 : 4), longitude: p.longitude),
                               distance: d, heading: 0, pitch: isRegion ? 35 : 25)
        withAnimation(reduceMotion ? .easeInOut(duration: 0.3) : .easeInOut(duration: 1.8)) { position = .camera(camera) }
        selected = p
    }

    private func resetAndSpin() {
        selected = nil
        withAnimation(.easeInOut(duration: 1.5)) {
            position = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: 28, longitude: center.longitude),
                                         distance: Self.farDistance, heading: 0, pitch: 0))
        }
        spinning = true
        startSpin(after: 1.6)
    }

    /// Slow rotation: the camera moves east 30° every 6 s (linear segments).
    private func startSpin(after delay: Double = 0.8) {
        guard !reduceMotion else { spinning = false; return }
        spinTask?.cancel()
        spinning = true
        spinTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            var lon = center.longitude
            while !Task.isCancelled && spinning {
                lon += 30
                if lon > 180 { lon -= 360 }
                withAnimation(.linear(duration: 6)) {
                    position = .camera(MapCamera(centerCoordinate: CLLocationCoordinate2D(latitude: 28, longitude: lon),
                                                 distance: Self.farDistance, heading: 0, pitch: 0))
                }
                try? await Task.sleep(for: .seconds(6))
            }
        }
    }

    private func stopSpin() {
        guard spinning else { return }
        spinning = false
        spinTask?.cancel()
    }
}

/// Glass bubble with flag and number of recipes (bigger with more recipes).
struct PlaceBubble: View {
    @Environment(\.m3) private var m3
    let place: PlaceStat
    let isSelected: Bool
    let maxCount: Int
    @State private var pulse = false

    var body: some View {
        let share = Double(place.recipes.count) / Double(max(1, maxCount))
        let scale = 0.85 + 0.45 * share
        VStack(spacing: 3) {
            HStack(spacing: 5) {
                Text(place.id.hasPrefix("IT-") ? "📍" : place.flag).font(.system(size: 20 * scale))
                Text("\(place.recipes.count)")
                    .font(.system(size: 15 * scale, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                if place.id.hasPrefix("IT-") {
                    Text(place.name).font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                }
            }
            .padding(.horizontal, 10 * scale)
            .padding(.vertical, 6 * scale)
            .glassEffect(.regular.tint((place.cooked ? m3.primary : Color.black).opacity(0.45)).interactive(), in: Capsule())
            .overlay(Capsule().strokeBorder(isSelected ? Color.white : .clear, lineWidth: 2))
            Circle()
                .fill(place.cooked ? m3.primary : .white)
                .frame(width: 7, height: 7)
                .shadow(color: (place.cooked ? m3.primary : .white).opacity(0.9), radius: pulse ? 8 : 3)
        }
        .scaleEffect(isSelected ? 1.15 : 1)
        .animation(.m3Spatial, value: isSelected)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) { pulse = true }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(place.name): \(place.recipes.count) ricette")
        .accessibilityAddTraits(.isButton)
    }
}

/// Recipes of a country or region (sheet over the globe, or pushed).
struct PlaceRecipesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    let place: PlaceStat
    let onOpen: (UUID) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center, spacing: 12) {
                    Text(place.flag).font(.system(size: 44))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(place.name).font(.m3HeadlineSmall)
                        Text(subtitle).font(.m3LabelMedium).foregroundStyle(m3.onSurfaceVariant)
                    }
                    Spacer()
                    if let r = place.averageRating { StarsLabel(rating: Int(r.rounded())) }
                }
                .padding(.top, 18)
                ForEach(place.recipes.compactMap { model.recipe($0) }) { r in
                    Button { onOpen(r.id) } label: { RecipeRow(recipe: r) }
                        .buttonStyle(PressableStyle())
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
    }

    private var subtitle: String {
        var parts = ["\(place.recipes.count) \(place.recipes.count == 1 ? "ricetta" : "ricette")"]
        parts.append(place.cooked ? "cucinate \(place.timesCooked) volte" : "mai cucinate")
        if let d = place.firstCooked { parts.append("prima volta \(d.formatted(.dateTime.day().month(.abbreviated).year()))") }
        return parts.joined(separator: " · ")
    }
}
