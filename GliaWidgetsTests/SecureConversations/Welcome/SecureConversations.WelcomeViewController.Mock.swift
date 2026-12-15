import Foundation
@testable import GliaWidgets

extension SecureConversations.WelcomeViewController.Props {
    static var mock: Self = {
        let viewFactory: ViewFactory = .mock()
        let welcomeStyle = viewFactory.theme.secureConversationsWelcomeStyle
        let filePickerButton = SecureConversations.WelcomeViewSwiftUI.Props.FilePickerButton(
            isEnabled: true,
            tap: .nop
        )
        let messageTextViewProps = SecureConversations.WelcomeViewSwiftUI.MessageTextView.Props.active(
            .init(
                style: viewFactory.theme.secureConversationsWelcomeStyle.messageTextViewStyle,
                text: "Test",
                textChanged: .nop,
                activeChanged: .nop
            )
        )

        return .welcome(
            .init(
                style: welcomeStyle,
                checkMessageButtonTap: .nop,
                filePickerButton: filePickerButton,
                sendMessageButton: SecureConversations.WelcomeViewSwiftUI.Props.SendMessageButton.active(.nop),
                messageTextViewProps: messageTextViewProps,
                warningMessage: SecureConversations.WelcomeViewSwiftUI.Props.WarningMessage(stringLiteral: ""),
                fileUploadListProps: SecureConversations.FileUploadListView.Props.mock,
                headerProps: .createNewProps(with: "", props: .mock()),
                isUiHidden: false
            )
        )
    }()
}
