#if DEBUG
import Foundation

/// Synthetic examples shared by the demo and the fixture tests. IDs are stable across languages.
enum PreviewFixtures {
    static func referenceDate(in calendar: Calendar) -> Date {
        // Keep the demo clock after the last batch of examples, created at 15:07 local time.
        calendar.date(from: DateComponents(year: 2026, month: 12, day: 15, hour: 16))!
    }

    static func lists(chinese zh: Bool, edgeCases: Bool = false) -> [ReminderList] {
        var result = [
            ReminderList(id: "work", title: zh ? "AER 测试 · 工作" : "AER Test · Work",
                         account: "", color: (0.1, 0.52, 1)),
            ReminderList(id: "home", title: zh ? "AER 测试 · 生活" : "AER Test · Personal",
                         account: "", color: (0.19, 0.72, 0.40)),
            ReminderList(id: "projects",
                         title: zh ? "AER 测试 · 年度计划与长期项目跟进" : "AER Test · Annual Planning and Long-Term Project Tracking",
                         account: "", color: (0.69, 0.32, 0.87)),
            ReminderList(id: "finance", title: zh ? "AER 测试 · 财务" : "AER Test · Finances",
                         account: "", color: (1, 0.58, 0.1))
        ]
        if edgeCases {
            result.append(ReminderList(id: "empty", title: zh ? "AER 测试 · 空清单" : "AER Test · Empty",
                                       account: "", color: (0.55, 0.55, 0.58)))
        }
        return result
    }

