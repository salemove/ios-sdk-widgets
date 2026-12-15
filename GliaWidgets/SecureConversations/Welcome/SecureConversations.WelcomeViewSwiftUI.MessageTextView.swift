import SwiftUI

extension SecureConversations.WelcomeViewSwiftUI {
    struct MessageTextView: View {
        private static let textInset: CGFloat = 16
        // `TextEditor` keeps the default `UITextView` insets, which can not be changed
        // before iOS 16: 8 points above and below the text and 5 points on its sides.
        private static let editorVerticalInset: CGFloat = 8
        private static let editorHorizontalInset: CGFloat = 5

        let props: Props
        let isFocused: FocusState<Bool>.Binding

        var body: some View {
            let style: MessageTextViewStateStyle = isFocused.wrappedValue
                ? props.style.activeStyle
                : props.style.normalStyle
            ZStack(alignment: .topLeading) {
                editor(style: style)
                if isPlaceholderVisible {
                    placeholder(style: style)
                }
            }
            .background(SwiftUI.Color(style.backgroundColor))
            .cornerRadius(style.cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: style.cornerRadius)
                    .strokeBorder(SwiftUI.Color(style.borderColor), lineWidth: style.borderWidth)
            )
        }
    }
}

private extension SecureConversations.WelcomeViewSwiftUI.MessageTextView {
    var isPlaceholderVisible: Bool {
        props.text.isEmpty && !isFocused.wrappedValue
    }

    var text: Binding<String> {
        Binding(
            get: { props.text },
            set: { props.textChanged($0) }
        )
    }

    func editor(style: MessageTextViewStateStyle) -> some View {
        TextEditor(text: text)
            .setFont(style.textFont, textStyle: style.textFontStyle)
            .setColor(style.textColor)
            .hiddenEditorBackground()
            .focused(isFocused)
            .padding(.vertical, Self.textInset - Self.editorVerticalInset)
            .padding(.horizontal, Self.textInset - Self.editorHorizontalInset)
            .migrationAccessibilityIdentifier("secureConversations_welcome_textView")
    }

    func placeholder(style: MessageTextViewStateStyle) -> some View {
        Text(style.placeholderText)
            .setFont(style.placeholderFont, textStyle: style.textFontStyle)
            .setColor(style.placeholderColor)
            .padding(Self.textInset)
            .allowsHitTesting(false)
            .migrationAccessibilityHidden(true)
    }
}

private extension View {
    @ViewBuilder
    func hiddenEditorBackground() -> some View {
        if #available(iOS 16.0, *) {
            scrollContentBackground(.hidden)
        } else {
            self
        }
    }
}

extension SecureConversations.WelcomeViewSwiftUI.MessageTextView {
    struct Props: Equatable {
        let style: SecureConversations.WelcomeStyle.MessageTextViewStyle
        let text: String
        let textChanged: Command<String>
    }
}

protocol MessageTextViewStateStyle {
    var placeholderText: String { get }
    var placeholderFont: UIFont { get }
    var placeholderColor: UIColor { get }
    var textFont: UIFont { get }
    var textFontStyle: UIFont.TextStyle { get }
    var textColor: UIColor { get }
    var borderColor: UIColor { get }
    var borderWidth: Double { get }
    var cornerRadius: Double { get }
    var backgroundColor: UIColor { get }
}

extension SecureConversations.WelcomeStyle.MessageTextViewNormalStyle: MessageTextViewStateStyle {}
extension SecureConversations.WelcomeStyle.MessageTextViewActiveStyle: MessageTextViewStateStyle {}
