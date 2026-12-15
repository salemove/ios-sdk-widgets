import SwiftUI

extension Survey {
    struct ValidationErrorView: SwiftUI.View {
        let style: Theme.SurveyStyle.ValidationError

        var body: some SwiftUI.View {
            HStack(alignment: .center, spacing: 8) {
                SwiftUI.Image(uiImage: Asset.surveyValidationError.image.withRenderingMode(.alwaysTemplate))
                    .resizable()
                    .frame(width: 16, height: 16)
                Text(style.message)
                    .setFont(style.font, textStyle: .caption1)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .setColor(UIColor(hex: style.color))
            .maxWidth(alignment: .leading)
            .accessibilityElement(children: .ignore)
            .migrationAccessibilityLabel(style.accessibility.label)
        }
    }
}
