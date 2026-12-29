@_spi(GliaWidgets) internal import GliaCoreSDK
// swiftlint:disable:next blanket_disable_command
// swiftlint:disable file_length type_body_length function_body_length force_unwrapping trailing_whitespace unused_closure_parameter
// swiftlint:disable:next blanket_disable_command
// swiftlint:disable vertical_whitespace_opening_braces xctfail_message empty_enum_arguments
@testable import GliaWidgets
import Combine
import XCTest

class ChatViewModelTests: XCTestCase {

    var viewModel: ChatViewModel!

    override func tearDown() {
        viewModel = nil
        super.tearDown()
    }

    func test__choiceOptionSelected() async throws {

        enum Call { case sendSelectedOptionValue }
        var calls = [Call]()

        var fileManager = FoundationBased.FileManager.failing
        fileManager.urlsForDirectoryInDomainMask = { _, _ in [URL(fileURLWithPath: "/i/m/mocked/url")] }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let choiceCardMock = try ChatChoiceCardOption.mock()
        viewModel = .init(
            interactor: .mock(),
            call: .init(with: nil),
            unreadMessages: .init(with: 0),
            showsCallBubble: true,
            isCustomCardSupported: false,
            isWindowVisible: .init(with: true),
            startAction: .none,
            deliveredStatusText: "Delivered",
            failedToDeliverStatusText: "Failed",
            chatType: .nonAuthenticated,
            replaceExistingEnqueueing: false,
            environment: .init(
                secureConversations: .failing,
                fetchFile: { _, _ in .mock() },
                uploadFileToEngagement: { _, _ in
                    try await Task.sleep(nanoseconds: UInt64.max)
                    throw CancellationError()
                },
                fileManager: fileManager,
                data: .failing,
                date: { Date.mock },
                gcd: .live,
                uiScreen: .failing,
                createThumbnailGenerator: { .failing },
                createFileDownload: { _, _, _ in
                    .mock(
                        file: .mock(),
                        storage: FileSystemStorage.failing,
                        environment: .failing
                    )
                },
                loadChatMessagesFromHistory: { true },
                fetchSiteConfigurations: { try .mock() },
                getCurrentEngagement: { nil },
                getNonTransferredSecureConversationEngagement: { nil },
                timerProviding: .mock,
                uuid: { .mock },
                uiApplication: .mock,
                fetchChatHistory: { .init(messages: []) },
                fetchOlderChatHistory: { _ in .init(messages: []) },
                fileUploadListStyle: .mock,
                createFileUploadListModel: { _ in
                    .mock()
                },
                createSendMessagePayload: { text, attachment in
                    if text == choiceCardMock.text,
                       attachment?.type == .singleChoiceResponse {
                        calls.append(.sendSelectedOptionValue)
                    }
                    return .mock()
                },
                proximityManager: .mock,
                log: .mock,
                cameraDeviceManager: { .mock },
                flipCameraButtonStyle: .nop,
                alertManager: .mock(),
                isAuthenticated: { false },
                notificationCenter: .mock,
                markUnreadMessagesDelay: { .mock },
                combineScheduler: .mock,
                createEntryWidget: { _ in .mock() },
                topBannerItemsStyle: .mock(),
                switchToEngagement: .nop,
                shouldShowLeaveSecureConversationDialog: { _ in false },
                viewFactory: .mock()
            ),
            maximumUploads: { 2 }
        )

        await viewModel.sendChoiceCardResponse(choiceCardMock, to: "mocked-message-id")

        XCTAssertEqual(calls, [.sendSelectedOptionValue])
    }

    func test_secureTranscriptChatTypeCases() throws {
        let viewModel: ChatViewModel = .mock(chatType: .secureTranscript(upgradedFromChat: false))
        viewModel.update(for: .enqueueing(.chat))
        XCTAssertEqual(viewModel.queueOperatorSection.itemCount, 0)
        viewModel.handle(pendingMessage: .mock())
        XCTAssertEqual(viewModel.queueOperatorSection.itemCount, 1)
    }

    func test_authenticatedChatTypeCases() throws {
        let viewModel: ChatViewModel = .mock(chatType: .authenticated)
        viewModel.update(for: .enqueueing(.chat))
        XCTAssertEqual(viewModel.queueOperatorSection.itemCount, 1)
        viewModel.handle(pendingMessage: .mock())
        XCTAssertEqual(viewModel.queueOperatorSection.itemCount, 1)
    }

    func test_nonAuthenticatedChatTypeCases() throws {
        let viewModel: ChatViewModel = .mock(chatType: .nonAuthenticated)
        viewModel.update(for: .enqueueing(.chat))
        XCTAssertEqual(viewModel.queueOperatorSection.itemCount, 1)
        viewModel.handle(pendingMessage: .mock())
        XCTAssertEqual(viewModel.queueOperatorSection.itemCount, 1)
    }

    func test_chatTypeResponse() throws {
        var chatType = ChatCoordinator.chatType(
            isTransferredToSecureConversations: false,
            startWithSecureTranscriptFlow: true,
            isAuthenticated: true
        )
        XCTAssertEqual(chatType, .secureTranscript(upgradedFromChat: false))
        chatType = ChatCoordinator.chatType(
            isTransferredToSecureConversations: true,
            startWithSecureTranscriptFlow: false,
            isAuthenticated: false
        )
        XCTAssertEqual(chatType, .secureTranscript(upgradedFromChat: true))
        chatType = ChatCoordinator.chatType(
            isTransferredToSecureConversations: false,
            startWithSecureTranscriptFlow: false,
            isAuthenticated: true
        )
        XCTAssertEqual(chatType, .authenticated)
        chatType = ChatCoordinator.chatType(
            isTransferredToSecureConversations: false,
            startWithSecureTranscriptFlow: false,
            isAuthenticated: false
        )
        XCTAssertEqual(chatType, .nonAuthenticated)
    }

    func test_onInteractorStateEngagedClearsChatQueueSection() throws {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.log.infoClosure = { _, _, _, _ in }
        viewModelEnv.log.prefixedClosure = { _ in viewModelEnv.log }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let interactor: Interactor = .mock()
        interactor.setCurrentEngagement(.mock())
        let viewModel: ChatViewModel = .mock(interactor: interactor, environment: viewModelEnv)
        let queueSectionIndex: Int = viewModel.queueOperatorSection.index
        let mockOperator: CoreSdkClient.Operator = .mock()

        XCTAssertEqual(0, viewModel.numberOfItems(in: queueSectionIndex))
        viewModel.update(for: .enqueueing(.chat))
        XCTAssertEqual(1, viewModel.numberOfItems(in: queueSectionIndex))
        viewModel.update(for: .engaged(mockOperator))
        XCTAssertEqual(0, viewModel.numberOfItems(in: queueSectionIndex))
    }

    func test_onEngagementTransferringAddsTransferringItemToTheEndOfChat() throws {
        var interactorEnv: Interactor.Environment = .failing
        interactorEnv.gcd.mainQueue.async = { $0() }
        interactorEnv.log.infoClosure = { _, _, _, _ in }
        interactorEnv.log.prefixedClosure = { _ in interactorEnv.log }
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        var logger = CoreSdkClient.Logger.failing
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        viewModelEnv.log = logger
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let interactor: Interactor = .mock(environment: interactorEnv)
        let viewModel: ChatViewModel = .mock(interactor: interactor, environment: viewModelEnv)

        interactor.onEngagementTransferring()

        let lastSectionIndex = viewModel.numberOfSections - 1
        let lastSectionLastItemIndex = viewModel.numberOfItems(in: lastSectionIndex) - 1
        let lastItemKind = viewModel.item(for: lastSectionLastItemIndex, in: lastSectionIndex).kind

        XCTAssertEqual(lastItemKind, .transferring)
    }

    func test_onEngagementTransferRemovesTransferringItemFromChat() throws {
        var interactorEnv: Interactor.Environment = .failing
        interactorEnv.gcd.mainQueue.async = { $0() }
        interactorEnv.log.infoClosure = { _, _, _, _ in }
        interactorEnv.log.prefixedClosure = { _ in interactorEnv.log }
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.log.infoClosure = { _, _, _, _ in }
        viewModelEnv.log.prefixedClosure = { _ in viewModelEnv.log }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        
        let interactor: Interactor = .mock(environment: interactorEnv)
        let viewModel: ChatViewModel = .mock(interactor: interactor, environment: viewModelEnv)

        interactor.onEngagementTransferring()

        let lastSectionIndex = viewModel.numberOfSections - 1
        let lastSectionLastItemIndex = viewModel.numberOfItems(in: lastSectionIndex) - 1
        let lastItemKind = viewModel.item(for: lastSectionLastItemIndex, in: lastSectionIndex).kind

        XCTAssertEqual(lastItemKind, .transferring)

        let mockOperator: CoreSdkClient.Operator = .mock()
        interactor.onEngagementTransfer([mockOperator])

        XCTAssertFalse(viewModel.messagesSection.items.contains(where: { $0.kind == .transferring }))
    }

    func test_onEngagementTransferAddsOperatorConnectedChatItemToTheEndOfChat() throws {
        var interactorEnv: Interactor.Environment = .failing
        interactorEnv.gcd.mainQueue.async = { $0() }
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.log.infoClosure = { _, _, _, _ in }
        viewModelEnv.log.prefixedClosure = { _ in viewModelEnv.log }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let interactor: Interactor = .mock(environment: interactorEnv)
        interactor.setCurrentEngagement(.mock())
        
        let viewModel: ChatViewModel = .mock(interactor: interactor, environment: viewModelEnv)
        let mockOperator: CoreSdkClient.Operator = .mock()
        let mockItemKind: ChatItem.Kind = .operatorConnected(name: nil, imageUrl: nil)

        interactor.onEngagementTransfer([mockOperator])

        let lastSectionIndex = viewModel.numberOfSections - 1
        let lastSectionLastItemIndex = viewModel.numberOfItems(in: lastSectionIndex) - 1
        let lastItemKind = viewModel.item(for: lastSectionLastItemIndex, in: lastSectionIndex).kind

        XCTAssertEqual(lastItemKind, mockItemKind)
    }

