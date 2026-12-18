import SwiftUI

extension SecureConversations {
    struct SendMessageButton: View {
        let state: WelcomeViewSwiftUI.Props.SendMessageButton
        let style: WelcomeStyle.SendButtonStyle

        var body: some View {
            switch state {
            case .active:
                content(style: style.enabledStyle)
            case .disabled:
                content(style: style.disabledStyle)
            case .loading:
                content(style: style.loadingStyle)
            }
        }
    }
}

private extension SecureConversations.SendMessageButton {
    func content<Style: SendButtonStateStyle>(style stateStyle: Style) -> some View {
        HStack(spacing: 11) {
            if case .loading = state {
                SecureConversations.ActivityIndicator(color: style.loadingStyle.activityIndicatorColor)
                    .frame(width: 24, height: 24)
            }
            Text(stateStyle.title)
                .setFont(stateStyle.font, textStyle: stateStyle.textStyle)
                .setColor(stateStyle.textColor)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(SwiftUI.Color(stateStyle.backgroundColor))
        .cornerRadius(stateStyle.cornerRadius)
        .overlay(
            RoundedRectangle(cornerRadius: stateStyle.cornerRadius)
                .strokeBorder(SwiftUI.Color(stateStyle.borderColor), lineWidth: stateStyle.borderWidth)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            guard case let .active(sendMessage) = state else { return }
            Task { await sendMessage() }
        }
        .accessibilityElement(children: .ignore)
        .migrationAccessibilityLabel(stateStyle.accessibility.label)
        .migrationAccessibilityHint(stateStyle.accessibility.hint)
        .migrationAccessibilityAddTrait(.isButton)
        .migrationAccessibilityIdentifier("secureConversations_welcomeSend_button")
    }
}

protocol SendButtonStateStyle {
    associatedtype Accessibility: SendButtonStateAccessibility

    var title: String { get }
    var font: UIFont { get }
    var textStyle: UIFont.TextStyle { get }
    var textColor: UIColor { get }
    var backgroundColor: UIColor { get }
    var borderColor: UIColor { get }
    var borderWidth: Double { get }
    var cornerRadius: Double { get }
    var accessibility: Accessibility { get }
}

protocol SendButtonStateAccessibility {
    var label: String { get }
    var hint: String { get }
}

extension SecureConversations.WelcomeStyle.SendButtonEnabledStyle: SendButtonStateStyle {}
extension SecureConversations.WelcomeStyle.SendButtonDisabledStyle: SendButtonStateStyle {}
extension SecureConversations.WelcomeStyle.SendButtonLoadingStyle: SendButtonStateStyle {}
extension SecureConversations.WelcomeStyle.SendButtonEnabledStyle.Accessibility: SendButtonStateAccessibility {}
extension SecureConversations.WelcomeStyle.SendButtonDisabledStyle.Accessibility: SendButtonStateAccessibility {}
extension SecureConversations.WelcomeStyle.SendButtonLoadingStyle.Accessibility: SendButtonStateAccessibility {}
