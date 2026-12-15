import UIKit

extension SecureConversations.WelcomeViewSwiftUI {
    struct Props: Equatable {
        struct FilePickerButton: Equatable {
            let isEnabled: Bool
            let tap: Command<UIView>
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
        let warningMessage: String
        let fileUploadListProps: SecureConversations.FileUploadListView.Props
        let backTap: Cmd
        let closeTap: Cmd
        let isUiHidden: Bool
    }
}
