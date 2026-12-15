import SwiftUI

extension Survey {
    struct CheckboxView: SwiftUI.View {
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

            init(
                title: String = "",
                state: State = .active,
                onSelection: @escaping () -> Void = {}
            ) {
                self.title = title
                self.state = state
                self.onSelection = onSelection
            }
        }

        let props: Props
        let style: Theme.SurveyStyle.Checkbox
        let textStyle: Theme.Text
        let checkedTintColor: UIColor

        var body: some SwiftUI.View {
            SwiftUI.Button(action: props.onSelection) {
                HStack(alignment: .top, spacing: 8) {
                    checkbox
                    Text(props.title)
                        .setFont(style.title.font, textStyle: style.title.textStyle)
                        .setColor(UIColor(hex: textStyle.color))
                        .multilineTextAlignment(style.title.alignment.textAlignment)
                        .fixedSize(horizontal: false, vertical: true)
                        .maxWidth(alignment: style.title.alignment.frameAlignment)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(Survey.PlainButtonStyle())
            .accessibilityElement(children: .ignore)
            .migrationAccessibilityLabel(props.accessibility.label)
            .migrationAccessibilityAddTrait(.isButton)
        }

        private var checkbox: some SwiftUI.View {
            SwiftUI.Image(uiImage: Asset.surveyCheckbox.image)
                .frame(minWidth: 24, minHeight: 24)
                .overlay(checkmark)
        }

        @ViewBuilder
        private var checkmark: some SwiftUI.View {
            switch props.state {
            case .selected, .highlighted:
                SwiftUI.Image(uiImage: Asset.surveyCheckboxChecked.image)
                    .setColor(checkedTintColor)
            case .active:
                EmptyView()
            }
        }
    }
}
