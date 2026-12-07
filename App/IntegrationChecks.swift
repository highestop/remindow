#if DEBUG
import AppKit
import EventKit
import Foundation

// This opt-in harness only operates on lists it creates during the current run.
@MainActor
enum IntegrationChecks {
    private static var didRun = false

    static func runIfRequested(store: ReminderStore) async {
        let arguments = ProcessInfo.processInfo.arguments
        guard !didRun, let index = arguments.firstIndex(of: "--integration-check"), arguments.count > index + 1 else { return }
        didRun = true
        var steps: [String] = []
        var failures: [String] = []
        await store.requestAccess()
        do { try await perform(store: store, steps: &steps, failures: &failures) }
        catch { failures.append(error.localizedDescription) }
        await store.refresh()
        let report: [String: Any] = ["version": "0.2.0 (10)", "timestamp": ISO8601DateFormatter().string(from: Date()),
                                    "passed": failures.isEmpty, "checks": steps, "failures": failures]
        do {
            let data = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
            try data.write(to: URL(fileURLWithPath: arguments[index + 1]), options: .atomic)
        } catch { store.errorMessage = "无法写入验证结果：\(error.localizedDescription)" }
        if !failures.isEmpty { store.errorMessage = "系统读写验证未通过：\(failures.joined(separator: "；"))" }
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
            if failures.isEmpty { steps.append("清理本次创建的全部测试列表和事项") }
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
        steps.append("通过系统接口新建并回读提醒列表")

        try await store.save(original: nil, title: "单日", notes: "", calendarID: list.id, kind: .single, start: day(0), due: day(0))
        let single = try item("单日", in: list.id)
        try require(single.start == day(0) && single.due == day(0), "单日开始与截止日期回读不一致。")
        try require(single.status(on: day(-1)) == .future && single.status(on: day(0)) == .focus && single.status(on: day(1)) == .overdue, "单日边界分类错误。")
        steps.append("单日写入、回读及前后日期分类")

        try await store.save(original: nil, title: "区间", notes: "保留这段备注", calendarID: list.id, kind: .range, start: day(-2), due: day(2))
        let range = try item("区间", in: list.id)
        try require(range.start == day(-2) && range.due == day(2), "系统没有保留独立的开始与截止日期。")
        try require(range.status(on: day(-2)) == .focus && range.status(on: day(2)) == .focus && range.status(on: day(3)) == .overdue, "区间闭区间边界错误。")
        steps.append("独立开始/截止日期写入与回读，起止日均有效")

        try await store.setCompleted(range, completed: true)
        let completed = try item("区间", in: list.id)
        try require(completed.isCompleted && completed.completionDate != nil, "完成状态未保存。")
        try await store.setCompleted(completed, completed: false)
        try require(try !item("区间", in: list.id).isCompleted, "恢复未完成失败。")
        steps.append("系统完成与恢复未完成")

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
        steps.append("编辑原记录保留标题空格、开始日期、链接、优先级、通知、重复规则")

        let externalStore = EKEventStore()
        guard let external = externalStore.calendarItem(withIdentifier: range.id) as? EKReminder else { throw ReminderFailure(message: "独立系统实例无法读取提醒。") }
        external.notes = "另一个客户端修改"
        try externalStore.save(external, commit: true)
        try await store.save(original: range, title: "区间改名", notes: range.notes, calendarID: list.id, kind: .range, start: day(-2), due: day(2))
        try require(try item("区间改名", in: list.id).notes == "另一个客户端修改", "覆盖了其他客户端未冲突的修改。")
        steps.append("其他系统客户端的未冲突修改被保留")

        try await store.saveList(original: nil, title: token + " 移动目标", colorHex: "#FF9500")
        guard let destination = store.lists.first(where: { $0.title == token + " 移动目标" }) else { throw ReminderFailure(message: "目标列表未保存。") }
        createdLists.append(destination.id)
        let moved = try item("区间改名", in: list.id)
        try await store.save(original: moved, title: moved.title, notes: moved.notes, calendarID: destination.id, kind: .range, start: day(-2), due: day(2))
        let movedResult = try item("区间改名", in: destination.id)
        try await store.delete(movedResult)
        try require(!store.items.contains(where: { $0.id == movedResult.id }), "删除后事项仍存在。")
        steps.append("同账户跨列表移动与删除提醒")

        try await store.saveList(original: destination, title: token + " 已改名", colorHex: "#34C759")
        try require(store.lists.contains(where: { $0.id == destination.id && $0.title == token + " 已改名" }), "列表改名失败。")
        steps.append("列表改名与改色")

        // Allow system services to process this run, then query through a fresh client.
        try await Task.sleep(nanoseconds: 3_000_000_000)
        let freshStore = EKEventStore()
        guard let reread = freshStore.calendarItem(withIdentifier: baseline.id) as? EKReminder else { throw ReminderFailure(message: "新客户端未找到原系统记录。") }
        try require(reread.startDateComponents.flatMap(Day.init(components:)) == day(1) && reread.dueDateComponents.flatMap(Day.init(components:)) == day(3), "系统处理后开始/截止日期未保留。")
        steps.append("系统处理后独立 EventKit 客户端重新读取区间")
    }
}

#endif
