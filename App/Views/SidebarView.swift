import AppKit
import Combine

/// Pure AppKit sidebar (`NSTableView` with `.sourceList` style) for locked 60 fps hide/show animation
/// and native Reminders typography, selection pills, and right-click context menus.
final class SidebarViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate {
    static let width: CGFloat = 220

    private let store: ReminderStore
    private let model: WindowModel

    private let scrollView = NSScrollView()
    private let tableView = NSTableView()
    private let tilesCell = SmartListContainerCellView()
    private let contextMenu = NSMenu()

    private var rows: [Row] = []
    private var cancellables: Set<AnyCancellable> = []
    private var isSyncingSelection = false

    private enum Row: Equatable {
        case smartTiles
        case header(id: String, title: String)
        case list(ReminderList)
    }

    init(store: ReminderStore, model: WindowModel) {
        self.store = store
        self.model = model
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { nil }

    override func loadView() {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: Self.width, height: 600))

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.drawsBackground = false
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.borderType = .noBorder

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("SidebarColumn"))
        column.resizingMask = .autoresizingMask
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.style = .sourceList
        tableView.backgroundColor = .clear
        tableView.floatsGroupRows = false
        tableView.intercellSpacing = NSSize(width: 0, height: 2)
        tableView.allowsEmptySelection = true
        tableView.allowsMultipleSelection = false
        tableView.rowSizeStyle = .custom
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.doubleAction = #selector(showListInfo(_:))

        contextMenu.delegate = self
        contextMenu.autoenablesItems = false
        tableView.menu = contextMenu

        tilesCell.configure(onSelect: { [weak self] smartList in
            guard let self else { return }
            self.model.selection = .smart(smartList)
            self.model.searchText = ""
        })

        scrollView.documentView = tableView
        container.addSubview(scrollView)
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: container.topAnchor),
            scrollView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            scrollView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        self.view = container
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        bind()
        rebuildRows()
    }

    private func bind() {
        store.$access
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.rebuildRows() }
            .store(in: &cancellables)

        store.$lists
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.rebuildRows() }
            .store(in: &cancellables)

        store.$items
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshCounts() }
            .store(in: &cancellables)

        store.$now
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.refreshCounts() }
            .store(in: &cancellables)

        model.$selection
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncSelection() }
            .store(in: &cancellables)

        model.$searchText
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.syncSelection() }
            .store(in: &cancellables)
    }

    private func rebuildRows() {
        guard store.access == .granted else {
            rows = []
            tableView.reloadData()
            return
        }

        var next: [Row] = [.smartTiles]
        var order: [String] = []
        var grouped: [String: [ReminderList]] = [:]
        for list in store.lists {
            if grouped[list.sourceID] == nil { order.append(list.sourceID) }
            grouped[list.sourceID, default: []].append(list)
        }
        if order.count <= 1 {
            next.append(.header(id: "my-lists", title: String(localized: "My Lists")))
            for list in store.lists {
                next.append(.list(list))
            }
        } else {
            for sourceID in order {
                let lists = grouped[sourceID] ?? []
                next.append(.header(id: sourceID, title: lists.first?.sourceTitle ?? ""))
                for list in lists {
                    next.append(.list(list))
                }
            }
        }

        rows = next
        tableView.reloadData()
        refreshCounts()
        syncSelection()
    }

    private func refreshCounts() {
        let day = store.calendar.component(.day, from: store.now)
        let selectedSmart: SmartList? = {
            guard model.searchText.isEmpty, case let .smart(smart) = model.selection else { return nil }
            return smart
        }()
        tilesCell.update(
            counts: Dictionary(uniqueKeysWithValues: SmartList.allCases.map { ($0, store.count(of: $0)) }),
            selected: selectedSmart,
            day: day
        )

        for (rowIndex, row) in rows.enumerated() {
            if case let .list(list) = row,
               let cell = tableView.view(atColumn: 0, row: rowIndex, makeIfNecessary: false) as? SidebarListRowCellView {
                cell.update(list: list, count: store.incompleteCount(inList: list.id))
            }
        }
    }

    private func syncSelection() {
        refreshCounts()
        isSyncingSelection = true
        defer { isSyncingSelection = false }

        guard model.searchText.isEmpty, case let .list(listID) = model.selection else {
            tableView.deselectAll(nil)
            return
        }
        if let index = rows.firstIndex(where: {
            if case let .list(list) = $0 { return list.id == listID }
            return false
        }) {
            if tableView.selectedRow != index {
                tableView.selectRowIndexes(IndexSet(integer: index), byExtendingSelection: false)
            }
        } else {
            tableView.deselectAll(nil)
        }
    }

    // MARK: NSTableViewDataSource

    func numberOfRows(in tableView: NSTableView) -> Int {
        rows.count
    }

    // MARK: NSTableViewDelegate

    func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
        if case .header = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
        if case .list = rows[row] { return true }
        return false
    }

    func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
        switch rows[row] {
        case .smartTiles:
            return SmartListContainerCellView.requiredHeight
        case .header:
            return 22
        case .list:
            return 34
        }
    }

    func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
        switch rows[row] {
        case .smartTiles: return UnclippedTableRowView()
        case .list: return SidebarListRowView()
        case .header: return nil
        }
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        switch rows[row] {
        case .smartTiles:
            return tilesCell
        case let .header(_, title):
            let id = NSUserInterfaceItemIdentifier("HeaderCell")
            let cell = (tableView.makeView(withIdentifier: id, owner: self) as? SidebarSectionHeaderCellView)
                ?? SidebarSectionHeaderCellView(identifier: id)
            cell.update(title: title)
            return cell
        case let .list(list):
            let id = NSUserInterfaceItemIdentifier("ListCell")
            let cell = (tableView.makeView(withIdentifier: id, owner: self) as? SidebarListRowCellView)
                ?? SidebarListRowCellView(identifier: id)
            cell.update(list: list, count: store.incompleteCount(inList: list.id))
            return cell
        }
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard !isSyncingSelection else { return }
        let row = tableView.selectedRow
        guard rows.indices.contains(row), case let .list(list) = rows[row] else { return }
        if model.selection != .list(list.id) || !model.searchText.isEmpty {
            model.selection = .list(list.id)
            model.searchText = ""
        }
    }

    // MARK: List actions

    private var clickedList: ReminderList? {
        let row = tableView.clickedRow
        guard rows.indices.contains(row), case let .list(list) = rows[row] else { return nil }
        return list
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        guard let list = clickedList else { return }

        let infoItem = NSMenuItem(
            title: String(localized: "Show List Info"),
            action: #selector(showListInfo(_:)),
            keyEquivalent: ""
        )
        infoItem.target = self
        infoItem.representedObject = list
        infoItem.isEnabled = list.isWritable
        menu.addItem(infoItem)

        menu.addItem(.separator())

        let deleteItem = NSMenuItem(
            title: String(localized: "Delete"),
            action: #selector(deleteList(_:)),
            keyEquivalent: ""
        )
        deleteItem.target = self
        deleteItem.representedObject = list
        deleteItem.isEnabled = list.isWritable
        menu.addItem(deleteItem)
    }

    @objc private func showListInfo(_ sender: AnyObject) {
        let list = sender === tableView ? clickedList : (sender as? NSMenuItem)?.representedObject as? ReminderList
        guard let list, list.isWritable else { return }
        model.listEditor = .edit(list.id)
    }

    @objc private func deleteList(_ sender: NSMenuItem) {
        guard let list = sender.representedObject as? ReminderList else { return }
        model.listPendingDeletion = list
    }
}