    static func items(chinese zh: Bool, calendar: Calendar = Calendar(identifier: .gregorian),
                      edgeCases: Bool = false) -> [ReminderItem] {
        let sampleLists = lists(chinese: zh)
        let work = sampleLists[0]
        let home = sampleLists[1]
        let projects = sampleLists[2]
        let finance = sampleLists[3]

        func day(_ day: Int, _ hour: Int? = nil, _ minute: Int = 0, month: Int = 12, year: Int = 2026,
                 utc: Bool = false) -> DateComponents {
            let zone = utc ? TimeZone(secondsFromGMT: 0) : calendar.timeZone
            return DateComponents(timeZone: hour == nil ? nil : zone, year: year, month: month, day: day,
                                  hour: hour, minute: hour == nil ? nil : minute)
        }
        func at(_ date: DateComponents) -> Date { calendar.date(from: date)! }
        func item(_ id: String, _ chinese: String, _ english: String, _ list: ReminderList, _ due: DateComponents? = nil,
                  rule: RepeatRule? = nil, priority: Int = 0, notes: String? = nil, url: String? = nil,
                  completed: Date? = nil, alarm: Date? = nil) -> ReminderItem {
            // The three local batches have distinct creation times.
            let created: DateComponents
            switch id {
            case "01"..."26": created = day(15, 14, 28)
            case "27": created = day(15, 14, 59)
            default: created = day(15, 15, 7)
            }
            var rules = rule.map { [$0] } ?? []
            if !rules.isEmpty { rules[0].firstWeekday = 2 }
            return ReminderItem(id: id, title: id + " · " + (zh ? chinese : english), due: due,
                                rules: rules, isCompleted: completed != nil, completionDate: completed,
                                creationDate: at(created), list: list.title, color: list.color, priority: priority,
                                notes: notes, url: url.flatMap(URL.init(string:)),
                                alarms: alarm.map { [$0.formatted(date: .abbreviated, time: .shortened)] } ?? [],
                                listID: list.id)
        }

        let monthEnd = day(31)
        let january = day(31, month: 1, year: 2027)
        let mw = [RepeatRule.Weekday(day: 2), RepeatRule.Weekday(day: 4)]
        let weekdays = (2...6).map { RepeatRule.Weekday(day: $0) }
        let lastDay = RepeatRule(frequency: .monthly, monthDays: [-1])
        // Reminders expands monthly recurrences anchored on the 31st into a last-match rule.
        func on31st(every interval: Int) -> RepeatRule {
            RepeatRule(frequency: .monthly, interval: interval, monthDays: [28, 29, 30, 31], positions: [-1])
        }
        let items = [
            item("01", "发送晨会纪要", "Send stand-up notes", work, day(15, 8, 30), priority: 1,
                 notes: zh ? "检查项目进展、负责人和下一步安排。" : "Check progress, owners and next steps."),
            item("02", "取干洗的外套", "Pick up dry cleaning", home, day(15, 20, 30), priority: 5),
            item("03", "记录每日阅读进度", "Track daily reading", home, day(15),
                 rule: .init(frequency: .daily, count: 5), priority: 9),
            item("04", "整理年度旅行相册，挑选照片并逐一补充拍摄地点、同行人和沿途见闻，制作一本送给家人的纪念册",
                 "Select travel photos, add locations, names and stories, then make a keepsake album for the family",
                 projects, day(15), notes: zh ? "封面用海边日落的照片。\n按城市分成三章，每章挑选 12 张照片。\n最后加一页手写寄语。"
                 : "Use the sunset photo for the cover.\nPick 12 photos for each of three cities.\nAdd a handwritten note.",
                 url: "https://example.org/photos/2026"),
            item("05", "准备跨年聚餐", "Prepare for the holiday dinner", home, monthEnd,
                 notes: zh ? "确认人数和菜单，提前预订餐厅。" : "Confirm the guest list and menu, then book a table."),
            item("06", "提交月末报销单", "Submit month-end expenses", work, monthEnd, rule: lastDay, priority: 1,
                 notes: zh ? "核对交通费和住宿费。\n按日期归档发票并提交审批。" : "Check travel and hotel costs.\nFile receipts by date for approval.",
                 url: "https://example.org/expenses"),
            item("07", "回顾全年目标", "Review annual goals", projects, monthEnd, rule: .init(frequency: .yearly)),
            item("08", "汇总每周客户反馈", "Summarize weekly customer feedback", work, day(21), rule: .init(frequency: .weekly)),
            item("09", "给阳台绿植浇水", "Water the balcony plants", home, day(17), rule: .init(frequency: .daily, interval: 3)),
            item("10", "隔周一、三同步项目进度", "Share project updates every other Monday and Wednesday", work, day(16, 16),
                 rule: .init(frequency: .weekly, interval: 2, weekdays: mw, end: at(day(31, month: 3, year: 2027)))),
            item("11", "月末最后一个周五做团队复盘", "Hold a retrospective on the last Friday", work, day(25),
                 rule: .init(frequency: .monthly, weekdays: [.init(day: 6, ordinal: -1)])),
            item("12", "双月整理素材库", "Organize project files every two months", projects, january,
                 rule: on31st(every: 2)),
            item("13", "归还借阅的图书", "Return library books", home, day(14)),
            item("14", "归档上周的设计稿", "Archive last week's designs", work, day(11, 17), rule: .init(frequency: .weekly), priority: 5),
            item("15", "每周二确认排期", "Confirm the weekly schedule on Tuesdays", work, day(22), rule: .init(frequency: .weekly)),
            item("16", "每月十五日和月底核对账目", "Reconcile accounts on the 15th and at month end", work, monthEnd,
                 rule: .init(frequency: .monthly, monthDays: [15, -1]), priority: 5),
            item("17", "核对下月家庭账单", "Check next month's bills", home, january, rule: lastDay),
            item("18", "跨时区同步海外项目进度", "Sync across time zones", projects, day(16, 18, utc: true),
                 rule: .init(frequency: .weekly, weekdays: mw),
                 notes: zh ? "按 UTC 时间每周一、三 18:00 同步。" : "Meet on Mondays and Wednesdays at 18:00 UTC."),
            item("19", "从明天开始写日记", "Start a daily journal tomorrow", home, day(16), rule: .init(frequency: .daily)),
            item("20", "二月末复查存档", "Review the archive at the end of February", projects, day(28, month: 2, year: 2027), rule: lastDay),
            item("21", "整理书架", "Organize the bookshelf", home, completed: at(day(14, 16))),
            item("22", "预订上午的会议室", "Book the morning meeting room", work, day(15, 10), priority: 1,
                 completed: at(day(15, 9, 50)), alarm: at(day(15, 9, 30))),
            item("23", "提前完成年度资料备份", "Finish the annual backup early", projects, monthEnd, completed: at(day(15, 11, 30))),
            item("24", "收集周末出游灵感", "Collect weekend trip ideas", home),
            item("25", "整理没有截止日期的会议想法", "Collect meeting ideas without deadlines", work),
            item("26", "最后一个工作日结账", "Close the books on the last workday", work, monthEnd,
                 rule: .init(frequency: .monthly, weekdays: weekdays, positions: [-1])),
            item("27", "归档 2016 年度项目资料", "Archive 2016 project files", work, day(15, year: 2016)),
            item("28", "确认设计评审议程", "Confirm design review agenda", work, day(15, 14), priority: 1),
            item("29", "取干洗的外套", "Pick up dry cleaning", home, day(15, 18), notes: zh ? "静安路 12 号" : "12 Pine Street"),
            item("30", "记录每日阅读进度", "Track daily reading", home, day(15), rule: .init(frequency: .daily),
                 url: "https://example.org/#reading-progress"),
            item("31", "整理双月素材库", "Update project archives", projects, day(15), rule: .init(frequency: .monthly, interval: 2)),
            item("32", "整理本周项目进度", "Write the weekly project update", work, day(18), rule: .init(frequency: .weekly)),
            item("33", "提交本月报销单", "Submit monthly expenses", finance, monthEnd, rule: on31st(every: 1), priority: 5,
                 notes: zh ? "核对交通和住宿发票，月底前交给财务。" : "Check travel and hotel receipts before sending to Finance.",
                 url: "https://example.org/expenses"),
            item("34", "整理年度相册", "Organize the annual photo album", home, monthEnd, rule: .init(frequency: .yearly)),
            item("35", "整理一月收据", "Organize January receipts", finance, january),
            item("36", "预订会议室", "Reserve meeting room", work, completed: at(day(15, 12))),
            item("37", "更新年度预算", "Update the annual budget", finance, day(26), rule: .init(frequency: .weekly))
        ]

        // Keep metadata that cannot be seeded reliably on a local account in memory only.
        guard edgeCases else { return items }
        return items.map { original in
            var sample = original
            switch sample.id {
            case "01": sample.rules = [.init(frequency: .monthly), .init(frequency: .weekly)]
            case "04":
                // Exercise details taller than the popover without changing the standard demo.
                sample.notes = (1...18).map { zh ? "第 \($0) 天的照片和手记" : "Day \($0) photos and journal" }.joined(separator: "\n")
            case "13", "36", "37": sample.creationDate = nil
            case "28":
                sample.creationDate = at(day(14, 9))
                sample.alarms = ["13:45"]
            case "29":
                sample.creationDate = at(day(13, 15))
                sample.location = sample.notes
                sample.notes = nil
            case "32": sample.creationDate = at(day(9, 16, month: 11))
            case "33":
                sample.creationDate = at(day(5, 10, month: 10))
                sample.account = "iCloud"
            case "34": sample.creationDate = at(day(1, 11, month: 1))
            default: break
            }
            return sample
        }
    }
}
#endif
