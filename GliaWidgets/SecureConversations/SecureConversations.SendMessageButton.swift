import SwiftUI

extension SecureConversations {
    struct SendMessageButton: View {
        let state: WelcomeViewSwiftUI.Props.SendMessageButton
        let style: WelcomeStyle.SendButtonStyle

        var body: some View {
            let appearance = Appearance(state: state, style: style)
            SwiftUI.Button {
                guard case let .active(sendMessage) = state else { return }
                Task { await sendMessage() }
            } label: {
                HStack(spacing: 11) {
                    if let activityIndicatorColor = appearance.activityIndicatorColor {
                        ActivityIndicator(color: activityIndicatorColor)
                            .frame(width: 24, height: 24)
                    }
                    Text(appearance.title)
                        .setFont(appearance.font, textStyle: appearance.textStyle)
                        .setColor(appearance.textColor)
                        .multilineTextAlignment(.center)
                }
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(SwiftUI.Color(appearance.backgroundColor))
                .cornerRadius(appearance.cornerRadius)
                .overlay(
                    RoundedRectangle(cornerRadius: appearance.cornerRadius)
                        .strokeBorder(SwiftUI.Color(appearance.borderColor), lineWidth: appearance.borderWidth)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(StaticButtonStyle())
            .migrationAccessibilityLabel(appearance.accessibilityLabel)
            .migrationAccessibilityHint(appearance.accessibilityHint)
            .migrationAccessibilityIdentifier("secureConversations_welcomeSend_button")
        }
    }

    /// Button style without the pressed state, like the UIKit controls this screen used to have.
    struct StaticButtonStyle: ButtonStyle {
        func makeBody(configuration: ButtonStyleConfiguration) -> some View {
            configuration.label
        }
    }
}

private extension SecureConversations.SendMessageButton {
    struct Appearance {
        let title: String
        let font: UIFont
        let textStyle: UIFont.TextStyle
        let textColor: UIColor
        let backgroundColor: UIColor
        let borderColor: UIColor
        let borderWidth: Double
        let cornerRadius: Double
        let activityIndicatorColor: UIColor?
        let accessibilityLabel: String
        let accessibilityHint: String

        init(
            state: SecureConversations.WelcomeViewSwiftUI.Props.SendMessageButton,
            style: SecureConversations.WelcomeStyle.SendButtonStyle
        ) {
            switch state {
            case .active:
                self.init(enabledStyle: style.enabledStyle)
            case .disabled:
                self.init(disabledStyle: style.disabledStyle)
            case .loading:
                self.init(loadingStyle: style.loadingStyle)
            }
        }

        init(enabledStyle: SecureConversations.WelcomeStyle.SendButtonEnabledStyle) {
            title = enabledStyle.title
            font = enabledStyle.font
            textStyle = enabledStyle.textStyle
            textColor = enabledStyle.textColor
            backgroundColor = enabledStyle.backgroundColor
            borderColor = enabledStyle.borderColor
            borderWidth = enabledStyle.borderWidth
            cornerRadius = enabledStyle.cornerRadius
            activityIndicatorColor = nil
            accessibilityLabel = enabledStyle.accessibility.label
            accessibilityHint = enabledStyle.accessibility.hint
        }

        init(disabledStyle: SecureConversations.WelcomeStyle.SendButtonDisabledStyle) {
            title = disabledStyle.title
            font = disabledStyle.font
            textStyle = disabledStyle.textStyle
            textColor = disabledStyle.textColor
            backgroundColor = disabledStyle.backgroundColor
            borderColor = disabledStyle.borderColor
            borderWidth = disabledStyle.borderWidth
            cornerRadius = disabledStyle.cornerRadius
            activityIndicatorColor = nil
            accessibilityLabel = disabledStyle.accessibility.label
            accessibilityHint = disabledStyle.accessibility.hint
        }

        init(loadingStyle: SecureConversations.WelcomeStyle.SendButtonLoadingStyle) {
            title = loadingStyle.title
            font = loadingStyle.font
            textStyle = loadingStyle.textStyle
            textColor = loadingStyle.textColor
            backgroundColor = loadingStyle.backgroundColor
            borderColor = loadingStyle.borderColor
            borderWidth = loadingStyle.borderWidth
            cornerRadius = loadingStyle.cornerRadius
            activityIndicatorColor = loadingStyle.activityIndicatorColor
            accessibilityLabel = loadingStyle.accessibility.label
            accessibilityHint = loadingStyle.accessibility.hint
        }
    }
}
