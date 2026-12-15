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
            Self.makeHeaderButtonModel(
                tap: $0.tap,
                style: $0.style,
                accessibilityIdentifier: "header_back_button",
                isHidden: false
            )
        }
        let closeButton = Self.makeHeaderButtonModel(
            tap: headerProps.closeButton?.tap ?? .nop,
            style: headerProps.closeButton?.style ?? headerProps.style.closeButton,
            accessibilityIdentifier: "header_close_button",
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

    private static func makeHeaderButtonModel(
        tap: ActionButton.Tap,
        style: HeaderButtonStyle,
        accessibilityIdentifier: String,
        isHidden: Bool
    ) -> HeaderButtonSwiftUI.Model {
        let model = HeaderButtonSwiftUI.Model(
            style: style,
            accessibilityIdentifier: accessibilityIdentifier,
            isEnabled: true,
            isHidden: isHidden
        )
        switch tap {
        case let .sync(command):
            model.tap = command
        case let .async(command):
            model.asyncTap = command
        }
        return model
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
