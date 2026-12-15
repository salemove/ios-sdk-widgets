import UIKit

extension SecureConversations.WelcomeViewSwiftUI {
    struct Props: Equatable {
        struct FilePickerButton: Equatable {
            let isEnabled: Bool
            let tap: Command<UIView>
        }

        struct WarningMessage: Equatable {
            let text: String
            let animated: Bool
        }

        enum SendMessageButton: Equatable {
            case active(AsyncCmd)
            case loading
            case disabled
        }

        let style: SecureConversations.WelcomeStyle
        let checkMessageButtonTap: Cmd
        let filePickerButton: FilePickerButton?
        let sendMessageButton: SendMessageButton?
        let messageTextViewProps: MessageTextView.Props?
        let warningMessage: WarningMessage
        let fileUploadListProps: SecureConversations.FileUploadListView.Props
        let headerProps: Header.Props
        let isUiHidden: Bool
    }
}

extension SecureConversations.WelcomeViewSwiftUI.Props.WarningMessage: ExpressibleByStringLiteral {
    init(stringLiteral value: String) {
        text = value
        animated = false
    }
}
