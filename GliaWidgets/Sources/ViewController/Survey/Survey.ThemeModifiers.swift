import SwiftUI

extension SwiftUI.View {
    func setTextStyle(_ style: Theme.Text) -> some SwiftUI.View {
        self
            .setFont(style.font, textStyle: style.textStyle)
            .setColor(UIColor(hex: style.color))
    }

    func applyLayer(_ layer: Theme.Layer) -> some SwiftUI.View {
        self
            .background(layer.background.map(Survey.background))
            .cornerRadius(layer.cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: layer.cornerRadius)
                    .strokeBorder(layer.borderColor.swiftUIColor(), lineWidth: layer.borderWidth)
            )
    }
}

extension Survey {
    /// Gradients run from leading to trailing edge, as they do in the UIKit screens.
    static func background(_ colorType: ColorType) -> Background {
        Background(colorType, startPoint: .leading, endPoint: .trailing)
    }
}

extension Survey {
    /// Button style that leaves the label untouched while pressed.
    struct PlainButtonStyle: ButtonStyle {
        func makeBody(configuration: ButtonStyleConfiguration) -> some SwiftUI.View {
            configuration.label
        }
    }
}

extension NSTextAlignment {
    var textAlignment: TextAlignment {
        switch self {
        case .center: return .center
        case .right: return .trailing
        default: return .leading
        }
    }

    var frameAlignment: Alignment {
        switch self {
        case .center: return .center
        case .right: return .trailing
        default: return .leading
        }
    }
}
