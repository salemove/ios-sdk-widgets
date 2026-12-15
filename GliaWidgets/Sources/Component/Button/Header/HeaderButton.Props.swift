import Foundation

extension HeaderButton {
    struct Props: Equatable {
        var tap: ActionButton.Tap
        var style: HeaderButtonStyle
        var size: CGSize

        init(
            tap: ActionButton.Tap = .nop,
            style: HeaderButtonStyle,
            size: CGSize = CGSize(width: 30, height: 30)
        ) {
            self.tap = tap
            self.style = style
            self.size = size
        }
    }
}
