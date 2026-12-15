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
        let headerProps = props.headerProps
        let backButton = headerProps.backButton.map {
            HeaderButtonSwiftUI.Model(
                tap: Self.command(for: $0.tap),
                style: $0.style,
                accessibilityIdentifier: "header_back_button",
                isEnabled: true,
                isHidden: false
            )
        }
        let closeButton = HeaderButtonSwiftUI.Model(
            tap: headerProps.closeButton.map { Self.command(for: $0.tap) } ?? .nop,
            style: headerProps.closeButton?.style ?? headerProps.style.closeButton,
            accessibilityIdentifier: "header_close_button",
            isEnabled: true,
            isHidden: headerProps.closeButton == nil
        )
        let endButton = ActionButtonSwiftUI.Model(
            style: headerProps.style.endButton,
            accessibilityIdentifier: "header_end_button",
            isEnabled: false,
            isHidden: true
        )

        return .init(
            title: headerProps.title,
            effect: .none,
            endButton: endButton,
            backButton: backButton,
            closeButton: closeButton,
            style: headerProps.style,
            environment: .init(uiApplication: environment.uiApplication)
        )
    }

    private static func command(for tap: ActionButton.Tap) -> Cmd {
        switch tap {
        case let .sync(command):
            return command
        case let .async(command):
            return Cmd { Task { await command() } }
        }
    }
}

extension SecureConversations.WelcomeViewSwiftUI {
    struct Environment {
        let uiApplication: UIKitBased.UIApplication
        let uiScreen: UIKitBased.UIScreen
    }
}

extension SecureConversations.WelcomeViewSwiftUI.Environment {
    static func create(with environment: SecureConversations.WelcomeViewController.Environment) -> Self {
        .init(
            uiApplication: environment.uiApplication,
            uiScreen: environment.uiScreen
        )
    }
}
