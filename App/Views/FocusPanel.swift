import AppKit
import SwiftUI

extension FocusFilter {
    var title: String {
        switch self {
        case .inProgress: String(localized: "In Progress")
        case .today: String(localized: "Today")
        case .overdue: String(localized: "Overdue")
        case .upcoming: String(localized: "Not Started")
        case .unscheduled: String(localized: "Unscheduled")
        case .completed: String(localized: "Completed")
        case .all: String(localized: "All Lists")
        }
    }

    var symbol: String {
        switch self {
        case .inProgress: "scope"
        case .today: "calendar"
        case .overdue: "exclamationmark.circle.fill"
        case .upcoming: "clock"
        case .unscheduled: "tray"
        case .completed: "checkmark.circle.fill"
        case .all: "tray.full"
        }
    }

    var empty: String {
        switch self {
        case .inProgress: String(localized: "Nothing needs attention right now")
        case .today: String(localized: "Nothing due today")
        case .overdue: String(localized: "Nothing overdue")
        case .upcoming: String(localized: "No upcoming reminders")
        case .unscheduled: String(localized: "No unscheduled reminders")
        case .completed: String(localized: "No completed reminders")
        case .all: String(localized: "No reminders")
        }
    }
}

struct FocusPanel: View {
    @ObservedObject var store: ReminderStore
    let persistPreferences: Bool
    let currentWidth: () -> CGFloat
    let currentHeight: () -> CGFloat
    let onHeightDragStateChange: (Bool) -> Void
    let onResizeHeight: (CGFloat, Bool) -> Void
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ViewState private var selection = SidebarSelection.filter(.inProgress)
    @ViewState private var allExpanded = false
    @ViewState private var sidebarWidth: Double
    @ViewState private var openError: LocalizedStringKey?
    @ViewState private var showingHelp = false

