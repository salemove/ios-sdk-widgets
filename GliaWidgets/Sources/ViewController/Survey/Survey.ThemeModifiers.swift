import SwiftUI

extension SwiftUI.View {
    func setTextStyle(_ style: Theme.Text) -> some SwiftUI.View {
        self
            .setFont(style.font, textStyle: style.textStyle)
            .setColor(UIColor(hex: style.color))
    }

    @ViewBuilder
    func applyLayer(_ layer: Theme.Layer) -> some SwiftUI.View {
        let border = RoundedRectangle(cornerRadius: layer.cornerRadius)
            .strokeBorder(layer.borderColor.swiftUIColor(), lineWidth: layer.borderWidth)
        if let background = layer.background {
            self
                .applyColorTypeBackground(background)
                .cornerRadius(layer.cornerRadius)
                .overlay(border)
        } else {
            self.overlay(border)
        }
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
