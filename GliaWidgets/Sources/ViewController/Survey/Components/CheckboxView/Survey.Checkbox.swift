import SwiftUI

extension Survey {
    struct CheckboxView: SwiftUI.View {
        let title: String
        let state: OptionState
        let style: Theme.SurveyStyle.Checkbox
        let checkedTintColor: UIColor
        let onSelection: () -> Void

        var body: some SwiftUI.View {
            SwiftUI.Button(action: onSelection) {
                HStack(alignment: .top, spacing: 8) {
                    SwiftUI.Image(uiImage: Asset.surveyCheckbox.image)
                        .frame(minWidth: 24, minHeight: 24)
                        .overlay(checkmark)
                        // As in the UIKit row, only the title gives the row its height.
                        .frame(height: 0, alignment: .top)
                    Text(title)
                        .setTextStyle(style.title)
                        .multilineTextAlignment(style.title.alignment.textAlignment)
                        .fixedSize(horizontal: false, vertical: true)
                        .maxWidth(alignment: style.title.alignment.frameAlignment)
                }
                .contentShape(Rectangle())
            }
            .migrationAccessibilityLabel(state.accessibilityLabel(title: title))
        }

        @ViewBuilder
        private var checkmark: some SwiftUI.View {
            if state == .selected {
                SwiftUI.Image(uiImage: Asset.surveyCheckboxChecked.image)
                    .setColor(checkedTintColor)
            }
        }
    }
}