    init(store: ReminderStore, persistPreferences: Bool,
         currentWidth: @escaping () -> CGFloat,
         currentHeight: @escaping () -> CGFloat,
         onHeightDragStateChange: @escaping (Bool) -> Void,
         onResizeHeight: @escaping (CGFloat, Bool) -> Void) {
        self.store = store
        self.persistPreferences = persistPreferences
        self.currentWidth = currentWidth
        self.currentHeight = currentHeight
        self.onHeightDragStateChange = onHeightDragStateChange
        self.onResizeHeight = onResizeHeight
        let saved: Double? = if persistPreferences,
                                UserDefaults.standard.object(forKey: PanelSize.sidebarWidthDefaultsKey) != nil {
            UserDefaults.standard.double(forKey: PanelSize.sidebarWidthDefaultsKey)
        } else {
            nil
        }
        _sidebarWidth = ViewState(initialValue: PanelSize.clampedSidebarWidth(
            preferred: saved, panelWidth: Double(currentWidth())
        ))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            switch store.phase {
            case .ready(let board):
                let activeSelection = board.resolvedSelection(for: selection)
                let activeSidebarWidth = CGFloat(PanelSize.clampedSidebarWidth(
                    preferred: sidebarWidth, panelWidth: Double(currentWidth())
                ))
                Divider()
                HStack(spacing: 0) {
                    sidebar(board, width: activeSidebarWidth)
                    Divider()
                        .overlay {
                            SidebarWidthResizeHandle(
                                currentWidth: { activeSidebarWidth },
                                onResize: { proposedWidth, finished in
                                    let clamped = PanelSize.clampedSidebarWidth(
                                        preferred: Double(proposedWidth),
                                        panelWidth: Double(currentWidth())
                                    )
                                    sidebarWidth = clamped
                                    if finished, persistPreferences {
                                        UserDefaults.standard.set(clamped, forKey: PanelSize.sidebarWidthDefaultsKey)
                                    }
                                }
                            )
                            .frame(width: 7)
                        }
                        .zIndex(1)
                    if board[activeSelection].isEmpty {
                        emptyMessage(for: activeSelection)
                    } else {
                        FocusList(board: board, selection: activeSelection, completingIDs: store.completingIDs) {
                            store.complete($0)
                        }
                        .id(activeSelection)
                    }
                }
                .onChange(of: board.lists.map(\.id)) {
                    let resolved = board.resolvedSelection(for: selection)
                    if resolved != selection {
                        selection = resolved
                    }
                }
            case .loading:
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .needsAccess:
                accessView(denied: false)
            case .denied:
                accessView(denied: true)
            case .failed:
                VStack(spacing: 14) {
                    messageContent("exclamationmark.triangle", String(localized: "Couldn’t load reminders"))
                    Button("Try Again") { store.reload() }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if let completionError = store.completionError {
                Text(completionError).foregroundStyle(.red).padding(.bottom, 10)
            } else if let openError {
                Text(openError).foregroundStyle(.red).padding(.bottom, 10)
            }
        }
        .disabled(showingHelp)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fontDesign(.rounded)
        .background {
            // Keep secondary text readable over contrasting windows.
            Color(nsColor: .windowBackgroundColor).opacity(colorScheme == .dark ? 0.65 : 0.8)
        }
        .overlay {
            if showingHelp {
                CapabilitiesHelpView {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
                        showingHelp = false
                    }
                }
                .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            BottomEdgeResizeHandle(
                currentHeight: currentHeight,
                onDragStateChange: onHeightDragStateChange,
                onResize: onResizeHeight
            )
            .frame(height: 7)
        }
    }

    private func emptyMessage(for selection: SidebarSelection) -> some View {
        switch selection {
        case .filter(let filter):
            message(filter.symbol, filter.empty)
        case .list:
            message(FocusFilter.all.symbol, String(localized: "No reminders in this list"))
        }
    }

    private func sidebar(_ board: FocusBoard, width: CGFloat) -> some View {
        List(selection: $selection) {
            ForEach(FocusFilter.allCases.enumerated(), id: \.element) { index, filter in
                let count = board[filter].count
                sidebarFilterRow(filter, index: index, count: count, hasLists: !board.lists.isEmpty)
                    .badge(Text(count, format: .number))
                    .tag(SidebarSelection.filter(filter))
            }
            if allExpanded {
                ForEach(board.lists) { list in
                    sidebarListRow(list, board: board)
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .contentMargins(.vertical, 8, for: .scrollContent)
        .frame(width: width)
    }

    private func sidebarFilterRow(_ filter: FocusFilter, index: Int, count: Int, hasLists: Bool) -> some View {
        HStack(spacing: 4) {
            Button {
                selection = .filter(filter)
            } label: {
                Label {
                    Text(filter.title).lineLimit(1)
                } icon: {
                    SidebarSymbol(filter: filter, count: count)
                }
            }
            .buttonStyle(.plain)
            .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)

            if filter == .all, hasLists {
                SidebarDisclosureButton(expanded: allExpanded) {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) {
                        allExpanded.toggle()
                        if !allExpanded, case .list = selection {
                            selection = .filter(.all)
                        }
                    }
                }
            }
        }
    }

    private func sidebarListRow(_ list: ReminderList, board: FocusBoard) -> some View {
        let count = board.entries(inList: list.id).count
        let rawTitle = board.displayTitle(for: list)
        let title = rawTitle.isEmpty ? String(localized: "Untitled") : rawTitle
        let baseTitle = list.title.isEmpty ? String(localized: "Untitled") : list.title
        let fullName = [list.account, baseTitle].filter { !$0.isEmpty }.joined(separator: " › ")
        return Button {
            selection = .list(list.id)
        } label: {
            HStack(spacing: 7) {
                SidebarListDot(color: list.color)
                Text(title).lineLimit(1)
            }
            .padding(.leading, 16)
        }
        .buttonStyle(.plain)
        .help(fullName)
        .badge(Text(count, format: .number))
        .tag(SidebarSelection.list(list.id))
    }

    private var header: some View {
        let date = store.displayDate
        return HStack(spacing: 8) {
            Text(date, format: .dateTime.month(.wide).day())
                .font(.title2.bold())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(date, format: .dateTime.weekday(.wide))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 2)
            Group {
                headerButton("Open Calendar", systemImage: "calendar") {
                    openApplication("com.apple.iCal", failure: "Couldn’t open Calendar")
                }
                headerButton("Open Reminders", systemImage: "checklist") {
                    openApplication("com.apple.reminders", failure: "Couldn’t open Reminders")
                }
                headerButton("Features & Compatibility", systemImage: "questionmark") {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.18)) {
                        showingHelp.toggle()
                    }
                }
                headerButton("Quit Remindow", systemImage: "power") {
                    NSApp.terminate(nil)
                }
            }
            .labelStyle(.iconOnly)
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
        }
        .padding(.leading, 20)
        .padding(.trailing, 16)
        .padding(.top, 16)
        .padding(.bottom, 13)
    }

    private func headerButton(_ title: LocalizedStringKey, systemImage: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .frame(width: 18, height: 18)
        }
        .help(title)
    }

    private func openApplication(_ bundleID: String, failure: LocalizedStringKey) {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else {
            openError = failure
            return
        }
        NSWorkspace.shared.openApplication(at: app, configuration: .init()) { _, error in
            DispatchQueue.main.async { openError = error == nil ? nil : failure }
        }
    }

    private func messageContent(_ icon: String, _ title: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title).font(.headline).multilineTextAlignment(.center)
        }
    }

    private func message(_ icon: String, _ title: String) -> some View {
        messageContent(icon, title).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func accessView(denied: Bool) -> some View {
        VStack(spacing: 12) {
            messageContent("checklist", String(localized: "See what needs attention"))
            Text("Allow Reminders access to see due dates, repeat schedules and mark reminders complete.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if denied {
                Text("System Settings → Privacy & Security → Reminders")
                    .font(.callout).multilineTextAlignment(.center)
                Button("Open System Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Reminders") {
                        NSWorkspace.shared.open(url)
                    }
                }
            } else {
                Button("Allow Access") { store.requestAccess() }
            }
        }
        .padding(40)
        .buttonStyle(.glassProminent)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct SidebarSymbol: View {
    let filter: FocusFilter
    let count: Int
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        let symbol = Image(systemName: filter.symbol)
        if prominence == .increased {
            // The emphasized accent highlight needs the system foreground to stay legible.
            symbol
        } else {
            symbol.foregroundStyle(filter.symbolAlerts(count: count) ? Color.red : .accentColor)
        }
    }
}

