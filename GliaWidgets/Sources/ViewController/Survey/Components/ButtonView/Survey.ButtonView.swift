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
                // The side padding gives way before the title does, so that a row of
                // buttons still shows every title whole at the largest text sizes.
                HStack(spacing: 0) {
                    sidePadding
                    Text(title)
                        .setTextStyle(style.text(for: state))
                        .lineLimit(1)
                        .fixedSize()
                    sidePadding
                }
                .padding(.vertical, 16)
                .frame(minWidth: minWidth, minHeight: minHeight, maxHeight: .infinity)
                .applyLayer(style.layer(for: state))
                .contentShape(Rectangle())
            }
            .migrationAccessibilityLabel(state.accessibilityLabel(title: title))
        }

        private var sidePadding: some SwiftUI.View {
            Spacer(minLength: 8)
                .frame(maxWidth: 16)
        }
    }
}
