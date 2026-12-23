import SwiftUI

extension SecureConversations.WelcomeViewSwiftUI {
    final class Model: ObservableObject {
        @Published var props: Props
        let environment: Environment

        init(props: Props, environment: Environment) {
            self.props = props
            self.environment = environment
        }
    }
}

extension SecureConversations.WelcomeViewSwiftUI.Model {
    func makeHeaderModel() -> HeaderSwiftUI.Model {
        let style = props.style.header
        let backButton = style.backButton.map {
            HeaderButtonSwiftUI.Model(
                tap: props.backTap,
                style: $0,
                accessibilityIdentifier: "header_back_button",
                isEnabled: true,
                isHidden: false
            )
        }

        return .init(
            title: props.style.headerTitle,
            effect: .none,
            endButton: .init(
                style: style.endButton,
                accessibilityIdentifier: "header_end_button",
                isEnabled: false,
                isHidden: true
            ),
            backButton: backButton,
            closeButton: .init(
                tap: props.closeTap,
                style: style.closeButton,
                accessibilityIdentifier: "header_close_button",
                isEnabled: true,
                isHidden: false
            ),
            style: style,
            environment: .init(uiApplication: environment.uiApplication)
        )
    }
}

extension SecureConversations.WelcomeViewSwiftUI {
    struct Environment {
        let uiApplication: UIKitBased.UIApplication
        let uiScreen: UIKitBased.UIScreen
        let notificationCenter: FoundationBased.NotificationCenter
    }
}

extension SecureConversations.WelcomeViewSwiftUI.Environment {
    static func create(with environment: SecureConversations.WelcomeViewController.Environment) -> Self {
        .init(
            uiApplication: environment.uiApplication,
            uiScreen: environment.uiScreen,
            notificationCenter: environment.notificationCenter
        )
    }
}
