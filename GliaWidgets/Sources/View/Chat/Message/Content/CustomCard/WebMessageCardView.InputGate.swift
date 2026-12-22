import Foundation

extension WebMessageCardView {
    /// Lets one bridge call through shortly after each visitor input.
    struct InputGate {
        static let window: TimeInterval = 2

        private var lastInputTime: TimeInterval?

        mutating func registerInput(at time: TimeInterval) {
            lastInputTime = time
        }

        mutating func allowsCall(at time: TimeInterval) -> Bool {
            guard let inputTime = lastInputTime else { return false }
            lastInputTime = nil
            return time - inputTime <= Self.window
        }
    }
}