private struct SidebarDisclosureButton: View {
    let expanded: Bool
    let action: () -> Void
    @Environment(\.backgroundProminence) private var prominence

    var body: some View {
        Button(action: action) {
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(prominence == .increased ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                .rotationEffect(.degrees(expanded ? 90 : 0))
                .frame(width: 18, height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: "Show or hide lists"))
        .accessibilityValue(expanded ? Text("Expanded") : Text("Collapsed"))
    }
}

private struct SidebarListDot: View {
    let color: (red: Double, green: Double, blue: Double)?
    @Environment(\.backgroundProminence) private var prominence

    private var fillColor: Color {
        guard let color else { return .accentColor }
        return Color(red: color.red, green: color.green, blue: color.blue)
    }

    var body: some View {
        Circle()
            .fill(fillColor)
            .frame(width: 8, height: 8)
            .overlay(
                Circle().stroke(
                    prominence == .increased ? Color.white.opacity(0.65) : Color.primary.opacity(0.12),
                    lineWidth: 0.75
                )
            )
            .accessibilityHidden(true)
    }
}

private struct BottomEdgeResizeHandle: NSViewRepresentable {
    let currentHeight: () -> CGFloat
    let onDragStateChange: (Bool) -> Void
    let onResize: (CGFloat, Bool) -> Void

    func makeNSView(context: Context) -> ResizeHandleView {
        let view = ResizeHandleView()
        view.currentHeight = currentHeight
        view.onDragStateChange = onDragStateChange
        view.onResize = onResize
        return view
    }

    func updateNSView(_ nsView: ResizeHandleView, context: Context) {
        nsView.currentHeight = currentHeight
        nsView.onDragStateChange = onDragStateChange
        nsView.onResize = onResize
    }
}

private final class ResizeHandleView: NSView {
    var currentHeight: () -> CGFloat = { CGFloat(PanelSize.defaultHeight) }
    var onDragStateChange: (Bool) -> Void = { _ in }
    var onResize: (CGFloat, Bool) -> Void = { _, _ in }

    private var isDragging = false
    private var startMouseY: CGFloat = 0
    private var startHeight: CGFloat = 0

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func setFrameOrigin(_ newOrigin: NSPoint) {
        super.setFrameOrigin(newOrigin)
        if !isDragging {
            window?.invalidateCursorRects(for: self)
        }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeUpDown)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            endDrag()
        }
    }

    override func mouseDown(with event: NSEvent) {
        startMouseY = NSEvent.mouseLocation.y
        startHeight = currentHeight()
        if !isDragging {
            isDragging = true
            NSCursor.resizeUpDown.push()
            onDragStateChange(true)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        let proposed = startHeight + (startMouseY - NSEvent.mouseLocation.y)
        onResize(proposed, false)
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        let proposed = startHeight + (startMouseY - NSEvent.mouseLocation.y)
        onResize(proposed, true)
        endDrag()
    }

    private func endDrag() {
        guard isDragging else { return }
        isDragging = false
        NSCursor.pop()
        onDragStateChange(false)
        window?.invalidateCursorRects(for: self)
    }
}

private struct SidebarWidthResizeHandle: NSViewRepresentable {
    let currentWidth: () -> CGFloat
    let onResize: (CGFloat, Bool) -> Void

    func makeNSView(context: Context) -> SidebarResizeHandleView {
        let view = SidebarResizeHandleView()
        view.currentWidth = currentWidth
        view.onResize = onResize
        return view
    }

    func updateNSView(_ nsView: SidebarResizeHandleView, context: Context) {
        nsView.currentWidth = currentWidth
        nsView.onResize = onResize
    }
}

private final class SidebarResizeHandleView: NSView {
    var currentWidth: () -> CGFloat = { CGFloat(PanelSize.defaultSidebarWidth) }
    var onResize: (CGFloat, Bool) -> Void = { _, _ in }

    private var isDragging = false
    private var startMouseX: CGFloat = 0
    private var startWidth: CGFloat = 0

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func setFrameOrigin(_ newOrigin: NSPoint) {
        super.setFrameOrigin(newOrigin)
        if !isDragging {
            window?.invalidateCursorRects(for: self)
        }
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .resizeLeftRight)
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            endDrag()
        }
    }

    override func mouseDown(with event: NSEvent) {
        startMouseX = NSEvent.mouseLocation.x
        startWidth = currentWidth()
        if !isDragging {
            isDragging = true
            NSCursor.resizeLeftRight.push()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        let proposed = startWidth + (NSEvent.mouseLocation.x - startMouseX)
        onResize(proposed, false)
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        let proposed = startWidth + (NSEvent.mouseLocation.x - startMouseX)
        onResize(proposed, true)
        endDrag()
    }

    private func endDrag() {
        guard isDragging else { return }
        isDragging = false
        NSCursor.pop()
        window?.invalidateCursorRects(for: self)
    }
}
