import SwiftUI

extension Survey {
    struct ButtonView: SwiftUI.View {
        enum State {
            case active, highlighted, selected
        }

        struct Props {
            let title: String
            let state: State
            let onSelection: () -> Void

            var accessibility: Accessibility {
                var label: String {
                    switch state {
                    case .selected:
                        return Localization.Survey.Question.OptionButton.Selected.Accessibility.label
                            .withButtonTitle(title)
                    case .active, .highlighted:
                        return Localization.Survey.Question.OptionButton.Unselected.Accessibility.label
                            .withButtonTitle(title)
                    }
                }
                return .init(label: label)
            }
        }

        let props: Props
        let style: Theme.SurveyStyle.OptionButton
        let minWidth: CGFloat
        let minHeight: CGFloat

        var body: some SwiftUI.View {
            SwiftUI.Button(action: props.onSelection) {
                Text(props.title)
                    .setTextStyle(textStyle)
                    .lineLimit(1)
                    .padding(16)
                    .frame(minWidth: minWidth, minHeight: minHeight)
                    .frame(maxHeight: .infinity)
                    .applyLayer(layerStyle)
                    .contentShape(Rectangle())
            }
            .buttonStyle(Survey.PlainButtonStyle())
            .migrationAccessibilityLabel(props.accessibility.label)
        }

        private var textStyle: Theme.Text {
            switch props.state {
            case .active: return style.normalText
            case .highlighted: return style.highlightedText
            case .selected: return style.selectedText
            }
        }

        private var layerStyle: Theme.Layer {
            switch props.state {
            case .active: return style.normalLayer
            case .highlighted: return style.highlightedLayer
            case .selected: return style.selectedLayer
            }
        }
    }
}
