import Foundation

extension WebMessageCardView {
    struct Environment {
        /// Monotonic time, so that changing the device clock does not affect the input window.
        var uptime: () -> TimeInterval
    }
}

extension WebMessageCardView.Environment {
    static let live = Self(uptime: { ProcessInfo.processInfo.systemUptime })
}

#if DEBUG
extension WebMessageCardView.Environment {
    static func mock(uptime: @escaping () -> TimeInterval = { 0 }) -> Self {
        .init(uptime: uptime)
    }
}
#endif
