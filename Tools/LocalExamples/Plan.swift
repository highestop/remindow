import Foundation

// Retain the two dictionaries used by the original local importer.
struct Manifest: Codable {
    var lists: [String: String] = [:]   // Fixture list name -> calendar identifier
    var records: [String: String] = [:] // Fixture number -> reminder identifier
}

struct ListInfo {
    let name: String
    let id: String
    let writableLocalSource: String?
}

enum Stop: Error {
    case invalidFixtures, unsafeAlarm, invalidManifest, listConflict, unknownRecord, missingRecord
    case changedFields(String, [String])
    case permission, fetchFailed, busy, incomplete
}

struct Plan {
    let samples: [ReminderItem]
    let names: Set<String>
    let saved: Manifest
    let newLists: [String]
    let alerts: [String: Date]

    init(_ samples: [ReminderItem], saved: Manifest, catalog: [ListInfo], now: Date) throws {
        let names = Set(samples.map(\.list))
        let numbers = Set(samples.map(\.id))
        guard !samples.isEmpty, numbers.count == samples.count,
              samples.allSatisfy({ $0.list.hasPrefix("AER 测试 · ") && $0.title.hasPrefix($0.id + " · ") &&
                  $0.account.isEmpty && $0.isCompleted == ($0.completionDate != nil) }) else { throw Stop.invalidFixtures }
        var alerts: [String: Date] = [:]
        for item in samples {
            if let date = PreviewFixtures.alarmDate(for: item.id) {
                guard item.isCompleted, item.alarms.count == 1, date < now else { throw Stop.unsafeAlarm }
                alerts[item.id] = date
            } else if !item.alarms.isEmpty {
                throw Stop.unsafeAlarm
            }
        }
        guard Set(saved.lists.keys).isSubset(of: names), Set(saved.records.keys).isSubset(of: numbers),
              [saved.lists, saved.records].allSatisfy({
                  Set($0.values).count == $0.count && !$0.values.contains("")
              }) else { throw Stop.invalidManifest }

        // Never adopt a list by name. Validate ownership before fetching any reminders.
        var sources = Set<String>()
        for name in names {
            let matches = catalog.filter { $0.name == name }
            if let id = saved.lists[name] {
                guard matches.count == 1, matches[0].id == id,
                      let source = matches[0].writableLocalSource else { throw Stop.listConflict }
                sources.insert(source)
            } else if !matches.isEmpty { throw Stop.listConflict }
        }
        guard sources.count <= 1 else { throw Stop.listConflict }
        self.samples = samples
        self.names = names
        self.saved = saved
        self.newLists = names.subtracting(saved.lists.keys).sorted()
        self.alerts = alerts
    }

    func missing(from rows: [(listID: String, item: ReminderItem)]) throws -> [ReminderItem] {
        var seen = Set<String>()
        for (listID, actual) in rows {
            guard let id = saved.records.first(where: { $0.value == actual.id })?.key,
                  seen.insert(id).inserted, let sample = samples.first(where: { $0.id == id }),
                  saved.lists[sample.list] == listID, actual.list == sample.list, actual.account.isEmpty,
                  actual.title == sample.title else { throw Stop.unknownRecord }
            var changes: [String] = []
            if !sameDeadline(actual.due, sample.due) { changes.append("due") }
            if !actual.rules.elementsEqual(sample.rules, by: sameRule) { changes.append("repeat") }
            if actual.priority != sample.priority { changes.append("priority") }
            if actual.notes != sample.notes { changes.append("notes") }
            if actual.url != sample.url { changes.append("url") }
            if actual.location != sample.location { changes.append("location") }
            if actual.alarms != sample.alarms { changes.append("alerts") }
            if actual.isCompleted != sample.isCompleted || actual.completionDate != sample.completionDate {
                changes.append("completion")
            }
            if !changes.isEmpty { throw Stop.changedFields(id, changes) }
        }
        guard seen.count == saved.records.count else { throw Stop.missingRecord }
        return samples.filter { !seen.contains($0.id) }
    }

    // Ignore EventKit's calendar metadata and implicit zero seconds.
    private func sameDeadline(_ a: DateComponents?, _ b: DateComponents?) -> Bool {
        guard let a, let b else { return a == nil && b == nil }
        return a.year == b.year && a.month == b.month && a.day == b.day && a.timeZone == b.timeZone &&
            a.hour == b.hour && a.minute == b.minute && (a.second ?? 0) == (b.second ?? 0)
    }

    private func sameRule(_ a: RepeatRule, _ b: RepeatRule) -> Bool {
        a.frequency == b.frequency && a.interval == b.interval &&
            a.weekdays.elementsEqual(b.weekdays) { $0.day == $1.day && $0.ordinal == $1.ordinal } &&
            a.monthDays == b.monthDays && a.months == b.months && a.weeks == b.weeks &&
            a.yearDays == b.yearDays && a.positions == b.positions && a.firstWeekday == b.firstWeekday &&
            a.end == b.end && a.count == b.count
    }
}
