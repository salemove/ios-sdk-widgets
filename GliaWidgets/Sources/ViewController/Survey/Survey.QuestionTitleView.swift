import SwiftUI

extension Survey {
    struct QuestionTitleView: SwiftUI.View {
        let title: String
        let isRequired: Bool
        let accessibilityValue: String?
        let style: Theme.Text

        var body: some SwiftUI.View {
            text
                .setFont(style.font, textStyle: style.textStyle)
                .multilineTextAlignment(style.alignment.textAlignment)
                .fixedSize(horizontal: false, vertical: true)
                .maxWidth(alignment: style.alignment.frameAlignment)
                .accessibilityElement(children: .ignore)
                .migrationAccessibilityLabel(title)
                .accessibilityValue(accessibilityValue ?? "")
                .migrationAccessibilityAddTrait(.isStaticText)
        }

        private var text: Text {
            let title = Text(title).foregroundColor(UIColor(hex: style.color).swiftUIColor())
            guard isRequired else { return title }
            return title + Text("*").foregroundColor(UIColor.red.swiftUIColor())
        }
    }
}
