import SwiftUI

extension Survey {
    struct OptionButtonsRow<Value: Hashable>: SwiftUI.View {
        let options: [Survey.Option<Value>]
        let selected: Survey.Option<Value>?
        let showValidationError: Bool
        let style: Theme.SurveyStyle.OptionButton
        let minWidth: CGFloat
        let minHeight: CGFloat

        var body: some SwiftUI.View {
            HStack(spacing: 16) {
                ForEach(options, id: \.value) { option in
                    ButtonView(
                        title: option.name,
                        state: state(for: option),
                        style: style,
                        minWidth: minWidth,
                        minHeight: minHeight,
                        onSelection: { option.select(option) }
                    )
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .maxWidth(alignment: .leading)
        }

        private func state(for option: Survey.Option<Value>) -> OptionState {
            if option == selected {
                return .selected
            }
            return showValidationError ? .highlighted : .active
        }
    }
}
