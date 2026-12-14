@_spi(GliaWidgets) internal import GliaCoreSDK
import XCTest
@testable import GliaWidgets

final class ChatViewTest: XCTestCase {

    var view: ChatView!

    func test_contentForChatItemIsChoiceCardIfThereIsBrokenMetadata() throws {
        let env = EngagementView.Environment(
            data: .failing,
            uuid: { .mock },
            gcd: .failing,
            imageViewCache: .failing,
            timerProviding: .failing,
            uiApplication: .failing,
            uiScreen: .failing,
            combineScheduler: .mock
        )
        view = ChatView(
            with: .mock(),
            messageRenderer: .webRenderer,
            environment: env,
            props: .init(header: .mock())
        )
        let metadataDecodingContainer = try CoreSdkMessageMetadataContainer(
            jsonData: "{ }".data(using: .utf8)!
        ).container
        let message = ChatMessage.mock(
            sender: .operator,
            attachment: ChatAttachment.mock(
                type: .singleChoice,
                files: nil,
                imageUrl: nil,
                options: nil
            ),
            metadata: MessageMetadata(container: metadataDecodingContainer)
        )
        let item = try XCTUnwrap(ChatItem(
            with: message,
            isCustomCardSupported: true
        ))
        switch view.content(for: item) {
        case .choiceCard:
            break
        default:
            XCTFail("Content should be .choiceCard")
        }
    }

    @MainActor
    func test_viewIsReleasedOnceModuleIsClosedWithResponseCardsInTranscript() async throws {
        guard #available(iOS 17, *) else {
            throw XCTSkip("""
                This test does not pass on OS lower than iOS 17, but actual fix work well.
                So it was decided to leave it for local usage and for future,
                once target device version will be bumped.
            """)
        }
        var coordinatorEnv = EngagementCoordinator.Environment.failing
        coordinatorEnv.dismissManager.dismissViewControllerAnimateWithCompletion = { _, _, completion in
            completion?()
        }
        coordinatorEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        coordinatorEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        coordinatorEnv.createFileUploadListModel = { _ in .mock() }
        let window = UIWindow(frame: .zero)
        window.rootViewController = .init()
        window.makeKeyAndVisible()
        coordinatorEnv.uiApplication.windows = { [window] }
        coordinatorEnv.loadChatMessagesFromHistory = { true }
        coordinatorEnv.getCurrentEngagement = { nil }
        coordinatorEnv.isAuthenticated = { true }
        coordinatorEnv.maximumUploads = { 1 }
        coordinatorEnv.getNonTransferredSecureConversationEngagement = { nil }
        coordinatorEnv.gcd = .live
        var logger = CoreSdkClient.Logger.failing
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        logger.warningClosure = { _, _, _, _ in }
        coordinatorEnv.log = logger
        coordinatorEnv.createEntryWidget = { _ in .mock() }
        let options: [ChatChoiceCardOption] = [try .mock()]
        coordinatorEnv.fetchChatHistory = {
            .init(messages: [
                .mock(attachment: .mock(
                    type: .singleChoice,
                    files: [],
                    imageUrl: nil,
                    options: options
                ))
            ])
        }
        let coordinator = EngagementCoordinator.mock(
            engagementLaunching: .direct(kind: .chat),
            environment: coordinatorEnv
        )
        weak var controller: ChatViewController?
        weak var viewModel: ChatViewModel?

        var closingViewModel: ChatViewModel? = try autoreleasepool {
            coordinator.start()

            let chatController = try XCTUnwrap(coordinator.navigationPresenter.viewControllers.last as? ChatViewController)
            let chatViewModel = try XCTUnwrap(chatController.viewModel.engagementModel as? ChatViewModel)
            controller = chatController
            viewModel = chatViewModel
            chatViewModel.interactorEvent(.stateChanged(.ended(.byVisitor)))
            return chatViewModel
        }
        await closingViewModel?.navigationEvent(.closeTapped)
        closingViewModel = nil

        await assertChatViewIsReleased(controller: { controller }, viewModel: { viewModel })
    }

    @MainActor
    func test_headerCloseCommandFinishesEngagementOnceAwaited() async throws {
        let viewModel = ChatViewModel.mock()
        let controller = await ChatViewController.mock(chatViewModel: viewModel)
        var isFinished = false
        viewModel.engagementDelegate = { event in
            if case .finished = event { isFinished = true }
        }
        // An ended engagement closes without a confirmation alert.
        viewModel.interactor.state = .ended(.byVisitor)
        let chatView = try XCTUnwrap(controller.view as? ChatView)
        guard case let .async(close) = chatView.props.header.closeButton?.tap else {
            return XCTFail("Expected async action")
        }

        await close()

        XCTAssertTrue(isFinished)
    }

    private func assertChatViewIsReleased(
        controller: @escaping () -> ChatViewController?,
        viewModel: @escaping () -> ChatViewModel?,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        await waitUntil(file: file, line: line) {
            controller() == nil && viewModel() == nil
        }
    }

    @MainActor
    func test_isTopBannerHiddenWhenIsTopBannerAllowedIsFalse() async throws {
        let env = EngagementView.Environment(
            data: .failing,
            uuid: { .mock },
            gcd: .failing,
            imageViewCache: .failing,
            timerProviding: .failing,
            uiApplication: .failing,
            uiScreen: .failing,
            combineScheduler: .mock
        )
        view = ChatView(
            with: .mock(),
            messageRenderer: .webRenderer,
            environment: env,
            props: .init(header: .mock())
        )

        var entryWidgetEnv = EntryWidget.Environment.mock()
        let queueId = "queueId"
        let mockQueue = Queue.mock(id: queueId, media: [.text, .audio, .messaging])
        let queuesMonitor = QueuesMonitor.mock(
            getQueues: { [mockQueue] },
            queueUpdatesStream: { _ in
                AsyncThrowingStream { continuation in
                    continuation.yield(mockQueue)
                    continuation.finish()
                }
            }
        )
        _ = try await queuesMonitor.fetchAndMonitorQueues(queuesIds: [queueId])
        entryWidgetEnv.queuesMonitor = queuesMonitor
        let entryWidget = EntryWidget(
            queueIds: [queueId],
            configuration: .default,
            environment: entryWidgetEnv
        )
        view.entryWidget = entryWidget

        view.setIsTopBannerAllowed(true)
        XCTAssertFalse(view.isTopBannerHidden)

        view.setIsTopBannerAllowed(false)
        XCTAssertTrue(view.isTopBannerHidden)
    }
}
