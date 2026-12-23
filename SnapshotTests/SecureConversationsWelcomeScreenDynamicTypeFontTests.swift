@testable import GliaWidgets
import SnapshotTesting
import XCTest

// swiftlint:disable type_name
final class SecureConversationsWelcomeScreenDynamicTypeFontTests: SnapshotTestCase {
    let theme = Theme.mock()

    func test_welcomeView_extra3Large() {
        let props = Self.makeWelcomeProps(
            theme: theme.secureConversationsWelcome,
            uploads: []
        )
        let viewController = SecureConversations.WelcomeViewController(
            viewModel: .init(environment: .mock, availability: .mock()),
            props: props,
            environment: .mock()
        )
        viewController.assertSnapshot(as: .extra3LargeFont, in: .portrait)
        viewController.assertSnapshot(as: .extra3LargeFont, in: .landscape)
    }

    func test_welcomeWithAttachments_extra3Large() {
        let props = Self.makeWelcomeProps(
            theme: theme.secureConversationsWelcome,
            uploads: [
                uploadedFileProps(),
                failedFileUploadProps()
            ]
        )
        let viewController = SecureConversations.WelcomeViewController(
            viewModel: .init(environment: .mock, availability: .mock()),
            props: props,
            environment: .mock()
        )
        viewController.assertSnapshot(as: .extra3LargeFont, in: .portrait)
        viewController.assertSnapshot(as: .extra3LargeFont, in: .landscape)
    }

    func test_welcomeViewController_withValidationError_extra3Large() {
        let props = Self.makeWelcomeProps(theme: theme.secureConversationsWelcome, warningMessage: "This is warning message")
        let viewController = SecureConversations.WelcomeViewController(
            viewModel: .init(environment: .mock, availability: .mock()),
            props: props,
            environment: .mock()
        )
        viewController.assertSnapshot(as: .extra3LargeFont, in: .portrait)
        viewController.assertSnapshot(as: .extra3LargeFont, in: .landscape)
    }

    // MARK: - Helpers

    func uploadedFileProps() -> SecureConversations.FileUploadView.Props {
        .init(
            id: "id-a",
            style: .messageCenter(theme.secureConversationsWelcome.attachmentListStyle.item),
            state: .uploaded(.init(localFile: .mock())),
            removeTapped: .nop,
            isEnabled: true
        )
    }

    func failedFileUploadProps() -> SecureConversations.FileUploadView.Props {
        .init(
            id: "id-b",
            style: .messageCenter(theme.secureConversationsWelcome.attachmentListStyle.item),
            state: .error(.network),
            removeTapped: .nop,
            isEnabled: true
        )
    }

    static func makeWelcomeProps(
        theme: SecureConversations.WelcomeStyle,
        uploads: [SecureConversations.FileUploadView.Props] = [],
        warningMessage: String = ""
    ) -> SecureConversations.WelcomeViewSwiftUI.Props {
        var style = theme
        style.header.backButton = Theme.mock().chat.header.backButton
        return .init(
            style: style,
            checkMessageButtonTap: .nop,
            filePickerButton: .init(isEnabled: true, tap: .nop),
            sendMessageButton: .active(.nop),
            messageTextViewProps: .init(
                style: theme.messageTextViewStyle,
                text: "Lorem Ipsum is simply dummy text of the printing and typesetting industry.",
                textChanged: .nop
            ),
            warningMessage: warningMessage,
            fileUploadListProps: .init(
                maxUnscrollableViews: 3,
                style: .messageCenter(
                    .init(
                        item: .init(
                            enabled: .init(
                                filePreview: .mock,
                                uploading: .mock,
                                uploaded: .mock,
                                error: .mock,
                                progressColor: Color.primary,
                                errorProgressColor: Color.systemNegative,
                                progressBackgroundColor: .clear,
                                removeButtonImage: .mock,
                                removeButtonColor: Color.baseShade,
                                backgroundColor: Color.baseNeutral
                            ),
                            disabled: .init(
                                filePreview: .mock,
                                uploading: .mock,
                                uploaded: .mock,
                                error: .mock,
                                progressColor: Color.primary,
                                errorProgressColor: Color.systemNegative,
                                progressBackgroundColor: .clear,
                                removeButtonImage: .mock,
                                removeButtonColor: Color.baseShade,
                                backgroundColor: Color.baseNeutral
                            )
                        )
                    )
                ),
                uploads: .init(uploads),
                isScrollingEnabled: true,
                preferredContentSizeCategoryChanged: .nop
            ),
            backTap: .nop,
            closeTap: .nop,
            isUiHidden: false
        )
    }
}
// swiftlint:enable type_name
