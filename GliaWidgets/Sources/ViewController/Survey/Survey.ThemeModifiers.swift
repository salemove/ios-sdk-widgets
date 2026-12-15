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

extension Theme.SurveyStyle.OptionButton {
    func text(for state: Survey.OptionState) -> Theme.Text {
        switch state {
        case .active: return normalText
        case .highlighted: return highlightedText
        case .selected: return selectedText
        }
    }

    func layer(for state: Survey.OptionState) -> Theme.Layer {
        switch state {
        case .active: return normalLayer
        case .highlighted: return highlightedLayer
        case .selected: return selectedLayer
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
