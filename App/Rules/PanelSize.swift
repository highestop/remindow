import Foundation

enum PanelSize {
    static let defaultWidth: Double = 600
    static let defaultHeight: Double = 500
    static let minimumHeight: Double = 360
    static let heightDefaultsKey = "panelHeight"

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
}
