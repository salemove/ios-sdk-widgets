import Foundation
@testable import GliaWidgets

extension SecureConversations.WelcomeViewSwiftUI.Props {
    static var mock: Self = {
        let welcomeStyle = Theme().secureConversationsWelcomeStyle

        return .init(
            style: welcomeStyle,
            checkMessageButtonTap: .nop,
            filePickerButton: .init(isEnabled: true, tap: .nop),
            sendMessageButton: .active(.nop),
            messageTextViewProps: .init(
                style: welcomeStyle.messageTextViewStyle,
                text: "Test",
                textChanged: .nop
            ),
            warningMessage: "",
            fileUploadListProps: SecureConversations.FileUploadListView.Props.mock,
            backTap: .nop,
            closeTap: .nop,
            isUiHidden: false
        )
    }()
}
