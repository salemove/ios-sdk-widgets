import SwiftUI

extension Survey {
    struct ButtonView: SwiftUI.View {
        let title: String
        let state: OptionState
        let style: Theme.SurveyStyle.OptionButton
        let minWidth: CGFloat
        let minHeight: CGFloat
        let onSelection: () -> Void

        var body: some SwiftUI.View {
            SwiftUI.Button(action: onSelection) {
                Text(title)
                    .setTextStyle(style.text(for: state))
                    .lineLimit(1)
                    .padding(16)
                    .frame(minWidth: minWidth, minHeight: minHeight, maxHeight: .infinity)
                    .applyLayer(style.layer(for: state))
                    .contentShape(Rectangle())
            }
            .migrationAccessibilityLabel(state.accessibilityLabel(title: title))
        }
    }
}
