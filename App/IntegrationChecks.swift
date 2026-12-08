#if DEBUG
import AppKit
import EventKit
import Foundation

// This opt-in harness only operates on its own test lists or explicitly recorded fixture lists.
@MainActor
enum IntegrationChecks {
    private static var didRun = false
    private static let fixtureIdentifier = "apple-event-reminder.design-fixture"

    private static var version: String {
        let release = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "未知"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "未知"
        return "\(release) (\(build))"
    }

    static func runIfRequested(store: ReminderStore) async {
        let arguments = ProcessInfo.processInfo.arguments
        guard !didRun else { return }
        for (flag, removing) in [("--design-fixture", false), ("--remove-design-fixture", true)] {
            if let index = arguments.firstIndex(of: flag), arguments.count > index + 1 {
                didRun = true
                await runDesignFixture(store: store, url: URL(fileURLWithPath: arguments[index + 1]), removing: removing)
                return
            }
        }
        guard !didRun, let index = arguments.firstIndex(of: "--integration-check"), arguments.count > index + 1 else { return }
        didRun = true
        var steps: [String] = []
        var failures: [String] = []
        await store.requestAccess()
        do { try await perform(store: store, steps: &steps, failures: &failures) }
        catch { failures.append(error.localizedDescription) }
        await store.refresh()
        let report: [String: Any] = ["version": version, "timestamp": ISO8601DateFormatter().string(from: Date()),
                                    "passed": failures.isEmpty, "checks": steps, "failures": failures]
        do {
            let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: URL(fileURLWithPath: arguments[index + 1]), options: .atomic)
        } catch { store.errorMessage = "无法写入验证结果：\(error.localizedDescription)" }
        if !failures.isEmpty { store.errorMessage = "系统读写验证未通过：\(failures.joined(separator: "；"))" }
    }

    private struct OwnedList: Codable {
        let id: String
        let title: String
    }

    private struct FixtureManifest: Codable {
        let fixture: String
        let token: String
        let createdAt: String
        var version: String
        var status = "creating"
        var ownedLists: [OwnedList] = []
        var reminderCount = 0
        var cleanup: [String: String] = [:]
        var failures: [String] = []
        var updatedAt = ISO8601DateFormatter().string(from: Date())
    }

    private static func write(_ manifest: FixtureManifest, to url: URL) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(manifest).write(to: url, options: .atomic)
    }

    private static func validate(_ manifest: FixtureManifest) throws {
        let token = manifest.token
        let expectedTitles = Set(["设计验证 · 工作 \(token)", "设计验证 · 生活 \(token)"])
        guard manifest.fixture == fixtureIdentifier,
              token.count == 8, token.allSatisfy({ $0.isHexDigit }),
              manifest.ownedLists.count <= 2,
              Set(manifest.ownedLists.map(\.id)).count == manifest.ownedLists.count,
              manifest.ownedLists.allSatisfy({ !$0.id.isEmpty && expectedTitles.contains($0.title) }) else {
            throw ReminderFailure(message: "不是本程序创建的有效视觉验证清单，未删除任何列表。")
        }
    }

    private static func removeOwnedLists(store: ReminderStore, manifest: inout FixtureManifest) async {
        for owned in manifest.ownedLists {
            guard let current = store.eventStore.calendar(withIdentifier: owned.id) else {
                manifest.cleanup[owned.id] = "alreadyAbsent"
                continue
            }
            guard current.title == owned.title,
                  store.eventStore.calendars(for: .reminder).contains(where: { $0.calendarIdentifier == owned.id }) else {
                manifest.cleanup[owned.id] = "skippedNameOrTypeMismatch"
                manifest.failures.append("列表名称或类型已改变，保留未删：\(owned.title)")
                continue
            }
            do {
                try await store.deleteList(ReminderStore.snapshot(current))
                manifest.cleanup[owned.id] = "removed"
            } catch {
                manifest.cleanup[owned.id] = "failed"
                manifest.failures.append("清理 \(owned.title) 失败：\(error.localizedDescription)")
            }
        }
    }

    private static func runDesignFixture(store: ReminderStore, url: URL, removing: Bool) async {
        do {
            if removing {
                var manifest = try JSONDecoder().decode(FixtureManifest.self, from: Data(contentsOf: url))
                try validate(manifest)
                await store.requestAccess()
                manifest.version = version
                manifest.failures = []
                if store.permissionGranted {
                    await removeOwnedLists(store: store, manifest: &manifest)
                } else {
                    manifest.failures.append("未获得提醒事项权限，未清理视觉验证数据。")
                }
                manifest.status = manifest.failures.isEmpty ? "cleaned" : "cleanupIncomplete"
                manifest.updatedAt = ISO8601DateFormatter().string(from: Date())
                try write(manifest, to: url)
                if !manifest.failures.isEmpty {
                    store.errorMessage = manifest.failures.joined(separator: "；")
                }
            } else {
                guard !FileManager.default.fileExists(atPath: url.path) else {
                    throw ReminderFailure(message: "视觉验证清单已存在，请先清理该轮数据，或使用新的清单路径。")
                }
                let token = String(UUID().uuidString.prefix(8))
                var manifest = FixtureManifest(fixture: fixtureIdentifier, token: token,
                    createdAt: ISO8601DateFormatter().string(from: Date()), version: version)
                // Verify the manifest is writable before creating any system data.
                try write(manifest, to: url)
                do {
                    await store.requestAccess()
                    guard store.permissionGranted else { throw ReminderFailure(message: "未获得提醒事项权限。") }
                    for (name, color) in [("工作", "#3478D4"), ("生活", "#4C9A77")] {
                        let title = "设计验证 · \(name) \(token)"
                        let priorIDs = Set(store.eventStore.calendars(for: .reminder).map(\.calendarIdentifier))
                        try await store.saveList(original: nil, title: title, colorHex: color)
                        guard let list = store.eventStore.calendars(for: .reminder).first(where: {
                            $0.title == title && !priorIDs.contains($0.calendarIdentifier)
                        }) else { throw ReminderFailure(message: "无法回读本次新建的视觉验证列表。") }
                        manifest.ownedLists.append(OwnedList(id: list.calendarIdentifier, title: title))
                        try write(manifest, to: url)
                    }
                    try await populateDesignFixture(store: store, manifest: &manifest)
                    manifest.status = "ready"
                } catch {
                    manifest.failures.append(error.localizedDescription)
                    // A failed creation rolls back only lists whose ownership was recorded above.
                    await removeOwnedLists(store: store, manifest: &manifest)
                    manifest.status = "failed"
                    store.errorMessage = "视觉验证数据创建失败：\(manifest.failures.joined(separator: "；"))"
                }
                manifest.updatedAt = ISO8601DateFormatter().string(from: Date())
                try write(manifest, to: url)
            }
        } catch {
            store.errorMessage = "视觉验证未完成：\(error.localizedDescription)"
        }
        await store.refresh()
    }

    private static func populateDesignFixture(store: ReminderStore, manifest: inout FixtureManifest) async throws {
        let calendar = Calendar(identifier: .gregorian)
        let today = Day(Date()).date
        func day(_ offset: Int) -> Day { Day(calendar.date(byAdding: .day, value: offset, to: today)!) }
        let fixtures: [(list: Int, title: String, notes: String, kind: ScheduleKind, start: Int, due: Int, completed: Bool)] = [
            (0, "确认首页设计方案", "", .single, 0, 0, false),
            (1, "预约年度体检", "", .single, 0, 0, false),
            (0, "准备产品演示", "梳理核心使用场景，准备演示数据。最后预留时间检查投屏与现场网络。", .range, -3, 0, false),
            (0, "提交本月报销", "", .range, -4, 2, false),
            (1, "整理旅行计划", "", .range, 0, 3, false),
            (1, "读完一本书", "", .range, -6, 7, false),
            (0, "准备下季度工作计划", "", .range, 3, 10, false),
            (1, "预约周末的牙科检查", "", .single, 4, 4, false),
            (0, "补交项目周报", "", .range, -5, -1, false),
            (1, "整理家里的旧照片，挑选值得打印的旅行与家庭合影", "", .unscheduled, 0, 0, false),
            (0, "整理上周会议纪要", "", .single, -2, -2, true)
        ]
        for fixture in fixtures {
            let listID = manifest.ownedLists[fixture.list].id
            try await store.save(original: nil, title: fixture.title, notes: fixture.notes, calendarID: listID,
                                 kind: fixture.kind, start: day(fixture.start), due: day(fixture.due))
            manifest.reminderCount += 1
            if fixture.completed {
                guard let item = store.items.first(where: { $0.calendarID == listID && $0.title == fixture.title }) else {
                    throw ReminderFailure(message: "无法回读待完成的视觉验证事项。")
                }
                try await store.setCompleted(item, completed: true)
            }
        }
    }

    private static func perform(store: ReminderStore, steps: inout [String], failures: inout [String]) async throws {
        guard store.permissionGranted else { throw ReminderFailure(message: "未获得提醒事项权限。") }
        let token = "AER 验证 \(UUID().uuidString.prefix(8))"
        var createdLists: [String] = []
        defer {
            for id in createdLists {
                if let list = store.eventStore.calendar(withIdentifier: id) {
                    do { try store.eventStore.removeCalendar(list, commit: true) }
                    catch { failures.append("测试列表清理失败：\(error.localizedDescription)") }
                }
            }
            if failures.isEmpty { steps.append("Removed all test lists and reminders created during the run") }
        }
        func require(_ condition: Bool, _ message: String) throws {
            if !condition { throw ReminderFailure(message: message) }
        }
        let calendar = Calendar(identifier: .gregorian)
        func day(_ offset: Int) -> Day { Day(calendar.date(byAdding: .day, value: offset, to: Date())!) }
        func item(_ title: String, in listID: String) throws -> ReminderItem {
            guard let item = store.items.first(where: { $0.title == title && $0.calendarID == listID }) else {
                throw ReminderFailure(message: "保存后未找到测试事项：\(title)")
            }
            return item
        }

        try await store.saveList(original: nil, title: token, colorHex: "#007AFF")
        guard let list = store.lists.first(where: { $0.title == token }) else { throw ReminderFailure(message: "无法回读新建列表。") }
        createdLists.append(list.id)
        steps.append("Created a reminder list through the system API and read it back")

        try await store.save(original: nil, title: "单日", notes: "", calendarID: list.id, kind: .single, start: day(0), due: day(0))
        let single = try item("单日", in: list.id)
        try require(single.start == day(0) && single.due == day(0), "单日开始与截止日期回读不一致。")
        try require(single.status(on: day(-1)) == .future && single.status(on: day(0)) == .focus && single.status(on: day(1)) == .overdue, "单日边界分类错误。")
        steps.append("Wrote and read back a single-day reminder and verified status before, on, and after its date")

        let clocked = EKReminder(eventStore: store.eventStore)
        clocked.calendar = store.eventStore.calendar(withIdentifier: list.id)!
        clocked.title = "具体时刻"
        var startClock = day(1).components
        startClock.hour = 8
        startClock.minute = 15
        startClock.timeZone = .current
        clocked.startDateComponents = startClock
        var dueClock = day(3).components
        dueClock.hour = 13
        dueClock.minute = 45
        dueClock.second = 23
        dueClock.timeZone = .current
        clocked.dueDateComponents = dueClock
        try store.eventStore.save(clocked, commit: true)
        await store.refresh()
        let timed = try item("具体时刻", in: list.id)
        guard let initialTime = timed.dueTime, initialTime.hour == 13, initialTime.minute == 45 else {
            throw ReminderFailure(message: "无法读取系统提醒的具体截止时刻。")
        }
        func readSystemStart() throws -> DateComponents? {
            guard let record = store.eventStore.calendarItem(withIdentifier: timed.id) as? EKReminder,
                  record.refresh() else { throw ReminderFailure(message: "无法回读时刻验证记录。") }
            return record.startDateComponents
        }
        let originalStart = try readSystemStart()
        let newTime = ReminderTime(components: DateComponents(hour: 16, minute: 20, second: initialTime.second))!
        func saveClock(_ snapshot: ReminderItem, _ edit: DueTimeChange, notes: String = "") async throws {
            try await store.save(original: snapshot, title: snapshot.title, notes: notes, calendarID: list.id,
                                 kind: snapshot.kind, start: day(1), due: day(3), dueTimeChange: edit)
        }
        try await saveClock(timed, .set(newTime))
        var updated = try item("具体时刻", in: list.id)
        try require(updated.dueTime == newTime && updated.dueTimeZone == timed.dueTimeZone,
                    "修改截止时间后时分、秒或时区不符。")
        try require(try readSystemStart() == originalStart, "修改截止时间改变了独立的开始时刻。")
        try await saveClock(timed, .unchanged, notes: "保留新时间")
        try require(try item("具体时刻", in: list.id).dueTime == newTime, "编辑备注覆盖了最新截止时间。")
        do {
            try await saveClock(timed, .set(nil), notes: timed.notes)
            throw ReminderFailure(message: "未识别截止时刻冲突。")
        } catch let error as ReminderFailure where error.message.contains("已在其他地方修改") {}
        updated = try item("具体时刻", in: list.id)
        try require(updated.requiresTimedDeadline, "未识别需要保留时区的开始时刻。")
        do {
            try await saveClock(updated, .set(nil), notes: updated.notes)
            throw ReminderFailure(message: "未保护带时区的开始时刻。")
        } catch let error as ReminderFailure where error.message.contains("带时区的开始时间") {}
        try require(try readSystemStart() == originalStart, "拒绝取消截止时间后独立开始时刻改变。")
        try require(try item("具体时刻", in: list.id).dueTime == newTime, "拒绝取消截止时间后截止时刻改变。")
        steps.append("Edited a zoned due time, detected conflicts, and protected the independent start time from changes caused by all-day conversion")

        try await store.save(original: nil, title: "普通定时", notes: "", calendarID: list.id,
                             kind: .single, start: day(3), due: day(3), dueTimeChange: .set(newTime))
        let ordinary = try item("普通定时", in: list.id)
        try require(ordinary.dueTime == newTime && !ordinary.requiresTimedDeadline, "普通定时事项的截止设置错误。")
        let startBeforeClearing = (store.eventStore.calendarItem(withIdentifier: ordinary.id) as? EKReminder)?.startDateComponents
        try await store.save(original: ordinary, title: ordinary.title, notes: "", calendarID: list.id,
                             kind: .single, start: day(3), due: day(3), dueTimeChange: .set(nil))
        let allDay = try item("普通定时", in: list.id)
        guard let fresh = store.eventStore.calendarItem(withIdentifier: ordinary.id) as? EKReminder,
              fresh.refresh() else { throw ReminderFailure(message: "普通事项无法回读。") }
        try require(allDay.dueTime == nil && allDay.due == day(3) && fresh.startDateComponents == startBeforeClearing,
                    "取消普通事项的截止时刻后日期或开始时刻改变。")
        let floating = EKReminder(eventStore: store.eventStore)
        floating.calendar = clocked.calendar
        floating.title = "浮动区间"
        startClock.timeZone = nil
        dueClock.timeZone = nil
        floating.startDateComponents = startClock
        floating.dueDateComponents = dueClock
        try store.eventStore.save(floating, commit: true)
        await store.refresh()
        let floatingItem = try item("浮动区间", in: list.id)
        let floatingStart = (store.eventStore.calendarItem(withIdentifier: floatingItem.id) as? EKReminder)?.startDateComponents
        try require(!floatingItem.requiresTimedDeadline && floatingStart?.hour == 8 && floatingStart?.minute == 15,
                    "无法建立浮动开始时刻的测试事项。")
        try await saveClock(floatingItem, .set(nil))
        guard let freshFloating = store.eventStore.calendarItem(withIdentifier: floatingItem.id) as? EKReminder,
              freshFloating.refresh() else { throw ReminderFailure(message: "浮动区间无法回读。") }
        try require(freshFloating.dueDateComponents?.hour == nil && freshFloating.startDateComponents == floatingStart,
                    "取消截止时间改变了浮动区间的开始时刻。")
        steps.append("Set a due time on a standard reminder and restored its all-day state while preserving the start time")

        try await store.save(original: nil, title: "区间", notes: "保留这段备注", calendarID: list.id, kind: .range, start: day(-2), due: day(2))
        let range = try item("区间", in: list.id)
        try require(range.start == day(-2) && range.due == day(2), "系统没有保留独立的开始与截止日期。")
        try require(range.status(on: day(-2)) == .focus && range.status(on: day(2)) == .focus && range.status(on: day(3)) == .overdue, "区间闭区间边界错误。")
        steps.append("Wrote and read back independent start and due dates and verified that both boundary days are included")

        try await store.setCompleted(range, completed: true)
        let completed = try item("区间", in: list.id)
        try require(completed.isCompleted && completed.completionDate != nil, "完成状态未保存。")
        try await store.setCompleted(completed, completed: false)
        try require(try !item("区间", in: list.id).isCompleted, "恢复未完成失败。")
        steps.append("Completed and reopened a reminder through the system API")

        let raw = EKReminder(eventStore: store.eventStore)
        raw.calendar = store.eventStore.calendar(withIdentifier: list.id)!
        raw.title = "  字段保留  "
        raw.notes = "原备注"
        raw.url = URL(string: "https://example.com/aer-check")
        raw.priority = 3
        raw.startDateComponents = day(1).components
        raw.dueDateComponents = day(3).components
        raw.addAlarm(EKAlarm(absoluteDate: calendar.date(byAdding: .year, value: 10, to: Date())!))
        raw.addRecurrenceRule(EKRecurrenceRule(recurrenceWith: .monthly, interval: 1, end: nil))
        try store.eventStore.save(raw, commit: true)
        await store.refresh()
        let baseline = try item("  字段保留  ", in: list.id)
        try await store.save(original: baseline, title: baseline.title, notes: "修改后的备注", calendarID: list.id,
                             kind: baseline.kind, start: baseline.start!, due: baseline.due!)
        guard let preserved = store.eventStore.calendarItem(withIdentifier: baseline.id) as? EKReminder else { throw ReminderFailure(message: "原记录丢失。") }
        try require(preserved.title == baseline.title && preserved.priority == 3 && preserved.url == raw.url && preserved.hasAlarms && preserved.hasRecurrenceRules, "编辑备注时未使用字段发生改变。")
        try require(preserved.startDateComponents.flatMap(Day.init(components:)) == day(1), "编辑备注后开始日期改变。")
        steps.append("Edited the original record while preserving title whitespace, start date, link, priority, alarms, and recurrence rules")

        let externalStore = EKEventStore()
        guard let external = externalStore.calendarItem(withIdentifier: range.id) as? EKReminder else { throw ReminderFailure(message: "独立系统实例无法读取提醒。") }
        external.notes = "另一个客户端修改"
        try externalStore.save(external, commit: true)
        try await store.save(original: range, title: "区间改名", notes: range.notes, calendarID: list.id, kind: .range, start: day(-2), due: day(2))
        try require(try item("区间改名", in: list.id).notes == "另一个客户端修改", "覆盖了其他客户端未冲突的修改。")
        steps.append("Preserved nonconflicting edits from another system client")

        try await store.saveList(original: nil, title: token + " 移动目标", colorHex: "#FF9500")
        guard let destination = store.lists.first(where: { $0.title == token + " 移动目标" }) else { throw ReminderFailure(message: "目标列表未保存。") }
        createdLists.append(destination.id)
        let moved = try item("区间改名", in: list.id)
        try await store.save(original: moved, title: moved.title, notes: moved.notes, calendarID: destination.id, kind: .range, start: day(-2), due: day(2))
        let movedResult = try item("区间改名", in: destination.id)
        try await store.delete(movedResult)
        try require(!store.items.contains(where: { $0.id == movedResult.id }), "删除后事项仍存在。")
        steps.append("Moved a reminder between lists in the same account and deleted it")

        try await store.saveList(original: destination, title: token + " 已改名", colorHex: "#34C759")
        try require(store.lists.contains(where: { $0.id == destination.id && $0.title == token + " 已改名" }), "列表改名失败。")
        steps.append("Renamed and recolored a reminder list")

        // Allow system services to process this run, then query through a fresh client.
        try await Task.sleep(nanoseconds: 3_000_000_000)
        let freshStore = EKEventStore()
        guard let reread = freshStore.calendarItem(withIdentifier: baseline.id) as? EKReminder else { throw ReminderFailure(message: "新客户端未找到原系统记录。") }
        try require(reread.startDateComponents.flatMap(Day.init(components:)) == day(1) && reread.dueDateComponents.flatMap(Day.init(components:)) == day(3), "系统处理后开始/截止日期未保留。")
        steps.append("Read back the date range using a separate EventKit client after system processing")
    }
}

#endif
