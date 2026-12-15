import SwiftUI

extension CallVisualizer.VisitorCodeView {
    struct NumberView: View {
        let character: Character
        let style: NumberSlotStyle

        var body: some View {
            Text(String(character))
                .setFont(style.numberFont, textStyle: style.numberStyle)
                .setColor(style.numberColor)
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 60)
                // UIKit draws `ColorType` gradients from left to right.
                .background(Background(style.backgroundColor, startPoint: .leading, endPoint: .trailing))
                .cornerRadius(style.cornerRadius)
                .overlay(
                    RoundedRectangle(cornerRadius: style.cornerRadius)
                        .stroke(style.borderColor.swiftUIColor(), lineWidth: style.borderWidth)
                )
                .migrationAccessibilityLabel(String(character))
        }
    }
}
