import Foundation

@main
enum Tests {
    static func main() throws {
        let samples = PreviewFixtures.items(chinese: true)
        let now = Date.distantFuture
        let fresh = try Plan(samples, saved: Manifest(), catalog: [], now: now)
        let all = try fresh.missing(from: [])
        precondition(all.count == 37 && fresh.newLists.count == 4)
        let catalog = fresh.newLists.enumerated().map { ListInfo(name: $1, id: "list-\($0)", writableLocalSource: "local") }
        let lists = Dictionary(uniqueKeysWithValues: catalog.map { ($0.name, $0.id) })
        let records = Dictionary(uniqueKeysWithValues: samples.map { ($0.id, $0.id) })
        let saved = Manifest(lists: lists, records: records)
        let rows = samples.map { (listID: lists[$0.list]!, item: $0) }
        let existing = try Plan(samples, saved: saved, catalog: catalog, now: now)
        let none = try existing.missing(from: rows)
        precondition(none.isEmpty && existing.newLists.isEmpty)

        let oldNames = Set(samples.prefix(27).map(\.list))
        let partial = Manifest(lists: lists.filter { oldNames.contains($0.key) },
                               records: records.filter { $0.key <= "27" })
        let previous = try Plan(samples, saved: partial, catalog: catalog.filter { oldNames.contains($0.name) }, now: now)
        let more = try previous.missing(from: Array(rows.prefix(27)))
        precondition(previous.newLists.count == 1 && more.map(\.id) == samples.dropFirst(27).map(\.id))

        func rejects<T>(_ attempt: @autoclosure () throws -> T) throws {
            do { _ = try attempt(); fatalError("Unsafe plan accepted") }
            catch is Stop {}
        }
        try rejects(Plan(samples, saved: Manifest(), catalog: catalog, now: now))
        try rejects(Plan(samples, saved: saved, catalog: catalog + [catalog[0]], now: now))
        for source in [nil, "another"] {
            var unsafe = catalog
            unsafe[0] = ListInfo(name: catalog[0].name, id: catalog[0].id, writableLocalSource: source)
            try rejects(Plan(samples, saved: saved, catalog: unsafe, now: now))
        }
        var broken = saved
        broken.records["01"] = broken.records["02"]
        try rejects(Plan(samples, saved: broken, catalog: catalog, now: now))
        try rejects(existing.missing(from: rows + [rows[0]]))
        try rejects(existing.missing(from: Array(rows.dropFirst())))
        try rejects(previous.missing(from: rows))
        var changed = rows
        changed[0].item.creationDate = nil
        let unchanged = try existing.missing(from: changed)
        precondition(unchanged.isEmpty)
        changed[0].item.notes = "Changed"
        try rejects(existing.missing(from: changed))
        changed = rows
        changed[2].item.rules[0].count += 1
        try rejects(existing.missing(from: changed))
        changed = rows
        changed[0].listID = "foreign"
        try rejects(existing.missing(from: changed))
        var unsafeAlarm = samples
        unsafeAlarm[0].alarms = ["09:00"]
        try rejects(Plan(unsafeAlarm, saved: saved, catalog: catalog, now: now))
        try rejects(Plan(samples, saved: saved, catalog: catalog, now: Date.distantPast))
        print("PASS: offline plans, idempotence, ownership, field conflicts and alarm safety.")
    }
}
