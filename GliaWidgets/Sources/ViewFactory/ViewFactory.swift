import UIKit

class ViewFactory {
    private(set) var theme: Theme
    let environment: Environment
    let messageRenderer: MessageRenderer?

    init(
        with theme: Theme,
        messageRenderer: MessageRenderer?,
        environment: Environment
    ) {
        self.theme = theme
        self.messageRenderer = messageRenderer
        self.environment = environment
    }

    func overrideTheme(with newTheme: Theme) {
        theme = newTheme
    }

    func makeChatView(
        endCmd: AsyncCmd,
        closeCmd: AsyncCmd,
        backCmd: AsyncCmd
    ) -> ChatView {
        return ChatView(
            with: theme.chat,
            messageRenderer: messageRenderer,
            environment: .create(with: environment),
            props: Self.chatHeaderProps(
                theme: theme,
                endCmd: endCmd,
                closeCmd: closeCmd,
                backCmd: backCmd
            )
        )
    }

    static func chatHeaderProps(
        theme: Theme,
        endCmd: AsyncCmd,
        closeCmd: AsyncCmd,
        backCmd: AsyncCmd
    ) -> ChatView.Props {
        let backButton = theme.chat.header.backButton.map { HeaderButton.Props(tap: .async(backCmd), style: $0) }

        return .init(
            header: .init(
                title: theme.chat.title,
                effect: .none,
                endButton: .init(style: theme.chat.header.endButton, tap: .async(endCmd), accessibilityIdentifier: "header_end_button"),
                backButton: backButton,
                closeButton: .init(tap: .async(closeCmd), style: theme.chat.header.closeButton),
                style: theme.chat.header
            )
        )
    }

    func makeCallView(
        endCmd: AsyncCmd,
        closeCmd: AsyncCmd,
        backCmd: AsyncCmd
    ) -> CallView {
        return CallView(
            with: theme.call,
            environment: .create(with: environment),
            props: Self.callHeaderProps(
                theme: theme,
                endCmd: endCmd,
                closeCmd: closeCmd,
                backCmd: backCmd
            )
        )
    }

    static func callHeaderProps(
        theme: Theme,
        endCmd: AsyncCmd,
        closeCmd: AsyncCmd,
        backCmd: AsyncCmd
    ) -> CallView.Props {
        let backButton = theme.call.header.backButton.map { HeaderButton.Props(tap: .async(backCmd), style: $0) }

        return .init(
            header: .init(
                title: "",
                effect: .none,
                endButton: .init(style: theme.call.header.endButton, tap: .async(endCmd), accessibilityIdentifier: "header_end_button"),
                backButton: backButton,
                closeButton: .init(tap: .async(closeCmd), style: theme.call.header.closeButton),
                style: theme.call.header
            )
        )
    }

    func makeAlertView() -> AlertView {
        return AlertView(with: theme.alert)
    }

    func makeBubbleView() -> BubbleView {
        return BubbleView(
            with: theme.minimizedBubble,
            environment: .create(with: environment)
        )
    }

    func makeSecureConversationsWelcomeView(
        props: SecureConversations.WelcomeView.Props,
        environment: SecureConversations.WelcomeView.Environemnt
    ) -> SecureConversations.WelcomeView {
        return .init(props: props, environment: environment)
    }
}