// MARK: - Sidebar cells

/// Non-clipping row view for the smart-list tile stack so tiles match the `.sourceList`
/// selection pill width (`10 pt` horizontal sidebar margin) and the outer selection ring never clips.
private final class UnclippedTableRowView: NSTableRowView {
    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        clipsToBounds = false
        layer?.masksToBounds = false
        selectionHighlightStyle = .none
    }

    required init?(coder: NSCoder) { nil }
}

/// Keep the system source-list selection neutral even while the table has focus.
private final class SidebarListRowView: NSTableRowView {
    override var isEmphasized: Bool {
        get { false }
        set { super.isEmphasized = false }
    }
}

/// Hosts the single-column smart-list tiles aligned to the exact `.sourceList` selection pill width.
private final class SmartListContainerCellView: NSTableCellView {
    static let topInset: CGFloat = 6
    static let bottomInset: CGFloat = 12
    static let spacing: CGFloat = 8
    /// `NSTableView(.sourceList)` insets normal cell views `6 pt` inside the row selection pill on each side.
    private static let pillOutset: CGFloat = 6

    static var requiredHeight: CGFloat {
        topInset
            + CGFloat(SmartList.allCases.count) * SmartListTileView.tileHeight
            + CGFloat(SmartList.allCases.count - 1) * spacing
            + bottomInset
    }