    func test__updateDoesNotCallSDKFetchSiteConfigurationsOnEnqueueingState() throws {
        // Given
        enum Calls { case fetchSiteConfigurations }
        var calls: [Calls] = []
        let interactorEnv = Interactor.Environment(coreSdk: .failing, queuesMonitor: .mock(), gcd: .mock, log: .mock)
        let interactor = Interactor.mock(environment: interactorEnv)
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fetchSiteConfigurations = {
            calls.append(.fetchSiteConfigurations)
            return try .mock()
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel = ChatViewModel.mock(interactor: interactor, environment: viewModelEnv)

        // When
        viewModel.update(for: .enqueueing(.chat))

        // Then
        XCTAssertEqual(calls, [])
    }

    func test__updateCallsSDKFetchSiteConfigurationsOnEngagedState() async throws {
        // Given
        enum Calls { case fetchSiteConfigurations }
        var calls: [Calls] = []
        var interactorEnv = Interactor.Environment.init(coreSdk: .failing, queuesMonitor: .mock(), gcd: .mock, log: .mock)
        var interactorLog = CoreSdkClient.Logger.failing
        interactorLog.infoClosure = { _, _, _, _ in }
        interactorLog.prefixedClosure = { _ in interactorLog }
        interactorEnv.log = interactorLog
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.setCurrentEngagement(.mock())
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.log.infoClosure = { _, _, _, _ in }
        viewModelEnv.log.prefixedClosure = { _ in viewModelEnv.log }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.fetchSiteConfigurations = {
            calls.append(.fetchSiteConfigurations)
            return try .mock()
        }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel = ChatViewModel.mock(interactor: interactor, environment: viewModelEnv)

        // When
        viewModel.update(for: .engaged(nil))
        await viewModel.updateFollowUp(for: .engaged(nil))

        XCTAssertEqual(calls, [.fetchSiteConfigurations])
	}

    func test_handleUrlWithPhoneOpensURLWithUIApplication() throws {
        enum Call: Equatable { case openUrl(URL) }

        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.uiApplication.open = {
            calls.append(.openUrl($0))
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(interactor: .mock(), environment: viewModelEnv)

        let telUrl = try XCTUnwrap(URL(string: "tel:12345678"))
        viewModel.linkTapped(telUrl)

        XCTAssertEqual(calls, [.openUrl(telUrl)])
    }

    func test_handleUrlWithEmailOpensURLWithUIApplication() throws {
        enum Call: Equatable { case openUrl(URL) }

        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.uiApplication.open = {
            calls.append(.openUrl($0))
        }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(interactor: .mock(), environment: viewModelEnv)

        let mailUrl = try XCTUnwrap(URL(string: "mailto:mock@mock.mock"))
        viewModel.linkTapped(mailUrl)

        XCTAssertEqual(calls, [.openUrl(mailUrl)])
    }

    func test_handleUrlWithLinkOpensCalsLinkTapped() throws {
        enum Call: Equatable { case canOpen(URL), open(URL) }
        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.uiApplication.canOpenURL = { url in
            calls.append(.canOpen(url))
            return true
        }
        viewModelEnv.uiApplication.open = { url in
            calls.append(.open(url))
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(
            interactor: .mock(),
            environment: viewModelEnv
        )

        let linkUrl = try XCTUnwrap(URL(string: "https://mock.mock"))
        viewModel.linkTapped(linkUrl)

        XCTAssertEqual(calls, [.open(linkUrl)])
    }
    
    func test_handleUrlThatCanNotBeOpenedShouldLog() throws {
        enum Call: Equatable { case canOpen(URL), log }
        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.uiApplication.canOpenURL = { url in
            calls.append(.canOpen(url))
            return false
        }
        viewModelEnv.uiApplication.open = { _ in
        }
        viewModelEnv.log.prefixedClosure = { prefix in
            calls.append(.log)
            return .mock
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(
            interactor: .mock(),
            environment: viewModelEnv
        )

        let unsupportedUrl = try XCTUnwrap(URL(string: "mock://mock"))
        viewModel.linkTapped(unsupportedUrl)

        XCTAssertEqual(calls, [.canOpen(unsupportedUrl), .log])
    }

    func test_handleUrlWithRandomScheme() throws {
        enum Call: Equatable { case canOpen(URL), open(URL) }

        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.uiApplication.canOpenURL = { url in
            calls.append(.canOpen(url))
            return true
        }
        viewModelEnv.uiApplication.open = {
            calls.append(.open($0))
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(interactor: .mock(), environment: viewModelEnv)

        let mockUrl = try XCTUnwrap(URL(string: "mock://mock"))
        viewModel.linkTapped(mockUrl)

        XCTAssertEqual(calls, [.canOpen(mockUrl), .open(mockUrl)])
    }

    func test_deliveryStatusText() async {
        let deliveredStatusText = "This message has been delivered"
        let messageContent = "Message"

        var environment: Interactor.Environment = .mock
        environment.coreSdk.sendMessageWithMessagePayload = { _ in
            let coreSdkMessage = Message(
                id: UUID().uuidString,
                content: messageContent,
                sender: MessageSender.mock,
                metadata: nil
            )
            return coreSdkMessage
        }

        // `sendMessageWithAttachment` goes through this method first, so if
        // we use the mocked one, which doesn't execute the completion,
        // `sendMessageWithAttachment` will not be executed.
        environment.coreSdk.configureWithConfiguration = { _ in }

        let viewModel: ChatViewModel = .mock(
            interactor: .mock(environment: environment),
            deliveredStatusText: deliveredStatusText
        )

        viewModel.action = { action in
            switch action {
            // `refreshRows` is the action called when a message is sent
            // and delivered.
            case .refreshRows(let row, let section, _):
                // As there is only one message refreshed because we
                // just send one message, the first row is retrieved.
                let item = viewModel.item(for: row.first!, in: section)
                if case .visitorMessage(_, let status) = item.kind {
                    XCTAssertEqual(status, deliveredStatusText)
                } else {
                    XCTFail("Refreshed message is of incorrect type.")
                }
            default: break
            }
        }

        viewModel.interactor.state = .engaged(nil)

        // Simulate typing and message and pressing the send button
        viewModel.event(.messageTextChanged(messageContent))
        await viewModel.asyncEvent(.sendTapped)
    }

    @MainActor
    func testMigrateSetsExpectedFieldsFromTranscriptModelAndCallsActions() async throws {
        typealias TranscriptModel = SecureConversations.TranscriptModel
        typealias FileUploadListViewModel = SecureConversations.FileUploadListViewModel
        var fileManager = FoundationBased.FileManager.failing
        fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }

        var transcriptModelEnv = TranscriptModel.Environment.failing
        transcriptModelEnv.fileManager = fileManager
        transcriptModelEnv.maximumUploads = { 2 }
        transcriptModelEnv.createEntryWidget = { _ in .mock() }
        var uploaderEnv = FileUploader.Environment.failing
        uploaderEnv.fileManager = fileManager
        let transcriptFileUploadListModelEnv = FileUploadListViewModel.Environment.failing(
            uploader: .mock(environment: uploaderEnv),
            scrollingBehaviour: .scrolling(.live)
        )
        let fileUpload = FileUpload.mock()
        fileUpload.environment.uploadFile = .toSecureMessaging { _, _ in try .mock() }
        transcriptFileUploadListModelEnv.uploader.uploads = [fileUpload]

        let transcriptFileUploadListModel = FileUploadListViewModel(environment: transcriptFileUploadListModelEnv)
        transcriptModelEnv.createFileUploadListModel = { _ in transcriptFileUploadListModel }
        transcriptModelEnv.getQueues = { [] }
        transcriptModelEnv.maximumUploads = { 2 }
        var logger = CoreSdkClient.Logger.failing
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        logger.warningClosure = { _, _, _, _ in }
        transcriptModelEnv.log = logger

        let availabilityEnv = SecureConversations.Availability.Environment(
            getQueues: transcriptModelEnv.getQueues,
            isAuthenticated: { true },
            log: logger,
            queuesMonitor: .mock(),
            getCurrentEngagement: { .mock() }
        )
        let transcriptModel = TranscriptModel(
            isCustomCardSupported: false,
            environment: transcriptModelEnv,
            availability: .init(
                environment: availabilityEnv
            ),
            deliveredStatusText: "",
            failedToDeliverStatusText: "",
            unreadMessages: ObservableValue<Int>.init(with: .zero),
            interactor: .failing
        )
        await transcriptModel.checkSecureConversationsAvailability()

        transcriptModel.sections[transcriptModel.pendingSection.index].append(.init(kind: .unreadMessageDivider))

        var chatViewModelEnv = ChatViewModel.Environment.failing()
        chatViewModelEnv.fileManager = fileManager
        chatViewModelEnv.createFileUploadListModel = {
            .mock(environment: $0)
        }
        chatViewModelEnv.uiApplication.preferredContentSizeCategory = { .unspecified }
        chatViewModelEnv.createEntryWidget = { _ in .mock() }
        let chatViewModel = ChatViewModel.mock(environment: chatViewModelEnv)
        var calls: [Call] = []
        chatViewModel.action = { action in
            switch action {
            case let .scrollToBottom(animated):
                calls.append(.scrollToBottom(animated: animated))
            default:
                break
            }
        }
        transcriptModel.event(.messageTextChanged("mock"))
        chatViewModel.migrate(from: transcriptModel)

        let itemKind = chatViewModel.pendingSection.items.first(
            where: {
                switch $0.kind {
                case .unreadMessageDivider:
                    return true
                default:
                    return false
                }
            }
        )
        // Make sure that pending section is shared with chat model.
        XCTAssertTrue(transcriptModel.pendingSection === chatViewModel.pendingSection)
        XCTAssertNotNil(itemKind)
        // Ensure that uploads migrated as well.
        XCTAssertTrue(try XCTUnwrap(chatViewModel.fileUploadListModel.environment.uploader.uploads.first) === fileUpload)
        XCTAssertNotNil(chatViewModel.fileUploadListModel.environment.uploader.uploads.first(where: {
            switch $0.environment.uploadFile {
            case .toEngagement:
                return true
            case .toSecureMessaging:
                return false
            }
        }))
        XCTAssertTrue(chatViewModel.isViewActive.value)
        XCTAssertEqual(chatViewModel.isViewLoaded, transcriptModel.isViewLoaded)
        XCTAssertEqual(chatViewModel.messageText, transcriptModel.messageText)
        enum Call: Equatable {
            case scrollToBottom(animated: Bool)
        }
        XCTAssertEqual(calls, [.scrollToBottom(animated: true)])
    }

    func test_messagesIdsFromHistoryAreStoredInHistoryMessageIds() async {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        let expectedMessageId = "expected_message_id".uppercased()
        viewModelEnv.fetchChatHistory = { .init(messages: [.mock(id: expectedMessageId)]) }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        await viewModel.start()
        XCTAssertEqual(viewModel.historyMessageIds, [expectedMessageId])
    }

    func test_messageReceivedFromSocketIsRemovedWhenSameMessageArrivesFromHistory() async {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        let expectedMessageId = "expected_message_id".uppercased()
        viewModelEnv.fetchChatHistory = { .init(messages: [.mock(id: expectedMessageId)]) }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)

        viewModel.interactorEvent(.receivedMessage(.mock(id: expectedMessageId)))
        XCTAssertEqual(viewModel.receivedMessageIds, [expectedMessageId])

        await viewModel.start()
        XCTAssertEqual(viewModel.historyMessageIds, [expectedMessageId])
        XCTAssertEqual(viewModel.receivedMessageIds, [])
        XCTAssertTrue(viewModel.messagesSection.items.isEmpty)
    }

    func test_messageReceivedFromSocketIsDiscarded() async {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        let expectedMessageId = "expected_message_id"
        viewModelEnv.fetchChatHistory = { .init(messages: [.mock(id: expectedMessageId)]) }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        await viewModel.start()
        var actions: [ChatViewModel.Action] = []
        viewModel.action = {
            actions.append($0)
        }
        viewModel.interactorEvent(.receivedMessage(.mock(id: expectedMessageId)))
        XCTAssertTrue(actions.isEmpty)
    }

    func test_messageReceivedFromSocketIsNotDiscarded() async {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.fetchChatHistory = { .init(messages: []) }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let messageId = "message_id"
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.isViewLoaded = true
        await viewModel.start()
        var actions: [ChatViewModel.Action] = []
        viewModel.action = {
            actions.append($0)
        }
        viewModel.interactorEvent(.receivedMessage(.mock(id: messageId)))
        enum Call {
            case quickReplyPropsUpdatedHidden
        }
        var calls: [Call] = []
        switch actions[0] {
        case .quickReplyPropsUpdated(.hidden):
            calls.append(.quickReplyPropsUpdatedHidden)
        default:
            break
        }
        XCTAssertEqual(viewModel.receivedMessageIds, [messageId.uppercased()])
    }

    func test_messageReceivedFromSocketWithSameIdIsDiscarded() async {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        let expectedMessageId = "expected_message_id"
        viewModelEnv.fetchChatHistory = { .init(messages: []) }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.isViewLoaded = true
        await viewModel.start()

        viewModel.interactorEvent(.receivedMessage(.mock(id: expectedMessageId)))
        viewModel.interactorEvent(.receivedMessage(.mock(id: expectedMessageId)))

        XCTAssertEqual(viewModel.messagesSection.items.count, 1)
        XCTAssertEqual(viewModel.receivedMessageIds, [expectedMessageId.uppercased()])
    }

    func test_messageReceivedFirstFromRestDiscardsSameOneFromSocket() async throws {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        var log = viewModelEnv.log
        log.prefixedClosure = { _ in log }
        log.infoClosure = { _, _, _, _ in }
        viewModelEnv.log = log
        let messageIdSuffix = "1D_123"
        let expectedMessageId = "expected_message_id"
        viewModelEnv.fetchChatHistory = { .init(messages: []) }
        viewModelEnv.createSendMessagePayload = {
            .mock(messageIdSuffix: messageIdSuffix, content: $0, attachment: $1)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let interactor = Interactor.failing
        interactor.setCurrentEngagement(.mock())
        var interactorLog = CoreSdkClient.Logger.failing
        interactorLog.infoClosure = { _, _, _, _ in }
        interactorLog.prefixedClosure = { _ in interactorLog }
        interactor.environment.log = interactorLog
        interactor.environment.gcd = .live
        interactor.environment.coreSdk.configureWithInteractor = { _ in }
        interactor.environment.coreSdk.configureWithConfiguration = { _ in }
        interactor.environment.coreSdk.sendMessagePreview = { _ in true }
        interactor.environment.coreSdk.sendMessageWithMessagePayload = { _ in
            return .mock(id: expectedMessageId)
        }
        interactor.environment.coreSdk.queueForEngagement = { _, _ in .mock }

        let viewModel: ChatViewModel = .mock(interactor: interactor, environment: viewModelEnv)
        viewModel.isViewLoaded = true
        await viewModel.start()
        interactor.state = .engaged(.mock())
        await viewModel.invokeSetTextAndSendMessage(text: "Mock send message.")

        viewModel.interactorEvent(.receivedMessage(.mock(id: expectedMessageId)))

        let lastMessage = viewModel.messagesSection.items.last?.kind
        var receivedMessage: ChatMessage?
        switch try XCTUnwrap(lastMessage) {
        case let .visitorMessage(message, _):
            receivedMessage = message
        default:
            XCTFail("Expected visitor message. Got \(String(describing: lastMessage)) instead.")
        }

        XCTAssertEqual(viewModel.messagesSection.items.count, 2)
        XCTAssertEqual(viewModel.receivedMessageIds, [expectedMessageId.uppercased()])
        XCTAssertEqual(try XCTUnwrap(receivedMessage).id, expectedMessageId)
    }

    func test_visitorEchoAfterSendResultReplacesBubbleContent() async throws {
        let messageId = "expected_message_id"
        let locallyMaskedText = "This is invalid_information"
        let serverMaskedText = "This is *******************"
        let viewModel = await makeEngagedViewModelForVisitorEcho { _ in
            .mock(id: messageId, content: locallyMaskedText)
        }
        await viewModel.invokeSetTextAndSendMessage(text: locallyMaskedText)
        let itemCountBeforeEcho = viewModel.messagesSection.items.count
        var refreshedRows: [[Int]] = []
        viewModel.action = { action in
            if case let .refreshRows(rows, _, _) = action {
                refreshedRows.append(rows)
            }
        }

        viewModel.interactorEvent(.receivedMessage(.mock(id: messageId, content: serverMaskedText)))

        let lastItem = try XCTUnwrap(viewModel.messagesSection.items.last?.kind)
        guard case let .visitorMessage(message, status) = lastItem else {
            return XCTFail("Expected visitor message. Got \(lastItem) instead.")
        }
        XCTAssertEqual(message.content, serverMaskedText)
        XCTAssertEqual(status, "Delivered")
        XCTAssertEqual(viewModel.messagesSection.items.count, itemCountBeforeEcho)
        XCTAssertEqual(viewModel.receivedMessageIds, [messageId.uppercased()])
        XCTAssertEqual(refreshedRows, [[itemCountBeforeEcho - 1]])
    }

    func test_visitorEchoWithBlankContentKeepsBubbleContent() async throws {
        let messageId = "expected_message_id"
        let sentText = "This is invalid_information"
        let viewModel = await makeEngagedViewModelForVisitorEcho { _ in
            .mock(id: messageId, content: sentText)
        }
        await viewModel.invokeSetTextAndSendMessage(text: sentText)
        var refreshedRows: [[Int]] = []
        viewModel.action = { action in
            if case let .refreshRows(rows, _, _) = action {
                refreshedRows.append(rows)
            }
        }

        viewModel.interactorEvent(.receivedMessage(.mock(id: messageId, content: "")))

        let lastItem = try XCTUnwrap(viewModel.messagesSection.items.last?.kind)
        guard case let .visitorMessage(message, status) = lastItem else {
            return XCTFail("Expected visitor message. Got \(lastItem) instead.")
        }
        XCTAssertEqual(message.content, sentText)
        XCTAssertEqual(status, "Delivered")
        XCTAssertTrue(refreshedRows.isEmpty)
    }

    func test_visitorEchoForEarlierMessageKeepsLaterDeliveredStatus() async throws {
        let viewModel = await makeEngagedViewModelForVisitorEcho { payload in
            .mock(id: payload.messageId.rawValue, content: payload.content)
        }
        await viewModel.invokeSetTextAndSendMessage(text: "First invalid_information")
        await viewModel.invokeSetTextAndSendMessage(text: "Second message")
        let sentMessages = visitorMessages(in: viewModel)
        XCTAssertEqual(sentMessages.count, 2)
        let firstMessageId = try XCTUnwrap(sentMessages.first?.message.id)

        viewModel.interactorEvent(.receivedMessage(.mock(id: firstMessageId, content: "First *******************")))

        let messages = visitorMessages(in: viewModel)
        XCTAssertEqual(messages.map(\.message.content), ["First *******************", "Second message"])
        XCTAssertEqual(messages.map(\.status), [nil, "Delivered"])
    }

    func test_operatorMessageWithKnownIdIsNotApplied() async throws {
        let messageId = "expected_message_id"
        let sentText = "Visitor text"
        let viewModel = await makeEngagedViewModelForVisitorEcho { _ in
            .mock(id: messageId, content: sentText)
        }
        await viewModel.invokeSetTextAndSendMessage(text: sentText)
        let itemCountBeforeEcho = viewModel.messagesSection.items.count

        viewModel.interactorEvent(.receivedMessage(.mock(
            id: messageId,
            content: "Operator text",
            sender: .init(type: .operator)
        )))

        XCTAssertEqual(visitorMessages(in: viewModel).map(\.message.content), [sentText])
        XCTAssertEqual(viewModel.messagesSection.items.count, itemCountBeforeEcho)
    }

    func test_messageReceivedFirstFromSocketDiscardsSameOneFromRest() async throws {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        var log = viewModelEnv.log
        log.prefixedClosure = { _ in log }
        log.infoClosure = { _, _, _, _ in }
        viewModelEnv.log = log
        let messageIdSuffix = "1D_123"
        let expectedMessageId = "expected_message_id"
        viewModelEnv.fetchChatHistory = { .init(messages: []) }
        viewModelEnv.createSendMessagePayload = {
            .mock(messageIdSuffix: messageIdSuffix, content: $0, attachment: $1)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let interactor = Interactor.failing
        interactor.setCurrentEngagement(.mock())
        var interactorLog = interactor.environment.log
        interactorLog.prefixedClosure = { _ in log }
        interactorLog.infoClosure = { _, _, _, _ in }
        interactor.environment.log = interactorLog
        interactor.environment.gcd = .live
        interactor.environment.coreSdk.configureWithInteractor = { _ in }
        interactor.environment.coreSdk.configureWithConfiguration = { _ in }
        interactor.environment.coreSdk.sendMessagePreview = { _ in true }
        interactor.environment.coreSdk.sendMessageWithMessagePayload = { [weak viewModel] _ in
            // Deliver message via socket before REST API response.
            viewModel?.interactorEvent(.receivedMessage(.mock(id: expectedMessageId)))
            return .mock(id: expectedMessageId)
        }
        interactor.environment.coreSdk.queueForEngagement = { _, _ in .mock }

        let viewModel: ChatViewModel = .mock(interactor: interactor, environment: viewModelEnv)
        viewModel.isViewLoaded = true
        await viewModel.start()
        viewModel.interactor.state = .enqueueing(.chat)
        interactor.state = .engaged(.mock())
        await viewModel.invokeSetTextAndSendMessage(text: "Mock send message.")
        viewModel.interactorEvent(.receivedMessage(.mock(id: expectedMessageId)))

        let lastMessage = viewModel.messagesSection.items.last?.kind
        var receivedMessage: ChatMessage?
        switch try XCTUnwrap(lastMessage) {
        case let .visitorMessage(message, _):
            receivedMessage = message
        default:
            XCTFail("Expected visitor message. Got \(String(describing: lastMessage)) instead.")
        }

        XCTAssertEqual(viewModel.messagesSection.items.count, 2)
        XCTAssertEqual(viewModel.receivedMessageIds, [expectedMessageId.uppercased()])
        XCTAssertEqual(try XCTUnwrap(receivedMessage).id, expectedMessageId)
    }

    private func makeEngagedViewModelForVisitorEcho(
        sendResult: @escaping (CoreSdkClient.SendMessagePayload) -> CoreSdkClient.Message
    ) async -> ChatViewModel {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        var log = viewModelEnv.log
        log.prefixedClosure = { _ in log }
        log.infoClosure = { _, _, _, _ in }
        viewModelEnv.log = log
        viewModelEnv.fetchChatHistory = { .init(messages: []) }
        viewModelEnv.createSendMessagePayload = {
            .mock(messageIdSuffix: UUID().uuidString, content: $0, attachment: $1)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let interactor = Interactor.failing
        interactor.setCurrentEngagement(.mock())
        var interactorLog = CoreSdkClient.Logger.failing
        interactorLog.infoClosure = { _, _, _, _ in }
        interactorLog.prefixedClosure = { _ in interactorLog }
        interactor.environment.log = interactorLog
        interactor.environment.gcd = .live
        interactor.environment.coreSdk.configureWithInteractor = { _ in }
        interactor.environment.coreSdk.configureWithConfiguration = { _ in }
        interactor.environment.coreSdk.sendMessagePreview = { _ in true }
        interactor.environment.coreSdk.sendMessageWithMessagePayload = { sendResult($0) }
        interactor.environment.coreSdk.queueForEngagement = { _, _ in .mock }

        let viewModel: ChatViewModel = .mock(interactor: interactor, environment: viewModelEnv)
        viewModel.isViewLoaded = true
        await viewModel.start()
        interactor.state = .engaged(.mock())
        return viewModel
    }

    private func visitorMessages(in viewModel: ChatViewModel) -> [(message: ChatMessage, status: String?)] {
        viewModel.messagesSection.items.compactMap { item in
            guard case let .visitorMessage(message, status) = item.kind else { return nil }
            return (message, status)
        }
    }

    func test_messageContainedInPendingSectionDiscardsOneDeliveredViaSocket() async throws {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.fetchChatHistory = { .init(messages: []) }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.isViewLoaded = true
        await viewModel.start()
        let messageIdSuffix = "1D_123"

        let outgoingMessage = OutgoingMessage(payload: .mock(messageIdSuffix: messageIdSuffix))
        viewModel.pendingSection.append(
            .init(kind: .outgoingMessage(outgoingMessage, error: nil))
        )

        viewModel.interactorEvent(.receivedMessage(.mock(id: outgoingMessage.payload.messageId.rawValue)))
        XCTAssertEqual(viewModel.messagesSection.items.count, 0)
        XCTAssertEqual(viewModel.receivedMessageIds, [])
    }

    func test_visitorEchoForPendingMessageReplacesPendingBubbleContent() async throws {
        let (viewModel, outgoingMessage) = await makeViewModelWithPendingMessage(
            content: "This is invalid_information",
            error: "Failed"
        )
        var refreshedRows: [(rows: [Int], section: Int)] = []
        viewModel.action = { action in
            if case let .refreshRows(rows, section, _) = action {
                refreshedRows.append((rows, section))
            }
        }

        viewModel.interactorEvent(.receivedMessage(.mock(
            id: outgoingMessage.payload.messageId.rawValue,
            content: "This is *******************"
        )))

        XCTAssertEqual(viewModel.pendingSection.items.count, 1)
        let pendingItem = try XCTUnwrap(viewModel.pendingSection.items.first?.kind)
        guard case let .outgoingMessage(pendingMessage, error) = pendingItem else {
            return XCTFail("Expected outgoing message. Got \(pendingItem) instead.")
        }
        XCTAssertEqual(pendingMessage.payload.content, "This is *******************")
        XCTAssertEqual(pendingMessage.payload.messageId, outgoingMessage.payload.messageId)
        XCTAssertEqual(error, "Failed")
        XCTAssertEqual(outgoingMessage.payload.content, "This is invalid_information")
        XCTAssertEqual(refreshedRows.map(\.rows), [[0]])
        XCTAssertEqual(refreshedRows.map(\.section), [viewModel.pendingSection.index])
        XCTAssertEqual(viewModel.messagesSection.items.count, 0)
        XCTAssertEqual(viewModel.receivedMessageIds, [])
    }

    func test_visitorEchoWithBlankContentKeepsPendingBubbleContent() async throws {
        let (viewModel, outgoingMessage) = await makeViewModelWithPendingMessage(content: "This is invalid_information")

        viewModel.interactorEvent(.receivedMessage(.mock(id: outgoingMessage.payload.messageId.rawValue, content: "")))

        let pendingItem = try XCTUnwrap(viewModel.pendingSection.items.first?.kind)
        guard case let .outgoingMessage(pendingMessage, _) = pendingItem else {
            return XCTFail("Expected outgoing message. Got \(pendingItem) instead.")
        }
        XCTAssertEqual(pendingMessage.payload.content, "This is invalid_information")
    }

    func test_operatorMessageWithPendingMessageIdKeepsPendingBubbleContent() async throws {
        let (viewModel, outgoingMessage) = await makeViewModelWithPendingMessage(content: "Visitor text")

        viewModel.interactorEvent(.receivedMessage(.mock(
            id: outgoingMessage.payload.messageId.rawValue,
            content: "Operator text",
            sender: .init(type: .operator)
        )))

        let pendingItem = try XCTUnwrap(viewModel.pendingSection.items.first?.kind)
        guard case let .outgoingMessage(pendingMessage, _) = pendingItem else {
            return XCTFail("Expected outgoing message. Got \(pendingItem) instead.")
        }
        XCTAssertEqual(pendingMessage.payload.content, "Visitor text")
    }

    private func makeViewModelWithPendingMessage(
        content: String,
        error: String? = nil
    ) async -> (ChatViewModel, OutgoingMessage) {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.fetchChatHistory = { .init(messages: []) }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.isViewLoaded = true
        await viewModel.start()
        let outgoingMessage = OutgoingMessage(payload: .mock(messageIdSuffix: "1D_123", content: content))
        viewModel.pendingSection.append(.init(kind: .outgoingMessage(outgoingMessage, error: error)))
        return (viewModel, outgoingMessage)
    }

    func test_liveObservationAlertPresentationInitiatedWhenInteractorStateIsEnqueuing() async throws {
        enum Call {
            case showLiveObservationAlert
        }
        var calls: [Call] = []
        let interactor: Interactor = .mock()
        let site: CoreSdkClient.Site = try .mock()
        var viewModelEnvironment: EngagementViewModel.Environment = .mock
        viewModelEnvironment.fetchSiteConfigurations = { site }
        let viewModel: ChatViewModel = .mock(
            interactor: interactor,
            environment: viewModelEnvironment
        )
        viewModel.engagementAction = { action in
            switch action {
            case .showLiveObservationConfirmation:
                calls.append(.showLiveObservationAlert)
            default:
                XCTFail()
            }
        }
        interactor.state = .enqueueing(.audioCall)
        await viewModel.interactorEventFollowUpTask?.value

        XCTAssertEqual(calls, [.showLiveObservationAlert])
    }

    func test_liveObservationAllowTriggersEnqueue() async throws {
        var interactorEnv: Interactor.Environment = .mock
        interactorEnv.coreSdk.queueForEngagement = { _, _ in .mock }

        let interactor: Interactor = .mock(environment: interactorEnv)
        var alertConfig: GliaWidgets.LiveObservation.Confirmation?
        let site: CoreSdkClient.Site = try .mock()
        
        var viewModelEnvironment: EngagementViewModel.Environment = .mock
        viewModelEnvironment.fetchSiteConfigurations = { site }
        let viewModel: ChatViewModel = .mock(
            interactor: interactor,
            environment: viewModelEnvironment
        )

        viewModel.engagementAction = { action in
            switch action {
            case let .showLiveObservationConfirmation(link, accepted, declined):
                alertConfig = .init(
                    link: link,
                    accepted: accepted,
                    declined: declined
                )
            default:
                XCTFail()
            }
        }
        await viewModel.start()
        interactor.state = .enqueueing(.audioCall)
        await viewModel.interactorEventFollowUpTask?.value

        await alertConfig?.accepted()

        XCTAssertEqual(interactor.state, .enqueued(.mock, .audioCall))
    }

    func test_liveObservationDeclineTriggersNone() async throws {
        enum Call {
            case queueForEngagement
        }
        var calls: [Call] = []
        var interactorEnv: Interactor.Environment = .mock
        interactorEnv.coreSdk.queueForEngagement = { _, _ in
            calls.append(.queueForEngagement)
            return .mock
        }

        let interactor: Interactor = .mock(environment: interactorEnv)
        var alertConfig: GliaWidgets.LiveObservation.Confirmation?
        let site: CoreSdkClient.Site = try .mock()

        var viewModelEnvironment: EngagementViewModel.Environment = .mock
        viewModelEnvironment.fetchSiteConfigurations = { site }
        let viewModel: ChatViewModel = .mock(
            interactor: interactor,
            environment: viewModelEnvironment
        )
        viewModel.engagementAction = { action in
            switch action {
            case let .showLiveObservationConfirmation(link, accepted, declined):
                alertConfig = .init(
                    link: link,
                    accepted: accepted,
                    declined: declined
                )
            default:
                XCTFail()
            }
        }
        await viewModel.start()
        interactor.state = .enqueueing(.audioCall)
        await viewModel.interactorEventFollowUpTask?.value

        await alertConfig?.declined()

        XCTAssertEqual(interactor.state, .ended(.byVisitor))
        XCTAssertTrue(calls.isEmpty)
    }

    func test_alertInputTypeWhenEngagementIsEndedByOperator() {
        var alertInputType: AlertInputType?

        let delegate: (EngagementViewModel.Action) -> Void = { action in
            switch action {
            case let .showAlert(type):
                alertInputType = type
            default: break
            }
        }

        var interactorEnv = Interactor.Environment.failing
        interactorEnv.gcd = .mock
        interactorEnv.coreSdk.getCurrentEngagement = {
            .mock(fetchSurvey: { _, completion in
                completion(.success(nil))
            })
        }

        let interactor = Interactor.mock(environment: interactorEnv)

        viewModel = .mock(interactor: interactor)
        viewModel.engagementAction = delegate

        interactor.end(with: .operatorHungUp)

        let isValidInput: Bool
        if case .operatorEndedEngagement = alertInputType {
            isValidInput = true
        } else {
            isValidInput = false
        }
        XCTAssertTrue(isValidInput)
    }

    func test_quickReplyWillBeHiddenAfterMessageIsSent() async throws {
        enum Calls { case quickReplyHidden }
        var calls: [Calls] = []
        let interactorEnv = Interactor.Environment(coreSdk: .failing, queuesMonitor: .failing, gcd: .mock, log: .mock)
        let interactor = Interactor.mock(environment: interactorEnv)
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel = ChatViewModel.mock(interactor: interactor, environment: viewModelEnv)
        viewModel.action = { action in
            switch action {
            case let .quickReplyPropsUpdated(state):
                switch state {
                case .shown:
                    break
                case .hidden:
                    calls.append(.quickReplyHidden)
                }
            default:
                break
            }
        }
        await viewModel.asyncEvent(.sendTapped)
        XCTAssertEqual(calls, [.quickReplyHidden])
    }

    func test_pendingMessageGetsRemovedFromListWhenMessageIsSentSuccesfully() async {
        var interactorEnv = Interactor.Environment(coreSdk: .failing, queuesMonitor: .failing, gcd: .live, log: .mock)
        interactorEnv.coreSdk.sendMessageWithMessagePayload = { payload in
            return .mock(id: payload.messageId.rawValue)
        }
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.setCurrentEngagement(.mock())
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.gcd = .live
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.log = .mock
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel = ChatViewModel.mock(interactor: interactor, environment: viewModelEnv)
        let pendingMessages: [OutgoingMessage] = [
            .mock(payload: .mock(messageIdSuffix: "0")),
            .mock(payload: .mock(messageIdSuffix: "1"))
        ]
        viewModel.setPendingMessagesForTesting(pendingMessages)
        XCTAssertEqual(pendingMessages, viewModel.getPendingMessageForTesting())
        viewModel.update(for: .engaged(.mock()))
        await viewModel.updateFollowUp(for: .engaged(.mock()))

        XCTAssertTrue(viewModel.getPendingMessageForTesting().isEmpty)
    }

    func test_pendingFileMessageIsSentAsFileAndRemovedFromPending() async {
        let sentFileIds = LockIsolated<[String?]>([])
        var interactorEnv = Interactor.Environment(coreSdk: .failing, queuesMonitor: .failing, gcd: .live, log: .mock)
        interactorEnv.coreSdk.sendFile = { file in
            sentFileIds.withValue { $0.append(file.id) }
            // Core returns the file's id as the message id, not the payload's.
            return .mock(id: file.id ?? "")
        }
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.setCurrentEngagement(.mock())
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.gcd = .live
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.log = .mock
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel = ChatViewModel.mock(interactor: interactor, environment: viewModelEnv)
        let fileMessage = OutgoingMessage(
            payload: CoreSdkClient.SendMessagePayload(
                content: "",
                attachment: CoreSdkClient.Attachment(file: CoreSdkClient.EngagementFile(id: "file-1"))
            )
        )
        viewModel.setPendingMessagesForTesting([fileMessage])
        viewModel.update(for: .engaged(.mock()))
        await viewModel.updateFollowUp(for: .engaged(.mock()))


        XCTAssertEqual(sentFileIds.value, ["file-1"])
        XCTAssertTrue(viewModel.getPendingMessageForTesting().isEmpty)
    }

    func test_pendingMessagesAreSentSequentiallyInOrder() async {
        let sentMessageIds = LockIsolated<[String]>([])
        let firstResponse = LockIsolated<CheckedContinuation<CoreSdkClient.Message, Error>?>(nil)
        var interactorEnv = Interactor.Environment(coreSdk: .failing, queuesMonitor: .failing, gcd: .live, log: .mock)
        interactorEnv.coreSdk.sendMessageWithMessagePayload = { payload in
            let messageId = payload.messageId.rawValue
            sentMessageIds.withValue { $0.append(messageId) }
            guard sentMessageIds.value.count == 1 else { return .mock(id: messageId) }
            return try await withCheckedThrowingContinuation { continuation in
                firstResponse.setValue(continuation)
            }
        }
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.setCurrentEngagement(.mock())
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.gcd = .live
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.log = .mock
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel = ChatViewModel.mock(interactor: interactor, environment: viewModelEnv)
        let pendingMessages: [OutgoingMessage] = [
            .mock(payload: .mock(messageIdSuffix: "0")),
            .mock(payload: .mock(messageIdSuffix: "1"))
        ]
        let expectedOrder = pendingMessages.map(\.payload.messageId.rawValue)
        viewModel.setPendingMessagesForTesting(pendingMessages)
        viewModel.update(for: .engaged(.mock()))
        let followUp = Task { await viewModel.updateFollowUp(for: .engaged(.mock())) }

        // The first send is held open to check the second one has not started yet.
        await waitUntil { firstResponse.value != nil }
        XCTAssertEqual(sentMessageIds.value, [expectedOrder[0]])

        firstResponse.value?.resume(returning: .mock(id: expectedOrder[0]))
        await followUp.value

        XCTAssertEqual(sentMessageIds.value, expectedOrder)
    }

    /// The interactor outlives a logout, so a view model kept alive by an open dialog
    /// would send the previous visitor's pending messages to the next visitor's engagement.
    @MainActor
    func test_openLeaveQueueDialogDoesNotKeepPendingMessagesForNextEngagement() async {
        let sentMessageIds = LockIsolated<[String]>([])
        var interactorEnv = Interactor.Environment(coreSdk: .failing, queuesMonitor: .failing, gcd: .live, log: .mock)
        interactorEnv.coreSdk.sendMessageWithMessagePayload = { payload in
            sentMessageIds.withValue { $0.append(payload.messageId.rawValue) }
            return .mock(id: payload.messageId.rawValue)
        }
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.state = .enqueueing(.chat)
        var viewModel: ChatViewModel? = .mock(interactor: interactor, startAction: .none)
        weak var releasedViewModel = viewModel
        var openDialogs: [AlertInputType] = []
        viewModel?.engagementAction = { action in
            if case let .showAlert(dialog) = action {
                openDialogs.append(dialog)
            }
        }
        viewModel?.setPendingMessagesForTesting([.mock()])
        await viewModel?.navigationEvent(.closeTapped)
        XCTAssertEqual(openDialogs.count, 1)

        viewModel = nil
        interactor.cleanup()
        interactor.setCurrentEngagement(.mock())
        interactor.state = .engaged(nil)
        await waitUntil { releasedViewModel == nil }

        XCTAssertNil(releasedViewModel)
        XCTAssertEqual(sentMessageIds.value, [])
        withExtendedLifetime(openDialogs) {}
    }

    @MainActor
    func test_startSubscribesToNetworkReachabilityChanges() async {
        let previousNetworkMonitor = DependencyContainer.current.widgets.networkMonitor
        defer { DependencyContainer.current.widgets.networkMonitor = previousNetworkMonitor }
        DependencyContainer.current.widgets.networkMonitor = .init(networkStream: { _ in
            AsyncStream { continuation in
                continuation.yield(.disconnected)
                continuation.finish()
            }
        })
        var isNoConnectionSnackBarShown = false
        let viewModel = ChatViewModel.mock(startAction: .none)
        viewModel.engagementAction = { action in
            if case .showNoConnectionSnackBarView = action {
                isNoConnectionSnackBarShown = true
            }
        }

        await viewModel.start()
        await waitUntil { isNoConnectionSnackBarShown }

        XCTAssertTrue(isNoConnectionSnackBarShown)
    }

    @MainActor
    func test_sendMessagePreservesDraftEnteredWhileSending() async {
        for shouldFail in [false, true] {
            let requestStarted = expectation(description: "Message request started")
            var response: CheckedContinuation<CoreSdkClient.Message, Error>?
            var interactorEnvironment = Interactor.Environment.mock
            interactorEnvironment.coreSdk.sendMessagePreview = { _ in true }
            interactorEnvironment.coreSdk.sendMessageWithMessagePayload = { _ in
                try await withCheckedThrowingContinuation {
                    response = $0
                    requestStarted.fulfill()
                }
            }
            let interactor = Interactor.mock(environment: interactorEnvironment)
            interactor.state = .engaged(nil)
            let model = ChatViewModel.mock(interactor: interactor)
            var hideCount = 0
            model.action = { action in
                if case .quickReplyPropsUpdated(.hidden) = action { hideCount += 1 }
            }
            model.event(.messageTextChanged("First message"))
            let sending = Task { await model.asyncEvent(.sendTapped) }
            await fulfillment(of: [requestStarted], timeout: 1)

            XCTAssertEqual(hideCount, 1)
            XCTAssertEqual(model.messageText, "")
            model.event(.messageTextChanged("Next draft"))
            if shouldFail {
                response?.resume(throwing: CoreSdkClient.GliaCoreError.mock())
            } else {
                response?.resume(returning: .mock())
            }
            await sending.value
            XCTAssertEqual(model.messageText, "Next draft")
            XCTAssertEqual(hideCount, 1)
        }
    }

    func test_messageAttachmentIsKeptAfterFailureSending() async throws {
        var interactorEnv = Interactor.Environment.mock
        let sentContents = LockIsolated<[String]>([])
        let sentFileCount = LockIsolated(0)
        interactorEnv.coreSdk.sendMessageWithMessagePayload = { payload in
            sentContents.withValue { $0.append(payload.content) }
            throw CoreSdkClient.GliaCoreError.mock()
        }
        interactorEnv.coreSdk.sendFile = { _ in
            sentFileCount.withValue { $0 += 1 }
            throw CoreSdkClient.GliaCoreError.mock()
        }
        interactorEnv.coreSdk.sendMessagePreview = { _ in true }
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.state = .engaged(nil)

        let viewModel = try makeViewModelWithUploadedFile(interactor: interactor)

        let messageContent = "Mock"
        await viewModel.invokeSetTextAndSendMessage(text: messageContent)

        // Text and file are sent as separate messages; both are preserved after failure.
        let outgoingMessages = viewModel.messagesSection.items.compactMap { item -> OutgoingMessage? in
            if case let .outgoingMessage(message, _) = item.kind { return message }
            return nil
        }
        XCTAssertEqual(outgoingMessages.count, 2)
        XCTAssertTrue(
            outgoingMessages.contains(where: { $0.payload.content == messageContent }),
            "text message content should be preserved after failure"
        )
        XCTAssertTrue(
            outgoingMessages.contains(where: { $0.payload.attachment != nil }),
            "file attachment should be preserved after failure"
        )
        XCTAssertEqual(sentContents.value, [messageContent], "only the text goes through the message payload path")
        XCTAssertEqual(sentFileCount.value, 1, "the file goes through sendFile")
    }

    @MainActor
    func test_sendMessageShowsTextAndFileBubblesBeforeSendingThemInOrder() async throws {
        enum Call: Equatable {
            case sendText(outgoingBubbles: Int)
            case sendFile(outgoingBubbles: Int)
        }
        let calls = LockIsolated<[Call]>([])
        var viewModel: ChatViewModel!
        let outgoingBubbleCount = { @MainActor in
            viewModel.messagesSection.items.filter {
                if case .outgoingMessage = $0.kind { return true }
                return false
            }.count
        }
        var interactorEnv = Interactor.Environment.mock
        interactorEnv.coreSdk.sendMessageWithMessagePayload = { payload in
            let count = await outgoingBubbleCount()
            calls.withValue { $0.append(.sendText(outgoingBubbles: count)) }
            return .mock(id: payload.messageId.rawValue)
        }
        interactorEnv.coreSdk.sendFile = { file in
            let count = await outgoingBubbleCount()
            calls.withValue { $0.append(.sendFile(outgoingBubbles: count)) }
            return .mock(id: file.id ?? "")
        }
        interactorEnv.coreSdk.sendMessagePreview = { _ in true }
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.state = .engaged(nil)

        viewModel = try makeViewModelWithUploadedFile(interactor: interactor)

        await viewModel.invokeSetTextAndSendMessage(text: "Mock")

        XCTAssertEqual(calls.value, [.sendText(outgoingBubbles: 2), .sendFile(outgoingBubbles: 1)])
    }

    @MainActor
    func test_sentFileShowsOneBubbleWhicheverOfEchoAndSendResultArrivesFirst() async throws {
        for echoArrivesFirst in [true, false] {
            var viewModel: ChatViewModel!
            let fileEcho = LockIsolated<CoreSdkClient.Message?>(nil)
            var interactorEnv = Interactor.Environment.mock
            interactorEnv.coreSdk.sendFile = { file in
                // Core exposes both the echo and the send result under the file id.
                let message = CoreSdkClient.Message.mock(id: file.id ?? "", content: "")
                fileEcho.setValue(message)
                if echoArrivesFirst {
                    await MainActor.run { viewModel.interactorEvent(.receivedMessage(message)) }
                }
                return message
            }
            let interactor = Interactor.mock(environment: interactorEnv)
            interactor.state = .engaged(nil)

            viewModel = try makeViewModelWithUploadedFile(interactor: interactor)
            viewModel.isViewLoaded = true

            await viewModel.invokeSetTextAndSendMessage(text: "")
            if !echoArrivesFirst, let echo = fileEcho.value {
                viewModel.interactorEvent(.receivedMessage(echo))
            }

            let bubbles = viewModel.messagesSection.items.map(\.kind)
            XCTAssertEqual(bubbles.count, 1, "echo first: \(echoArrivesFirst)")
            guard case .visitorMessage = bubbles.first else {
                return XCTFail("The file bubble should be delivered (echo first: \(echoArrivesFirst))")
            }
        }
    }

    @MainActor
    func test_pendingFileShowsOneBubbleWhenEchoArrivesBeforeSendResult() async throws {
        var viewModel: ChatViewModel!
        var interactorEnv = Interactor.Environment.mock
        interactorEnv.coreSdk.sendFile = { file in
            let message = CoreSdkClient.Message.mock(id: file.id ?? "", content: "")
            await MainActor.run { viewModel.interactorEvent(.receivedMessage(message)) }
            return message
        }
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.state = .enqueued(.mock, .chat)

        viewModel = try makeViewModelWithUploadedFile(interactor: interactor) {
            $0.gcd = .live
            $0.log = .mock
            $0.fetchSiteConfigurations = { try .mock() }
        }
        viewModel.isViewLoaded = true

        await viewModel.invokeSetTextAndSendMessage(text: "")
        interactor.setCurrentEngagement(.mock())
        viewModel.update(for: .engaged(nil))
        await viewModel.updateFollowUp(for: .engaged(nil))


        let fileBubbles = (viewModel.pendingSection.items + viewModel.messagesSection.items).filter {
            switch $0.kind {
            case .outgoingMessage, .visitorMessage: return true
            default: return false
            }
        }
        XCTAssertEqual(fileBubbles.count, 1)
    }

    private func makeViewModelWithUploadedFile(
        interactor: Interactor,
        configure: (inout ChatViewModel.Environment) -> Void = { _ in }
    ) throws -> ChatViewModel {
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let upload = FileUpload.mock()
        upload.state.value = .uploaded(file: try .mock())
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = [upload]
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.createSendMessagePayload = { CoreSdkClient.SendMessagePayload(content: $0, attachment: $1) }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        configure(&viewModelEnv)
        return ChatViewModel.mock(interactor: interactor, environment: viewModelEnv)
    }

    func test_messagePreviewCancelsPreviousTaskWhenTextChanges() async {
        let startedMessages = LockIsolated<[String]>([])
        let cancelledMessages = LockIsolated<[String]>([])
        let completedMessages = LockIsolated<[String]>([])

        var interactorEnv = Interactor.Environment.mock
        interactorEnv.coreSdk.sendMessagePreview = { message in
            startedMessages.withValue { $0.append(message) }
            do {
                try await Task.sleep(nanoseconds: 250_000_000)
            } catch is CancellationError {
                cancelledMessages.withValue { $0.append(message) }
                throw CancellationError()
            }
            completedMessages.withValue { $0.append(message) }
            return true
        }

        let interactor = Interactor.mock(environment: interactorEnv)
        let viewModel = ChatViewModel.mock(interactor: interactor, environment: .mock)

        viewModel.event(.messageTextChanged("first"))
        await waitUntil {
            startedMessages.value == ["first"]
        }

        viewModel.event(.messageTextChanged("second"))
        await waitUntil {
            startedMessages.value == ["first", "second"]
        }
        await waitUntil {
            cancelledMessages.value == ["first"] && completedMessages.value == ["second"]
        }

        XCTAssertEqual(cancelledMessages.value, ["first"])
        XCTAssertEqual(completedMessages.value, ["second"])
    }

    func test_engagementEndedByOperatorCallsEngagementAndDelegateActions() async {
        var interactorEnv = Interactor.Environment.failing
        interactorEnv.gcd = .live
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.state = .ended(.byOperator)

        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.gcd = .live
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = []
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel = ChatViewModel.mock(interactor: interactor, environment: viewModelEnv)
        enum Call {
            case engagementActionShowAlertWithOperatorEndedEngagement
            case engagementDelegateFinished
        }
        var calls: [Call] = []
        viewModel.engagementAction = { action in
            switch action {
            case .showAlert(.operatorEndedEngagement):
                calls.append(.engagementActionShowAlertWithOperatorEndedEngagement)
            default:
                break
            }
        }
        viewModel.engagementDelegate = { action in
            switch action {
            case .finished:
                calls.append(.engagementDelegateFinished)
            default:
                break
            }
        }

        viewModel.interactorEvent(.stateChanged(.ended(.byOperator)))
        XCTAssertEqual(calls, [.engagementActionShowAlertWithOperatorEndedEngagement])
        interactor.setEndedEngagement(.mock(actionOnEnd: .showSurvey))
        viewModel.interactorEvent(.stateChanged(.ended(.byOperator)))
        await viewModel.interactorEventFollowUp(.stateChanged(.ended(.byOperator)))

        XCTAssertEqual(
            calls, [
                .engagementActionShowAlertWithOperatorEndedEngagement,
                .engagementDelegateFinished
            ]
        )
    }
    
    func test_engagementEndedByOperatorWithUnknownOnEndActionLogsWarning() {
        var interactorEnv = Interactor.Environment.failing
        interactorEnv.gcd.mainQueue = .mock
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.state = .ended(.byOperator)
        var warnings: [String] = []
        let mockUnknownAction = "Unknown reason"

        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = []
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.log = .mock
        viewModelEnv.log.warningClosure = { message, _, _, _ in
            warnings.append("\(message)")
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel = ChatViewModel.mock(interactor: interactor, environment: viewModelEnv)
        enum Call {
            case engagementActionShowAlertWithOperatorEndedEngagement
        }
        var calls: [Call] = []
        viewModel.engagementAction = { action in
            switch action {
            case .showAlert(.operatorEndedEngagement):
                calls.append(.engagementActionShowAlertWithOperatorEndedEngagement)
            default:
                break
            }
        }

        interactor.setEndedEngagement(.mock(actionOnEnd: .unknown(mockUnknownAction)))
        viewModel.interactorEvent(.stateChanged(.ended(.byOperator)))
        XCTAssertEqual(calls, [.engagementActionShowAlertWithOperatorEndedEngagement])
        XCTAssertEqual(warnings, ["Engagement ended with unknown case '\(mockUnknownAction)'."])
    }

    func test_closeActionDoesNotShowConfirmationIfThereIsTransferredSC() async throws {
        var interactorEnv = Interactor.Environment.failing
        interactorEnv.gcd = .live
        interactorEnv.coreSdk.endEngagement = {
            XCTFail("End engagement should not be called")
            return false
        }
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.setCurrentEngagement(.mock(status: .transferring, capabilities: .init(text: true)))
        interactor.state = .engaged(nil)

        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.gcd = .live
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = []
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel = ChatViewModel.mock(interactor: interactor, environment: viewModelEnv)
        enum Call {
            case engagementDelegateFinished
        }
        var calls: [Call] = []
        viewModel.engagementAction = { action in
            switch action {
            case .showAlert(.endEngagement(_)):
                XCTFail("End engagement dialog should not be shown")
            default:
                break
            }
        }
        viewModel.engagementDelegate = { action in
            switch action {
            case .finished:
                calls.append(.engagementDelegateFinished)
            default:
                break
            }
        }

        await viewModel.navigationEvent(.closeTapped)

        XCTAssertEqual(calls, [.engagementDelegateFinished])
    }

    func testShouldForceEnqueueingReturnsFalse() throws {
        let interactor = Interactor.mock(environment: .failing)
        interactor.setCurrentEngagement(.mock())
        interactor.state = .engaged(nil)

        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = []
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel = ChatViewModel.mock(
            interactor: interactor,
            chatType: .authenticated,
            environment: viewModelEnv
        )

        XCTAssertFalse(viewModel.shouldForceEnqueueing)
    }

    func testShouldForceEnqueueingReturnsTrue() throws {
        let interactor = Interactor.mock(environment: .failing)
        interactor.setCurrentEngagement(.mock(status: .transferring, capabilities: .init(text: true)))
        interactor.state = .engaged(nil)

        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = []
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel = ChatViewModel.mock(
            interactor: interactor,
            chatType: .authenticated,
            environment: viewModelEnv
        )

        XCTAssertTrue(viewModel.shouldForceEnqueueing)
    }

    func testLoadHistoryStartsEnqueueingWhenReplaceExistingEnqueueingIsTrue() async throws {
        var interactorEnv = Interactor.Environment.failing
        interactorEnv.gcd.mainQueue.async = { $0() }

        let interactor = Interactor.mock(environment: interactorEnv)

        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = []
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchChatHistory = { .init(messages: [.mock()]) }
        viewModelEnv.getNonTransferredSecureConversationEngagement = { nil }

        let viewModel = ChatViewModel.mock(
            interactor: interactor,
            chatType: .authenticated,
            replaceExistingEnqueueing: true,
            environment: viewModelEnv
        )

        await viewModel.start()

        XCTAssertEqual(interactor.state, .enqueueing(.chat))
    }

    func testLoadHistoryStartsEnqueueingWhenTranscriptIsEmpty() async throws {
        var interactorEnv = Interactor.Environment.failing
        interactorEnv.gcd.mainQueue.async = { $0() }

        let interactor = Interactor.mock(environment: interactorEnv)

        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = []
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchChatHistory = { .init(messages: []) }
        viewModelEnv.getNonTransferredSecureConversationEngagement = { nil }

        let viewModel = ChatViewModel.mock(
            interactor: interactor,
            chatType: .authenticated,
            environment: viewModelEnv
        )

        await viewModel.start()

        XCTAssertEqual(interactor.state, .enqueueing(.chat))
    }

    func testLoadHistoryStartsEnqueueingWhenOngoingEngagementExists() async throws {
        var interactorEnv = Interactor.Environment.failing
        interactorEnv.gcd.mainQueue.async = { $0() }

        let interactor = Interactor.mock(environment: interactorEnv)

        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = []
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchChatHistory = { .init(messages: [.mock()]) }
        viewModelEnv.getNonTransferredSecureConversationEngagement = { .mock() }

        let viewModel = ChatViewModel.mock(
            interactor: interactor,
            chatType: .authenticated,
            environment: viewModelEnv
        )

        await viewModel.start()

        XCTAssertEqual(interactor.state, .enqueueing(.chat))
    }

    func testTransferredScSwitchesChatTypeToAuthenticatedOnEngagedState() throws {
        var interactorEnv = Interactor.Environment.failing
        interactorEnv.gcd.mainQueue.async = { $0() }

        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.setCurrentEngagement(.mock(status: .transferring, capabilities: .init(text: true)))

        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = []
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.log.prefixedClosure = { _ in viewModelEnv.log }
        viewModelEnv.log.infoClosure = { _, _, _, _ in }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.isAuthenticated = { true }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel = ChatViewModel.mock(
            interactor: interactor,
            chatType: .secureTranscript(upgradedFromChat: true),
            environment: viewModelEnv
        )
        enum Call { case refreshAll, showEndButton }
        var calls: [Call] = []
        viewModel.engagementAction = { action in
            guard case .showEndButton = action else { return }
            calls.append(.showEndButton)
        }
        viewModel.action = { action in
            guard case .refreshAll = action else { return }
            calls.append(.refreshAll)
        }

        interactor.setCurrentEngagement(.mock())
        interactor.state = .engaged(nil)

        XCTAssertEqual(viewModel.chatType, .authenticated)
        XCTAssertEqual(calls, [.refreshAll, .refreshAll])
    }

    func testTransferredScShowsCloseButton() throws {
        var interactorEnv = Interactor.Environment.failing
        interactorEnv.gcd.mainQueue.async = { $0() }
        interactorEnv.log.infoClosure = { _, _, _, _ in }
        interactorEnv.log.prefixedClosure = { _ in interactorEnv.log }

        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.setCurrentEngagement(.mock())

        var viewModelEnv = ChatViewModel.Environment.failing()
        
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = []
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.log.prefixedClosure = { _ in viewModelEnv.log }
        viewModelEnv.log.infoClosure = { _, _, _, _ in }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.isAuthenticated = { true }
        viewModelEnv.createEntryWidget = { _ in .mock() }

        let viewModel = ChatViewModel.mock(
            interactor: interactor,
            chatType: .secureTranscript(upgradedFromChat: true),
            environment: viewModelEnv
        )
        enum Call { case refreshAll, showCloseButton }
        var calls: [Call] = []
        viewModel.engagementAction = { action in
            guard case .showCloseButton = action else { return }
            calls.append(.showCloseButton)
        }
        viewModel.action = { action in
            guard case .refreshAll = action else { return }
            calls.append(.refreshAll)
        }

        interactor.setCurrentEngagement(.mock(status: .transferring, capabilities: .init(text: true)))
        interactor.state = .engaged(nil)
        interactor.onLiveToSecureConversationsEngagementTransferring()

        XCTAssertEqual(viewModel.chatType, .secureTranscript(upgradedFromChat: true))
        XCTAssertEqual(calls, [.showCloseButton, .refreshAll])
    }

    func test_messageReceivedMarksAsReadIfOnEndIsRetain() async {
        enum Call: Equatable { case secureMarkMessagesAsRead }
        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.fetchChatHistory = { .init(messages: []) }
        viewModelEnv.markUnreadMessagesDelay = { .zero }
        viewModelEnv.getCurrentEngagement = { .mock(actionOnEnd: .retain) }
        viewModelEnv.uiApplication.applicationState = { .active }
        viewModelEnv.notificationCenter.publisherForNotification = { _ in
            Empty<Notification, Never>().eraseToAnyPublisher()
        }
        viewModelEnv.secureConversations.markMessagesAsRead = {
            calls.append(.secureMarkMessagesAsRead)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.isViewLoaded = true
        await viewModel.start()
        viewModel.event(EngagementViewModel.Event.viewDidAppear)

        viewModel.interactorEvent(.receivedMessage(.mock(sender: .init(type: .operator))))

        await viewModel.markMessagesAsReadTask.value?.value
        XCTAssertEqual(calls, [.secureMarkMessagesAsRead])
    }
    
    func test_messageReceivedDontMarksAsReadIfOnEndIsShowSurvey() async {
        enum Call: Equatable { case secureMarkMessagesAsRead }
        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.fetchChatHistory = { .init(messages: []) }
        viewModelEnv.markUnreadMessagesDelay = { .zero }
        viewModelEnv.getCurrentEngagement = { .mock(actionOnEnd: .showSurvey) }
        viewModelEnv.uiApplication.applicationState = { .active }
        viewModelEnv.notificationCenter.publisherForNotification = { _ in
            Empty<Notification, Never>().eraseToAnyPublisher()
        }
        viewModelEnv.secureConversations.markMessagesAsRead = {
            calls.append(.secureMarkMessagesAsRead)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.isViewLoaded = true
        await viewModel.start()
        viewModel.event(EngagementViewModel.Event.viewDidAppear)

        viewModel.interactorEvent(.receivedMessage(.mock(sender: .init(type: .operator))))

        XCTAssertTrue(calls.isEmpty)
    }
    
    func test_messageReceivedDontMarksAsReadIfSenderIsVisitor() async {
        enum Call: Equatable { case secureMarkMessagesAsRead }
        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.loadChatMessagesFromHistory = { true }
        viewModelEnv.fetchSiteConfigurations = { try .mock() }
        viewModelEnv.fetchChatHistory = { .init(messages: []) }
        viewModelEnv.markUnreadMessagesDelay = { .zero }
        viewModelEnv.getCurrentEngagement = { .mock(actionOnEnd: .retain) }
        viewModelEnv.uiApplication.applicationState = { .active }
        viewModelEnv.notificationCenter.publisherForNotification = { _ in
            Empty<Notification, Never>().eraseToAnyPublisher()
        }
        viewModelEnv.secureConversations.markMessagesAsRead = {
            calls.append(.secureMarkMessagesAsRead)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.isViewLoaded = true
        await viewModel.start()
        viewModel.event(EngagementViewModel.Event.viewDidAppear)

        viewModel.interactorEvent(.receivedMessage(.mock(sender: .init(type: .visitor))))

        XCTAssertTrue(calls.isEmpty)
    }
    
    func test_markMessagesAsRead() async {
        enum Call: Equatable { case secureMarkMessagesAsRead }
        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.markUnreadMessagesDelay = { .zero }
        viewModelEnv.getCurrentEngagement = { .mock(actionOnEnd: .retain) }
        viewModelEnv.uiApplication.applicationState = { .active }
        viewModelEnv.notificationCenter.publisherForNotification = { _ in
            Empty<Notification, Never>().eraseToAnyPublisher()
        }
        viewModelEnv.secureConversations.markMessagesAsRead = {
            calls.append(.secureMarkMessagesAsRead)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.event(EngagementViewModel.Event.viewDidAppear)

        viewModel.markMessagesAsRead()

        await viewModel.markMessagesAsReadTask.value?.value

        XCTAssertEqual(calls, [.secureMarkMessagesAsRead])
    }
    
    func test_markMessagesAsReadNotTriggerBeforeDelay() {
        enum Call: Equatable { case secureMarkMessagesAsRead }
        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.combineScheduler = .live
        viewModelEnv.markUnreadMessagesDelay = { .milliseconds(100) }
        viewModelEnv.getCurrentEngagement = { .mock(actionOnEnd: .retain) }
        viewModelEnv.uiApplication.applicationState = { .active }
        viewModelEnv.notificationCenter.publisherForNotification = { _ in
            Empty<Notification, Never>().eraseToAnyPublisher()
        }
        viewModelEnv.secureConversations.markMessagesAsRead = {
            calls.append(.secureMarkMessagesAsRead)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.event(EngagementViewModel.Event.viewDidAppear)

        viewModel.markMessagesAsRead()

        XCTAssertTrue(calls.isEmpty)
    }
    
    func test_markMessagesAsReadNotTriggerIfApplicationInactive() {
        enum Call: Equatable { case secureMarkMessagesAsRead }
        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.markUnreadMessagesDelay = { .milliseconds(1) }
        viewModelEnv.getCurrentEngagement = { .mock(actionOnEnd: .retain) }
        viewModelEnv.uiApplication.applicationState = { .inactive }
        viewModelEnv.notificationCenter.publisherForNotification = { type in
            Empty<Notification, Never>().eraseToAnyPublisher()
        }
        viewModelEnv.secureConversations.markMessagesAsRead = {
            calls.append(.secureMarkMessagesAsRead)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.event(EngagementViewModel.Event.viewDidAppear)

        viewModel.markMessagesAsRead()

        XCTAssertTrue(calls.isEmpty)
    }
    
    func test_markMessagesAsReadNotTriggerIfApplicationGoBackground() {
        enum Call: Equatable { case secureMarkMessagesAsRead }
        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.combineScheduler = .live
        viewModelEnv.markUnreadMessagesDelay = { .milliseconds(1) }
        viewModelEnv.getCurrentEngagement = { .mock(actionOnEnd: .retain) }
        viewModelEnv.uiApplication.applicationState = { .active }
        let notificationPublisher = PassthroughSubject<Notification, Never>()
        viewModelEnv.notificationCenter.publisherForNotification = { type in
            if type == UIApplication.didEnterBackgroundNotification {
                return notificationPublisher.eraseToAnyPublisher()
            }
            return Empty<Notification, Never>().eraseToAnyPublisher()
        }
        viewModelEnv.secureConversations.markMessagesAsRead = {
            calls.append(.secureMarkMessagesAsRead)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.event(EngagementViewModel.Event.viewDidAppear)

        viewModel.markMessagesAsRead()
        notificationPublisher.send(.init(name: UIApplication.didEnterBackgroundNotification))
        XCTAssertTrue(calls.isEmpty)
    }
    
    func test_markMessagesAsReadNotTriggerIfApplicationGoForeground() async {
        enum Call: Equatable { case secureMarkMessagesAsRead }
        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.combineScheduler = .mock
        viewModelEnv.markUnreadMessagesDelay = { .milliseconds(1) }
        viewModelEnv.getCurrentEngagement = { .mock(actionOnEnd: .retain) }
        viewModelEnv.uiApplication.applicationState = { .inactive }
        let notificationPublisher = PassthroughSubject<Notification, Never>()
        viewModelEnv.notificationCenter.publisherForNotification = { type in
            if type == UIApplication.willEnterForegroundNotification {
                return notificationPublisher.eraseToAnyPublisher()
            }
            return Empty<Notification, Never>().eraseToAnyPublisher()
        }
        viewModelEnv.secureConversations.markMessagesAsRead = {
            calls.append(.secureMarkMessagesAsRead)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.event(EngagementViewModel.Event.viewDidAppear)

        viewModel.markMessagesAsRead()
        notificationPublisher.send(.init(name: UIApplication.willEnterForegroundNotification))

        await viewModel.markMessagesAsReadTask.value?.value
        XCTAssertEqual(calls, [.secureMarkMessagesAsRead])
    }
    
    func test_markMessagesAsReadNotTriggerIfViewDidDisappear() {
        enum Call: Equatable { case secureMarkMessagesAsRead }
        var calls: [Call] = []
        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.createFileUploadListModel = { _ in .mock() }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        viewModelEnv.combineScheduler = .live
        viewModelEnv.markUnreadMessagesDelay = { .milliseconds(1) }
        viewModelEnv.getCurrentEngagement = { .mock(actionOnEnd: .retain) }
        viewModelEnv.uiApplication.applicationState = { .active }
        viewModelEnv.notificationCenter.publisherForNotification = { type in
            Empty<Notification, Never>().eraseToAnyPublisher()
        }
        viewModelEnv.secureConversations.markMessagesAsRead = {
            calls.append(.secureMarkMessagesAsRead)
        }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel: ChatViewModel = .mock(environment: viewModelEnv)
        viewModel.event(EngagementViewModel.Event.viewDidAppear)

        viewModel.markMessagesAsRead()
        viewModel.event(EngagementViewModel.Event.viewDidDisappear)

        XCTAssertTrue(calls.isEmpty)
    }

    func test_handlingEngagedStateIsSkippedIfThereIsTransferredSC() {
        var interactorEnv = Interactor.Environment.failing
        interactorEnv.gcd.mainQueue = .mock
        let interactor = Interactor.mock(environment: interactorEnv)
        interactor.setCurrentEngagement(.mock(status: .transferring, capabilities: .init(text: true)))

        var viewModelEnv = ChatViewModel.Environment.failing()
        viewModelEnv.log.prefixedClosure = { _ in return .mock }
        viewModelEnv.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        viewModelEnv.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let fileUploadListViewModelEnv = SecureConversations.FileUploadListViewModel.Environment.mock
        fileUploadListViewModelEnv.uploader.uploads = []
        viewModelEnv.createFileUploadListModel = { _ in .mock(environment: fileUploadListViewModelEnv) }
        viewModelEnv.createEntryWidget = { _ in .mock() }
        let viewModel = ChatViewModel.mock(interactor: interactor, environment: viewModelEnv)
        enum Call {
            case refreshAll, appendRows, connected, showSnackBarView
        }
        var calls: [Call] = []
        viewModel.engagementAction = { action in
            switch action {
            case .showSnackBarView:
                calls.append(.showSnackBarView)
            default: return
            }
        }
        viewModel.action = { action in
            switch action {
            case .appendRows:
                calls.append(.appendRows)
            case .connected:
                calls.append(.connected)
            case .refreshAll:
                calls.append(.refreshAll)
            default:
                break
            }
        }

        interactor.state = .engaged(nil)

        XCTAssertEqual(calls, [])
    }
}

extension ChatChoiceCardOption {
    static func mock() throws -> ChatChoiceCardOption {
        // GliaCoreSDK.SingleChoiceOption has no available constructors but supports Codable
        //  protocol, so I decided that this is the most convenient way to get the instance of.
        let json = """
        { "text": "choice card text", "value": "choice card value" }
        """.utf8
        let mockedOption = try JSONDecoder().decode(
            SingleChoiceOption.self,
            from: Data(json)
        )
        return .init(with: mockedOption)
    }
}
