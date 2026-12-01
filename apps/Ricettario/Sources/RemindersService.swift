import EventKit
import Foundation
import RicettarioCore

/// Sends the shopping list to Apple Reminders, in a list (default
/// "Spesa") that the user can share with family in the Reminders app.
enum RemindersService {
    static let listNameKey = "reminders.listName"
    static var listName: String {
        let s = UserDefaults.standard.string(forKey: listNameKey)?.trimmingCharacters(in: .whitespaces) ?? ""
        return s.isEmpty ? "Spesa" : s
    }

    enum Failure: Error, LocalizedError {
        case denied
        case noSource

        var errorDescription: String? {
            switch self {
            case .denied: return "Ricettario non ha accesso a Promemoria: consentilo in Impostazioni › App › Ricettario › Promemoria."
            case .noSource: return "Non trovo un account per i Promemoria (attiva Promemoria in iCloud)."
            }
        }
    }

    /// Adds the titles not already in the list (as incomplete reminders).
    static func export(_ titles: [String]) async throws -> (added: Int, list: String) {
        let store = EKEventStore()
        guard try await store.requestFullAccessToReminders() else { throw Failure.denied }
        let name = listName
        let calendar = try list(named: name, in: store)
        let existing = await incompleteTitles(in: calendar, store: store)
        let toAdd = ReminderExport.toAdd(titles, existing: existing)
        for t in toAdd {
            let r = EKReminder(eventStore: store)
            r.title = t
            r.calendar = calendar
            r.notes = "Da Ricettario"
            try store.save(r, commit: false)
        }
        if !toAdd.isEmpty { try store.commit() }
        return (toAdd.count, name)
    }

    private static func list(named name: String, in store: EKEventStore) throws -> EKCalendar {
        if let c = store.calendars(for: .reminder).first(where: { $0.title.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }) {
            return c
        }
        let c = EKCalendar(for: .reminder, eventStore: store)
        c.title = name
        guard let source = store.defaultCalendarForNewReminders()?.source
                ?? store.sources.first(where: { $0.sourceType == .calDAV })
                ?? store.sources.first(where: { $0.sourceType == .local }) else { throw Failure.noSource }
        c.source = source
        try store.saveCalendar(c, commit: true)
        return c
    }

    private static func incompleteTitles(in calendar: EKCalendar, store: EKEventStore) async -> [String] {
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: [calendar])
        return await withCheckedContinuation { cont in
            store.fetchReminders(matching: predicate) { reminders in
                cont.resume(returning: (reminders ?? []).compactMap { $0.title })
            }
        }
    }
}