    private let stack = NSStackView()
    private var tiles: [SmartList: SmartListTileView] = [:]
    private var configured = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        clipsToBounds = false
        layer?.masksToBounds = false
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.distribution = .fillEqually
        stack.spacing = Self.spacing
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: Self.topInset),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: -Self.pillOutset),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: Self.pillOutset),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -Self.bottomInset),
        ])
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if stack.frame.contains(local) {
            return stack.hitTest(local)
        }
        return super.hitTest(point)
    }

    func configure(onSelect: @escaping (SmartList) -> Void) {
        guard !configured else { return }
        configured = true
        for smartList in SmartList.allCases {
            let tile = SmartListTileView(smartList: smartList) {
                onSelect(smartList)
            }
            tiles[smartList] = tile
            stack.addArrangedSubview(tile)
            tile.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
    }

    func update(counts: [SmartList: Int], selected: SmartList?, day: Int) {
        for smartList in SmartList.allCases {
            tiles[smartList]?.update(
                count: counts[smartList] ?? 0,
                isSelected: selected == smartList,
                day: day
            )
        }
    }
}

/// Sidebar section header ("My Lists" or account name), matching system Reminders 11 pt semibold rounded.
private final class SidebarSectionHeaderCellView: NSTableCellView {
    private let titleLabel = NSTextField(labelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        titleLabel.font = RemindersFont.rounded(size: 11, weight: .semibold)
        titleLabel.textColor = .secondaryLabelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(titleLabel)
        NSLayoutConstraint.activate([
            titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 18),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -14),
            titleLabel.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -2),
        ])
    }

    required init?(coder: NSCoder) { nil }

    func update(title: String) {
        titleLabel.stringValue = title
    }
}

/// One user list row in the sidebar: 24 pt badge, 13 pt title, and tabular secondary count.
private final class SidebarListRowCellView: NSTableCellView {
    private let iconView = ListIconView(size: 24)
    private let titleLabel = NSTextField(labelWithString: "")
    private let countLabel = NSTextField(labelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier

        titleLabel.font = RemindersFont.rounded(size: 13, weight: .regular)
        titleLabel.textColor = .labelColor
        titleLabel.lineBreakMode = .byTruncatingTail
        titleLabel.maximumNumberOfLines = 1
        titleLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        countLabel.font = RemindersFont.rounded(size: 13, weight: .regular, monospacedDigits: true)
        countLabel.textColor = .secondaryLabelColor
        countLabel.alignment = .right
        countLabel.maximumNumberOfLines = 1
        countLabel.setContentHuggingPriority(.required, for: .horizontal)
        countLabel.setContentCompressionResistancePriority(.required, for: .horizontal)
        countLabel.translatesAutoresizingMaskIntoConstraints = false

        addSubview(iconView)
        addSubview(titleLabel)
        addSubview(countLabel)

        NSLayoutConstraint.activate([
            iconView.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),

            titleLabel.leadingAnchor.constraint(equalTo: iconView.trailingAnchor, constant: 8),
            titleLabel.centerYAnchor.constraint(equalTo: centerYAnchor),

            countLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            countLabel.centerYAnchor.constraint(equalTo: centerYAnchor),
            titleLabel.trailingAnchor.constraint(lessThanOrEqualTo: countLabel.leadingAnchor, constant: -6),
        ])
    }

    required init?(coder: NSCoder) { nil }

    func update(list: ReminderList, count: Int) {
        iconView.update(color: list.color)
        titleLabel.stringValue = list.title
        countLabel.stringValue = String(count)
        setAccessibilityLabel(String(localized: "\(list.title), \(count) reminders"))
    }
}
