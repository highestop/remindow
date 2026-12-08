# 项目指南

- 每次任务先阅读本文件，检查工作区并更新远端代码，不覆盖已有修改。
- 沟通与文档使用中文，代码注释使用英文，提交和 PR 使用英文；回复以独立一行的 `✅` 结束。
- 最低系统版本为 `macOS 14`。本阶段只实现和验证 `macOS`，不安装完整 `Xcode`，不宣称已验证 `iOS` 或跨设备同步。
- 系统提醒事项是唯一业务数据源。状态与排序即时计算；本机只保存界面偏好。修改原记录时只写实际编辑的字段，不重建记录，不清空未使用的字段。
- 一次性事项按自然日判断；系统重复提醒保留原生当前一期行为。未经实际验证，不扩大同步、重复或原生私有字段的兼容承诺。

## 文件职责

| 文件 | 职责 |
| --- | --- |
| `App/ReminderModels.swift` | 自然日、状态判定、排序规则 |
| `App/ReminderStore.swift` | 权限、系统读写、变更刷新与冲突处理 |
| `App/MainView.swift`、`App/AgendaWeek.swift`、`App/ManagementMonthCalendar.swift`、`App/ReminderRow.swift`、`App/ReminderEditor.swift` | 四种关注视图、月历、跨日期事项管理与列表编辑 |
| `App/AppleEventReminderApp.swift` | 应用入口、主窗口、菜单栏 |
| `App/IntegrationChecks.swift` | 仅 `Debug` 编译的系统读写验证 |
| `scripts/build.sh`、`App/Info.plist`、`AppleEventReminder.xcodeproj` | 构建、权限声明、版本和签名配置 |

## 构建与验证

构建命令为 `./scripts/build.sh Debug` 或 `./scripts/build.sh Release`。保留 `.build/` 缓存；新增源码时同时维护 `Xcode` 项目的源文件引用。

日期与排序规则当前包含 61 项断言：

```sh
mkdir -p .build/Tests .build/ModuleCache
xcrun swiftc -swift-version 5 -parse-as-library -module-cache-path .build/ModuleCache \
  App/ReminderModels.swift Tests/ReminderRulesTests.swift -o .build/Tests/reminder-rules-tests
.build/Tests/reminder-rules-tests
```

真机系统读写验证仅在 `Debug` 中启用。先退出已有 Preview，再执行：

```sh
./scripts/build.sh Debug
open ".build/Debug/Apple Event Reminder Preview.app" --args --integration-check "$PWD/.build/system-check.json"
```

验证程序会请求提醒事项权限，在默认提醒账户创建带随机标识的临时测试列表，只操作本次创建的数据，并在结束时清理。检查 `.build/system-check.json` 的 `passed`、`failures` 和清理结果；不要把本机回读当作跨设备同步证明。

界面需另行验证新增、编辑、完成与撤销、四种关注视图、管理模式下按列表浏览和跨列表移动、菜单栏、浅深色外观和失败提示。保存失败必须保留用户草稿。

视觉验证可使用 `Debug` 专用夹具：`--design-fixture <清单文件>` 创建两份独立列表及代表事项；`--remove-design-fixture <同一清单文件>` 只清理其中记录且名称仍一致的列表。清单文件必须放在 `.build/` 或项目外的工作目录，检查最终状态为 `cleaned`；不得将个人数据用于截图。日期规则与系统读写代码未改变时，无需重复不相关测试。

## 应用身份与交付

| 用途 | 固定位置 | 包标识 |
| --- | --- | --- |
| Preview | `.build/Debug/Apple Event Reminder Preview.app` | `com.highestop.apple-event-reminder.preview` |
| 正式版 | `~/Applications/Apple Event Reminder.app` | `com.highestop.apple-event-reminder` |

更新前先正常退出同身份实例；始终复用一个 Preview。通过验证后构建、验签、安装并启动正式版，核对安装路径、版本和主要行为。保留后续可复用的构建缓存；只清理用途已结束的一次性测试资产。
