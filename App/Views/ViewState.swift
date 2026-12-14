import SwiftUI

/// `@State` resolves to a macro in the macOS 26 SDK, and the Command Line Tools don't ship its plugin.
/// This alias uses the property wrapper directly so the app builds without Xcode.
typealias ViewState<Value> = SwiftUI.State<Value>
