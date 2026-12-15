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
            let style = props.resolvedStyle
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
            .onChange(of: isFocused.wrappedValue) { isFocused in
                props.activeChanged?(isFocused)
            }
            .onChange(of: props.isActive) { isActive in
                isFocused.wrappedValue = isActive
            }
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
            set: { props.textChanged?($0) }
        )
    }

    func editor(style: ResolvedStyle) -> some View {
        TextEditor(text: text)
            .setFont(style.textFont, textStyle: style.textFontStyle)
            .setColor(style.textColor)
            .hiddenEditorBackground()
            .focused(isFocused)
            .disabled(!props.isEnabled)
            .padding(.vertical, Self.textInset - Self.editorVerticalInset)
            .padding(.horizontal, Self.textInset - Self.editorHorizontalInset)
            .migrationAccessibilityIdentifier("secureConversations_welcome_textView")
    }

    func placeholder(style: ResolvedStyle) -> some View {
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

// MARK: - Props
extension SecureConversations.WelcomeViewSwiftUI.MessageTextView {
    enum Props: Equatable {
        struct NormalState: Equatable {
            let style: SecureConversations.WelcomeStyle.MessageTextViewStyle
            let text: String
            let activeChanged: Command<Bool>
        }

        struct ActiveState: Equatable {
            let style: SecureConversations.WelcomeStyle.MessageTextViewStyle
            let text: String
            let textChanged: Command<String>
            let activeChanged: Command<Bool>?
        }

        struct DisabledState: Equatable {
            let style: SecureConversations.WelcomeStyle.MessageTextViewStyle
            let text: String
        }

        case normal(NormalState)
        case active(ActiveState)
        case disabled(DisabledState)
    }
}

extension SecureConversations.WelcomeViewSwiftUI.MessageTextView.Props {
    var text: String {
        switch self {
        case let .normal(state): return state.text
        case let .active(state): return state.text
        case let .disabled(state): return state.text
        }
    }

    var textChanged: Command<String>? {
        guard case let .active(state) = self else { return nil }
        return state.textChanged
    }

    var activeChanged: Command<Bool>? {
        switch self {
        case let .normal(state): return state.activeChanged
        case let .active(state): return state.activeChanged
        case .disabled: return nil
        }
    }

    var isEnabled: Bool {
        guard case .disabled = self else { return true }
        return false
    }

    var isActive: Bool {
        guard case .active = self else { return false }
        return true
    }

    var resolvedStyle: SecureConversations.WelcomeViewSwiftUI.MessageTextView.ResolvedStyle {
        switch self {
        case let .normal(state): return .init(normalStyle: state.style.normalStyle)
        case let .active(state): return .init(activeStyle: state.style.activeStyle)
        case let .disabled(state): return .init(disabledStyle: state.style.disabledStyle)
        }
    }
}

// MARK: - Style of the current state
extension SecureConversations.WelcomeViewSwiftUI.MessageTextView {
    struct ResolvedStyle: Equatable {
        var placeholderText: String
        var placeholderFont: UIFont
        var placeholderColor: UIColor
        var textFont: UIFont
        var textFontStyle: UIFont.TextStyle
        var textColor: UIColor
        var borderColor: UIColor
        var borderWidth: Double
        var cornerRadius: Double
        var backgroundColor: UIColor
    }
}

extension SecureConversations.WelcomeViewSwiftUI.MessageTextView.ResolvedStyle {
    init(activeStyle: SecureConversations.WelcomeStyle.MessageTextViewActiveStyle) {
        self.init(
            placeholderText: activeStyle.placeholderText,
            placeholderFont: activeStyle.placeholderFont,
            placeholderColor: activeStyle.placeholderColor,
            textFont: activeStyle.textFont,
            textFontStyle: activeStyle.textFontStyle,
            textColor: activeStyle.textColor,
            borderColor: activeStyle.borderColor,
            borderWidth: activeStyle.borderWidth,
            cornerRadius: activeStyle.cornerRadius,
            backgroundColor: activeStyle.backgroundColor
        )
    }

    init(disabledStyle: SecureConversations.WelcomeStyle.MessageTextViewDisabledStyle) {
        self.init(
            placeholderText: disabledStyle.placeholderText,
            placeholderFont: disabledStyle.placeholderFont,
            placeholderColor: disabledStyle.placeholderColor,
            textFont: disabledStyle.textFont,
            textFontStyle: disabledStyle.textFontStyle,
            textColor: disabledStyle.textColor,
            borderColor: disabledStyle.borderColor,
            borderWidth: disabledStyle.borderWidth,
            cornerRadius: disabledStyle.cornerRadius,
            backgroundColor: disabledStyle.backgroundColor
        )
    }

    init(normalStyle: SecureConversations.WelcomeStyle.MessageTextViewNormalStyle) {
        self.init(
            placeholderText: normalStyle.placeholderText,
            placeholderFont: normalStyle.placeholderFont,
            placeholderColor: normalStyle.placeholderColor,
            textFont: normalStyle.textFont,
            textFontStyle: normalStyle.textFontStyle,
            textColor: normalStyle.textColor,
            borderColor: normalStyle.borderColor,
            borderWidth: normalStyle.borderWidth,
            cornerRadius: normalStyle.cornerRadius,
            backgroundColor: normalStyle.backgroundColor
        )
    }
}
