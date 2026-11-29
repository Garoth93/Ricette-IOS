import SwiftUI
import UIKit
import UniformTypeIdentifiers
import RicettarioCore

/// "Importa ricetta": copy a ready prompt for any AI (ChatGPT, Claude,
/// Gemini…), give it a screenshot, a photo or a link, paste back its JSON
/// answer (or pick the file). The recipe opens in the editor to be checked.
struct ImportRecipeView: View {
    var initialText = ""
    @Environment(AppModel.self) private var model
    @Environment(\.m3) private var m3
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var result: RecipeImport.Result?
    @State private var error: String?
    @State private var showPrompt = false
    @State private var pickingFile = false
    @State private var editing: RecipeDraft?
    @State private var copied = false
    /// Text of the last parse: editing it hides the old preview.
    @State private var parsedText = ""

    var body: some View {
        NavigationStack {
            Form {
                howToSection
                promptSection
                pasteSection
                if let error {
                    Section { Label(error, systemImage: "exclamationmark.triangle.fill").foregroundStyle(m3.error) }
                }
                if let result { previewSection(result) }
            }
            .navigationTitle("Importa ricetta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Chiudi") { dismiss() } } }
            .fileImporter(isPresented: $pickingFile, allowedContentTypes: [.json, .plainText, .text, .ricetta]) { res in
                guard case .success(let url) = res else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                guard let data = try? Data(contentsOf: url), let s = String(data: data, encoding: .utf8) else {
                    error = "Non riesco a leggere il file."
                    return
                }
                if let share = try? RecipeShareFile.decode(data) {
                    dismiss()
                    model.pendingShare = PendingShare(file: share)
                    return
                }
                text = s
                parse()
            }
            .sheet(item: $editing) { draft in
                RecipeEditorView(draft: draft) { dismiss() }
            }
            .onAppear {
                if text.isEmpty, !initialText.isEmpty {
                    text = initialText
                    parse()
                }
            }
        }
    }

    private var howToSection: some View {
        Section {
            step(1, "Copia il prompt qui sotto.")
            step(2, "Aprilo in un'app di intelligenza artificiale (ChatGPT, Claude, Gemini…), incollalo e aggiungi lo screenshot, la foto del libro, il testo o il link della ricetta.")
            step(3, "Copia la risposta dell'IA (il blocco JSON) oppure salva il file che ti dà.")
            step(4, "Torna qui e tocca «Incolla» o «Scegli un file»: controlli la ricetta nell'editor e la salvi.")
        } header: {
            Text("Come funziona")
        }
    }

    private func step(_ n: Int, _ s: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").font(.m3LabelLarge).foregroundStyle(m3.onPrimaryContainer)
                .frame(width: 26, height: 26).background(m3.primaryContainer, in: Circle())
            Text(s).font(.m3BodyMedium)
        }
    }

    private var promptSection: some View {
        Section {
            Button {
                UIPasteboard.general.string = RecipeImport.aiPrompt
                copied = true
                model.show("Prompt copiato", icon: "doc.on.doc.fill")
            } label: {
                Label(copied ? "Prompt copiato ✓" : "Copia il prompt", systemImage: "doc.on.doc")
                    .font(.headline)
            }
            ShareLink(item: RecipeImport.aiPrompt) {
                Label("Apri il prompt in un'altra app", systemImage: "square.and.arrow.up")
            }
            DisclosureGroup("Vedi il prompt", isExpanded: $showPrompt) {
                Text(RecipeImport.aiPrompt)
                    .font(.system(.caption, design: .monospaced))
                    .textSelection(.enabled)
            }
        } header: {
            Text("1 · Prompt per l'IA")
        } footer: {
            Text("Un link funziona solo con le IA che possono aprire le pagine web; con uno screenshot va sempre bene.")
        }
    }

    private var pasteSection: some View {
        Section {
            HStack(spacing: 10) {
                PasteButton(payloadType: String.self) { strings in
                    guard let s = strings.first else { return }
                    Task { @MainActor in
                        text = s
                        parse()
                    }
                }
                .buttonBorderShape(.capsule)
                Button { pickingFile = true } label: { Label("Scegli un file", systemImage: "folder") }
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.capsule)
            }
            TextEditor(text: $text)
                .font(.system(.caption, design: .monospaced))
                .frame(minHeight: 120)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("…oppure incolla qui la risposta dell'IA").font(.caption).foregroundStyle(m3.onSurfaceVariant)
                            .padding(.top, 8).padding(.leading, 5).allowsHitTesting(false)
                    }
                }
                .onChange(of: text) { _, new in
                    if new != parsedText {
                        result = nil
                        error = nil
                    }
                }
            if !text.isEmpty, result == nil {
                Button { parse() } label: { Label("Leggi la ricetta", systemImage: "wand.and.stars") }
            }
        } header: {
            Text("2 · Risposta dell'IA")
        }
    }

    private func previewSection(_ r: RecipeImport.Result) -> some View {
        Section {
            HStack(spacing: 12) {
                Text(r.recipe.emoji).font(.system(size: 36))
                    .frame(width: 56, height: 56)
                    .background(m3.primaryContainer, in: CookieShape())
                VStack(alignment: .leading, spacing: 3) {
                    Text(r.recipe.displayTitle).font(.m3TitleMedium)
                    Text("\(peopleText(Double(r.recipe.servings))) · \(r.recipe.ingredients.count) ingredienti · \(r.recipe.steps.count) passaggi")
                        .font(.m3BodySmall).foregroundStyle(m3.onSurfaceVariant)
                }
            }
            if !r.recipe.ingredients.isEmpty {
                let s = ScaleSession(recipe: r.recipe)
                ForEach(s.ingredients.prefix(6)) { i in
                    HStack {
                        Text(i.ingredient.name)
                        if i.ingredient.catalogID == nil {
                            Image(systemName: "sparkle").font(.caption2).foregroundStyle(m3.tertiary)
                                .accessibilityLabel("non presente nell'elenco ingredienti")
                        }
                        Spacer()
                        Text(i.amountText(model.prefs)).foregroundStyle(m3.onSurfaceVariant).monospacedDigit()
                    }
                    .font(.m3BodyMedium)
                }
                if r.recipe.ingredients.count > 6 {
                    Text("e altri \(r.recipe.ingredients.count - 6)…").font(.caption).foregroundStyle(m3.onSurfaceVariant)
                }
            }
            ForEach(r.warnings, id: \.self) { w in
                Label(w, systemImage: "exclamationmark.circle").font(.footnote).foregroundStyle(m3.warning)
            }
            Button {
                editing = RecipeDraft(recipe: r.recipe)
            } label: {
                Label("Apri nell'editor e salva", systemImage: "square.and.pencil").font(.headline)
            }
        } header: {
            Text("3 · Controlla")
        } footer: {
            Text("Gli ingredienti con ✦ non sono nel tuo elenco: li trovi comunque nella ricetta; se vuoi, aggiungili in Ingredienti per riusarli.")
        }
    }

    private func parse() {
        parsedText = text
        error = nil
        result = nil
        do {
            result = try RecipeImport.parse(text, pool: model.pool, cupML: model.prefs.cupML)
        } catch let e as RecipeImport.ImportError {
            error = e.errorDescription
        } catch {
            self.error = error.localizedDescription
        }
    }
}
