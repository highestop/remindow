import Foundation

enum PanelSize {
    static let defaultWidth: Double = 600
    static let defaultHeight: Double = 500
    static let minimumHeight: Double = 360
    static let defaultSidebarWidth: Double = 184
    static let minimumSidebarWidth: Double = 176
    static let maximumSidebarWidth: Double = 280
    static let minimumContentWidth: Double = 300
    static let heightDefaultsKey = "panelHeight"
    static let sidebarWidthDefaultsKey = "sidebarWidth"

    static func clampedWidth(available: Double?) -> Double {
        guard let available else { return defaultWidth }
        return min(defaultWidth, max(1, available)).rounded()
    }

    static func clampedHeight(preferred: Double?, available: Double?) -> Double {
        let base = preferred.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? defaultHeight
        guard let available else { return max(base, minimumHeight).rounded() }
        let upper = max(1, available)
        let lower = min(minimumHeight, upper)
        return min(max(base, lower), upper).rounded()
    }

    static func clampedSidebarWidth(preferred: Double?, panelWidth: Double) -> Double {
        let base = preferred.flatMap { $0.isFinite && $0 > 0 ? $0 : nil } ?? defaultSidebarWidth
        let availableForSidebar = max(1, panelWidth - minimumContentWidth)
        let upper = min(maximumSidebarWidth, availableForSidebar)
        let lower = min(minimumSidebarWidth, upper)
        return min(max(base, lower), upper).rounded()
    }
}
