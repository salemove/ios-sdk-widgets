// swiftlint:disable:next blanket_disable_command
// swiftlint:disable xctfail_message
import Foundation
import XCTest
@testable import GliaWidgets

final class SecureConversationsWelcomeViewModelTests: XCTestCase {
    typealias WelcomeViewModel = SecureConversations.WelcomeViewModel

    var viewModel: WelcomeViewModel!

    override func setUp() {
        viewModel = .mock
    }

    override func tearDown() {
        viewModel = nil
    }
}

// Delegates
extension SecureConversationsWelcomeViewModelTests {
    func testDelegateGetsCalledOnBackTapped() {
        var isCalled = false

        viewModel.delegate = { event in
            switch event {
            case .backTapped:
                isCalled = true
            default: XCTFail()
            }
        }

        viewModel.event(.backTapped)

        XCTAssertEqual(isCalled, true)
    }

    func testDelegateGetsCalledOnCloseTapped() {
        var isCalled = false

        viewModel.delegate = { event in
            switch event {
            case .closeTapped:
                isCalled = true
            default: XCTFail()
            }
        }

        viewModel.event(.closeTapped)

        XCTAssertEqual(isCalled, true)
    }

    func testDelegateGetsCalledOnCheckMessagesTapped() {
        var isCalled = false

        viewModel.delegate = { event in
            switch event {
            case .transcriptRequested:
                isCalled = true
            default: XCTFail()
            }
        }

        if case .welcome(let props) = viewModel.props() {
            props.checkMessageButtonTap.execute()
        }

        XCTAssertEqual(isCalled, true)
    }
}

// Is attachment available
extension SecureConversationsWelcomeViewModelTests {
    func testIsAttachmentAvailable() async throws {
        var environment: WelcomeViewModel.Environment = .mock()
        let site: CoreSdkClient.Site = try .mock(
            allowedFileContentTypes: ["image/jpeg"],
            allowedFileSenders: .init(operator: true, visitor: true)
        )

        environment.fetchSiteConfigurations = { site }

        viewModel = .init(environment: environment, availability: .mock)
        await viewModel.start()
        XCTAssertTrue(viewModel.isAttachmentsAvailable)
    }

    func testAttachmentsUnavailableWhenNoFileTypesAreAllowed() async throws {
        var environment = WelcomeViewModel.Environment.mock()
        let site: CoreSdkClient.Site = try .mock(
            allowedFileContentTypes: [],
            allowedFileSenders: .init(operator: true, visitor: true)
        )
        environment.fetchSiteConfigurations = { site }
        let model = WelcomeViewModel(environment: environment, availability: .mock)
        await model.start()
        XCTAssertFalse(model.isAttachmentsAvailable)
    }

    func testIsAttachmentNotAvailable() throws {
        var environment: WelcomeViewModel.Environment = .mock()
        let site: CoreSdkClient.Site = try .mock(
            allowedFileSenders: .init(operator: true, visitor: false)
        )

        environment.fetchSiteConfigurations = { site }

        viewModel = .init(environment: environment, availability: .mock)

        XCTAssertFalse(viewModel.isAttachmentsAvailable)
    }

    func testIsAttachmentAvailableFailed() async {
        var environment: WelcomeViewModel.Environment = .mock()
        environment.fetchSiteConfigurations = {
            throw CoreSdkClient.GliaCoreError(reason: "")
        }

        var isCalled = false
        var alertInputType: AlertInputType?

        let delegate: (WelcomeViewModel.DelegateEvent) -> Void = { event in
            switch event {
            case let .showAlert(type):
                isCalled = true
                alertInputType = type
            default: break
            }
        }

        viewModel = .init(environment: environment, availability: .mock, delegate: delegate)
        await viewModel.start()

        XCTAssertTrue(isCalled)
        let isValidInput: Bool
        if case .error = alertInputType {
            isValidInput = true
        } else {
            isValidInput = false
        }

        XCTAssertTrue(isValidInput)
    }
}

// Send message
extension SecureConversationsWelcomeViewModelTests {
    @MainActor
    func testMessageRemainsLoadingUntilSendCompletes() async {
        for shouldFail in [false, true] {
            let requestStarted = expectation(description: "Welcome message request started")
            var response: CheckedContinuation<CoreSdkClient.Message, Error>?
            var environment = WelcomeViewModel.Environment.mock()
            environment.secureConversations.sendMessagePayload = { _, _ in
                try await withCheckedThrowingContinuation {
                    response = $0
                    requestStarted.fulfill()
                }
            }
            let model = WelcomeViewModel(environment: environment, availability: .mock)
            let sending = Task { await model.sendMessageCommand() }
            await fulfillment(of: [requestStarted], timeout: 1)
            XCTAssertEqual(model.sendMessageRequestState, .loading)
            if shouldFail {
                response?.resume(throwing: CoreSdkClient.GliaCoreError.mock())
            } else {
                response?.resume(returning: .mock())
            }
            await sending.value
            XCTAssertEqual(model.sendMessageRequestState, .waiting)
        }
    }

    @MainActor
    func testRepeatedSendTapWhileLoadingSendsMessageOnce() async {
        let requestStarted = expectation(description: "Welcome message request started")
        var response: CheckedContinuation<CoreSdkClient.Message, Error>?
        var sendCount = 0
        var environment = WelcomeViewModel.Environment.mock()
        environment.secureConversations.sendMessagePayload = { _, _ in
            sendCount += 1
            return try await withCheckedThrowingContinuation {
                response = $0
                requestStarted.fulfill()
            }
        }
        let model = WelcomeViewModel(environment: environment, availability: .mock)
        let firstSending = Task { await model.sendMessageCommand() }
        await fulfillment(of: [requestStarted], timeout: 1)

        await model.sendMessageCommand()
        response?.resume(returning: .mock())
        await firstSending.value

        XCTAssertEqual(sendCount, 1)
    }

    func testSuccessfulMessageSend() async {
        var isCalled = false
        viewModel.environment.secureConversations.sendMessagePayload = { _, _ in
            let mockedMessage = CoreSdkClient.Message(
                id: UUID.mock.uuidString,
                content: "Content",
                sender: .mock,
                metadata: nil
            )

            return mockedMessage
        }

        viewModel.delegate = { event in
            switch event {
            case .confirmationScreenRequested:
                isCalled = true
            default: break
            }
        }

        await viewModel.sendMessageCommand()

        XCTAssertEqual(viewModel.sendMessageRequestState, .waiting)
        XCTAssertTrue(isCalled)
    }

    func testFailedMessageSend() async {
        var isCalled = false
        var alertInputType: AlertInputType?
        viewModel.environment.secureConversations.sendMessagePayload = { _, _ in
            throw CoreSdkClient.GliaCoreError(reason: "")
        }

        viewModel.delegate = { event in
            switch event {
            case let .showAlert(type):
                isCalled = true
                alertInputType = type
            default: break
            }
        }

        await viewModel.sendMessageCommand()

        XCTAssertEqual(viewModel.sendMessageRequestState, .waiting)
        XCTAssertTrue(isCalled)
        let isValidInput: Bool
        if case .error = alertInputType {
            isValidInput = true
        } else {
            isValidInput = false
        }

        XCTAssertTrue(isValidInput)
    }
}

// Report change
extension SecureConversationsWelcomeViewModelTests {
    func testReportChangeIsCalledOnMessageTextChange() {
        executeReportChangeEvent { viewModel.messageText = "" }
    }

    func testReportChangeIsCalledOnAvailabilityStatusChange() {
        executeReportChangeEvent {
            viewModel.availabilityStatus = .unavailable(.unauthenticated)
        }
    }

    func testReportChangeIsCalledOnMessageInputStateChange() {
        executeReportChangeEvent { viewModel.messageInputState = .active }
    }

    func testReportChangeIsCalledOnSendMessageRequestStateChange() {
        executeReportChangeEvent { viewModel.sendMessageRequestState = .loading }
    }

    func testReportChangeIsCalledOnFileUploadListModelDelegateCall() {
        executeReportChangeEvent { viewModel.fileUploadListModel.delegate?(.renderProps(.mock)) }
    }

    private func executeReportChangeEvent(_ event: () -> Void) {
        var count = 0
        viewModel.delegate = { event in
            switch event {
            case .renderProps:
                count += 1
            default: XCTFail()
            }
        }

        event()
        XCTAssertTrue(count == 1)
    }
}

// Props
extension SecureConversationsWelcomeViewModelTests {
    func testWarningMessageWithinLimit() {
        viewModel.messageText = ""
        if case .welcome(let props) = viewModel.props() {
            props.checkMessageButtonTap.execute()
            XCTAssertTrue(props.warningMessage.text.isEmpty)
        } else {
            XCTFail()
        }
    }

    func testWarningMessageOutsideLimit() {
        viewModel.messageText = String(repeating: "a", count: 10001)
        if case .welcome(let props) = viewModel.props() {
            XCTAssertTrue(!props.warningMessage.text.isEmpty)
        } else {
            XCTFail()
        }
    }

    @MainActor
    func testFilePickerButtonIsAvailable() async throws {
        let model = try await makeModelWithAttachmentsAllowed(
            fileUploadAvailabilityStream: { AsyncThrowingStream { $0.yield(true) } },
            getCurrentEngagement: { nil }
        )
        await waitForSecureFileUploadAvailability(true, of: model)

        XCTAssertNotNil(filePickerButton(of: model))
    }

    @MainActor
    func testFilePickerButtonIsHiddenUntilSecureFileUploadIsAvailable() async throws {
        var availability: AsyncThrowingStream<Bool, Error>.Continuation?
        let stream = AsyncThrowingStream<Bool, Error> { availability = $0 }
        let model = try await makeModelWithAttachmentsAllowed(
            fileUploadAvailabilityStream: { stream },
            getCurrentEngagement: { nil }
        )

        availability?.yield(false)
        XCTAssertNil(filePickerButton(of: model))

        availability?.yield(true)
        await waitForSecureFileUploadAvailability(true, of: model)
        XCTAssertNotNil(filePickerButton(of: model))

        availability?.yield(false)
        await waitForSecureFileUploadAvailability(false, of: model)
        XCTAssertNil(filePickerButton(of: model))
    }

    @MainActor
    func testFilePickerButtonIsShownDuringOngoingEngagementWithoutSecureFileUpload() async throws {
        let model = try await makeModelWithAttachmentsAllowed(
            fileUploadAvailabilityStream: { AsyncThrowingStream { $0.yield(false) } },
            getCurrentEngagement: { .mock() }
        )

        XCTAssertFalse(model.isSecureFileUploadAvailable)
        XCTAssertNotNil(filePickerButton(of: model))
    }

    @MainActor
    func testFilePickerButtonIsHiddenWhenFileUploadAvailabilityCannotBeObserved() async throws {
        let model = try await makeModelWithAttachmentsAllowed(
            fileUploadAvailabilityStream: { throw CoreSdkClient.GliaCoreError(reason: "") },
            getCurrentEngagement: { nil }
        )

        XCTAssertNil(filePickerButton(of: model))
    }

    func testFilePickerButtonIsNotAvailable() {
        if case .welcome(let props) = viewModel.props() {
            XCTAssertNil(props.filePickerButton)
        } else {
            XCTFail()
        }
    }

    func testMessageTextViewPropsActive() {
        viewModel.messageInputState = .active

        if case .welcome(let props) = viewModel.props() {
            if case .active = props.messageTextViewProps {
                XCTAssertTrue(true)
            } else {
                XCTFail()
            }
        } else {
            XCTFail()
        }
    }

    func testMessageTextViewPropsNormal() {
        viewModel.messageInputState = .normal

        if case .welcome(let props) = viewModel.props() {
            if case .normal = props.messageTextViewProps {
                XCTAssertTrue(true)
            } else {
                XCTFail()
            }
        } else {
            XCTFail()
        }
    }

    func testMessageTextViewPropsDisabled() {
        viewModel.messageInputState = .disabled

        if case .welcome(let props) = viewModel.props() {
            if case .disabled = props.messageTextViewProps {
                XCTAssertTrue(true)
            } else {
                XCTFail()
            }
        } else {
            XCTFail()
        }
    }

    func testSendMessageButtonStateUnavailable() {
        viewModel.availabilityStatus = .unavailable(.unauthenticated)

        if case .welcome(let props) = viewModel.props() {
            XCTAssertNil(props.sendMessageButton)
        } else {
            XCTFail()
        }
    }

    func testSendMessageButtonStateFileUploads() {
        viewModel.availabilityStatus = .available(.queues(queueIds: []))
        let uploadFile: FileUpload.Environment.UploadFile = .toSecureMessaging { _, _ in
            throw CoreSdkClient.GliaCoreError(reason: "")
        }

        let environment = FileUpload.Environment(uploadFile: uploadFile, uuid: { UUID.mock })
        let fileUpload: FileUpload = .mock(environment: environment)
        fileUpload.startUpload()
        viewModel.fileUploadListModel.environment.uploader.uploads = [fileUpload]

        if case .welcome(let props) = viewModel.props() {
            XCTAssertEqual(props.sendMessageButton, .disabled)
        } else {
            XCTFail()
        }
    }

    func testSendMessageButtonStateInProgressFileUpload() {
        viewModel.availabilityStatus = .available(.queues(queueIds: []))
        let fileUpload: FileUpload = .mock()
        fileUpload.startUpload()
        viewModel.fileUploadListModel.environment.uploader.uploads = [fileUpload]

        if case .welcome(let props) = viewModel.props() {
            XCTAssertEqual(props.sendMessageButton, .disabled)
        } else {
            XCTFail()
        }
    }

    func testSendMessageButtonStateEmptyText() {
        viewModel.availabilityStatus = .available(.queues(queueIds: []))
        viewModel.messageText = ""

        if case .welcome(let props) = viewModel.props() {
            XCTAssertEqual(props.sendMessageButton, .disabled)
        } else {
            XCTFail()
        }
    }

    func testSendMessageButtonStateSuccessfulUpload() {
        viewModel.availabilityStatus = .available(.queues(queueIds: []))
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)
        viewModel.messageText = ""

        if case .welcome(let props) = viewModel.props() {
            XCTAssertEqual(props.sendMessageButton, .disabled)
        } else {
            XCTFail()
        }
    }

    func testSendMessageButtonStateNoQueues() {
        viewModel.availabilityStatus = .available(.queues(queueIds: []))
        viewModel.messageText = "text"
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)
        viewModel.environment.queueIds = []

        if case .welcome(let props) = viewModel.props() {
            XCTAssertEqual(props.sendMessageButton, .disabled)
        } else {
            XCTFail()
        }
    }

    func testSendMessageButtonStateLoadingMessageRequestState() {
        viewModel.availabilityStatus = .available(.queues(queueIds: []))
        viewModel.messageText = "text"
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)
        viewModel.environment.queueIds = [""]
        viewModel.sendMessageRequestState = .loading

        if case .welcome(let props) = viewModel.props() {
            XCTAssertEqual(props.sendMessageButton, .loading)
        } else {
            XCTFail()
        }
    }

    func testSendMessageButtonStateWaitingMessageRequestState() {
        viewModel.availabilityStatus = .available(.queues(queueIds: []))
        viewModel.messageText = "text"
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)
        viewModel.environment.queueIds = [""]
        viewModel.sendMessageRequestState = .waiting

        if case .welcome(let props) = viewModel.props() {
            XCTAssertEqual(props.sendMessageButton, .active(viewModel.sendMessageCommand))
        } else {
            XCTFail()
        }
    }
}

// Media picker
extension SecureConversationsWelcomeViewModelTests {
    func testMediaPickerCallsPickFile() {
        var isCalled = false

        viewModel.delegate = { event in
            switch event {
            case let .mediaPickerRequested(_, _, callback):
                callback(.browse)
            case .pickFile:
                isCalled = true
            default: XCTFail()
            }
        }

        viewModel.presentMediaPicker(from: UIView())

        XCTAssertTrue(isCalled)
    }

    func testMediaPickerCallsTakeMedia() {
        var isCalled = false

        viewModel.delegate = { event in
            switch event {
            case let .mediaPickerRequested(_, _, callback):
                callback(.takePhoto)
            case .takeMedia:
                isCalled = true
            default: break
            }
        }

        viewModel.presentMediaPicker(from: UIView())

        XCTAssertTrue(isCalled)
    }

    func testMediaPickerCallsPickMedia() {
        var isCalled = false

        viewModel.delegate = { event in
            switch event {
            case let .mediaPickerRequested(_, _, callback):
                callback(.photoLibrary)
            case .pickMedia:
                isCalled = true
            default: XCTFail()
            }
        }

        viewModel.presentMediaPicker(from: UIView())

        XCTAssertTrue(isCalled)
    }

    func testMediaPickerCallsCancelledCallback() {
        var isCalled = false
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)

        viewModel.delegate = { event in
            switch event {
            case let .mediaPickerRequested(_, _, callback):
                callback(.photoLibrary)
            case .pickMedia(let callback, _):
                callback(.cancelled)
                isCalled = true
            case .showAlert:
                XCTFail()
            default: break
            }
        }

        viewModel.presentMediaPicker(from: UIView())
        XCTAssertTrue(isCalled)
    }

    func testMediaPickerCallsPickedMediaCallbackWithImage() {
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)

        viewModel.delegate = { event in
            switch event {
            case let .mediaPickerRequested(_, _, callback):
                callback(.takePhoto)
            case .takeMedia(let callback, _):
                callback(.pickedMedia(PickedMedia.image(URL.mock)))
            default: break
            }
        }

        viewModel.presentMediaPicker(from: UIView())

        XCTAssertTrue(!viewModel.fileUploadListModel.activeUploads.isEmpty)
    }

    func testMediaPickerCallsSourceNotAvailableCallback() {
        var isCalled = false
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)

        viewModel.delegate = { event in
            switch event {
            case let .mediaPickerRequested(_, _, callback):
                callback(.photoLibrary)
            case .pickMedia(let callback, _):
                callback(.sourceNotAvailable)
            case .showAlert:
                isCalled = true
            default: break
            }
        }

        viewModel.presentMediaPicker(from: UIView())

        XCTAssertTrue(isCalled)
    }

    func testMediaPickerCallsNoCameraPermissionCallback() {
        var isCalled = false
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)

        viewModel.delegate = { event in
            switch event {
            case let .mediaPickerRequested(_, _, callback):
                callback(.photoLibrary)
            case .pickMedia(let callback, _):
                callback(.noCameraPermission)
            case .showAlert:
                isCalled = true
            default: break
            }
        }

        viewModel.presentMediaPicker(from: UIView())
        XCTAssertTrue(isCalled)
    }

    func testMediaPickerCallsBrowseUploadCallback() {
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)

        viewModel.delegate = { event in
            switch event {
            case let .mediaPickerRequested(_, _, callback):
                callback(.browse)
            case .pickFile(let callback, _):
                callback(.pickedFile(URL.mock))
            default: break
            }
        }

        viewModel.presentMediaPicker(from: UIView())

        XCTAssertTrue(!viewModel.fileUploadListModel.activeUploads.isEmpty)
    }

    func testMediaPickerDoesNotCallBrowseUploadCallback() {
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)

        viewModel.delegate = { event in
            switch event {
            case let .mediaPickerRequested(_, _, callback):
                callback(.browse)
            case .pickFile(let callback, _):
                callback(.cancelled)
            default: break
            }
        }

        viewModel.presentMediaPicker(from: UIView())

        XCTAssertTrue(viewModel.fileUploadListModel.activeUploads.isEmpty)
    }
}

// Availability
extension SecureConversationsWelcomeViewModelTests {
    func testAvailabilityAvailable() {
        let uuid = UUID.mock.uuidString
        var availability = SecureConversations.Availability.mock
        availability.environment.getQueues = {
            let queue = Queue.mock(
                id: uuid,
                name: "",
                status: .open,
                isDefault: true,
                media: [.messaging]
            )
            return [queue]
        }
        availability.environment.isAuthenticated = { true }

        viewModel = .init(environment: .mock(queueIds: [uuid]), availability: availability)

        XCTAssertEqual(viewModel.availabilityStatus, .available(.queues(queueIds: [])))
    }

    func testAvailabilityUnavailableEmptyQueues() async {
        var alertInputType: AlertInputType?

        let uuid = UUID.mock.uuidString
        var availability = SecureConversations.Availability.mock
        availability.environment.getQueues = {
            let queue = Queue.mock(
                id: uuid,
                name: "",
                status: .open,
                isDefault: true,
                media: [.text]
            )
            return [queue]
        }

        availability.environment.isAuthenticated = { true }
        availability.environment.queuesMonitor = .mock(getQueues: availability.environment.getQueues)

        let delegate: (WelcomeViewModel.DelegateEvent) -> Void = { event in
            switch event {
            case let .showAlert(type):
                alertInputType = type
            default: break
            }
        }

        viewModel = .init(
            environment: .mock(queueIds: [uuid]),
            availability: availability,
            delegate: delegate
        )
        await viewModel.checkSecureConversationsAvailability()
        XCTAssertEqual(viewModel.availabilityStatus, .unavailable(.emptyQueue))
        let isValidInput: Bool
        if case .unavailableMessageCenter = alertInputType {
            isValidInput = true
        } else {
            isValidInput = false
        }

        XCTAssertTrue(isValidInput)
    }

    func testAvailabilityUnavailableUnauthenticated() async {
        var alertInputType: AlertInputType?

        let uuid = UUID.mock.uuidString
        var availability = SecureConversations.Availability.mock
        availability.environment.getQueues = {
            let queue = Queue.mock(
                id: uuid,
                name: "",
                status: .open,
                isDefault: true,
                media: [.messaging]
            )
            return [queue]
        }

        availability.environment.isAuthenticated = { false }
        availability.environment.queuesMonitor = .mock(getQueues: availability.environment.getQueues)

        let delegate: (WelcomeViewModel.DelegateEvent) -> Void = { event in
            switch event {
            case let .showAlert(type):
                alertInputType = type
            default: break
            }
        }

        viewModel = .init(
            environment: .mock(queueIds: [uuid]),
            availability: availability,
            delegate: delegate
        )
        await viewModel.checkSecureConversationsAvailability()

        XCTAssertEqual(viewModel.availabilityStatus, .unavailable(.unauthenticated))
        let isValidInput: Bool
        if case .unavailableMessageCenterForBeingUnauthenticated = alertInputType {
            isValidInput = true
        } else {
            isValidInput = false
        }
        XCTAssertTrue(isValidInput)
    }
}

// File upload
extension SecureConversationsWelcomeViewModelTests {
    func testFileUploadSelectsSecureEndpoint() {
        viewModel.environment.getCurrentEngagement = { nil }
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)
        viewModel.delegate = { event in
            switch event {
            case let .mediaPickerRequested(_, _, callback):
                callback(.photoLibrary)
            case .pickMedia(let callback, _):
                callback(.pickedMedia(PickedMedia.image(URL.mock)))
            default: break
            }
        }

        viewModel.presentMediaPicker(from: UIView())

        if case .toSecureMessaging = viewModel.fileUploadListModel.environment.uploader.environment.uploadFile {
            XCTAssertTrue(true)
        } else {
            XCTFail()
        }
    }

    func testFileUploadSelectsChatEndpoint() {
        viewModel.environment.getCurrentEngagement = { .mock() }
        viewModel.fileUploadListModel.environment.uploader = FileUploader(maximumUploads: 100, environment: .mock)
        viewModel.delegate = { event in
            switch event {
            case let .mediaPickerRequested(_, _, callback):
                callback(.photoLibrary)
            case .pickMedia(let callback, _):
                callback(.pickedMedia(PickedMedia.image(URL.mock)))
            default: break
            }
        }

        viewModel.presentMediaPicker(from: UIView())

        if case .toEngagement = viewModel.fileUploadListModel.environment.uploader.environment.uploadFile {
            XCTAssertTrue(true)
        } else {
            XCTFail()
        }
    }
}

// File upload availability helpers
private extension SecureConversationsWelcomeViewModelTests {
    /// A started model whose site allows visitor attachments and whose service is available, so the
    /// file picker depends only on secure file upload availability and the ongoing engagement.
    @MainActor
    func makeModelWithAttachmentsAllowed(
        fileUploadAvailabilityStream: @escaping CoreSdkClient.SecureConversations.FileUploadAvailabilityStream,
        getCurrentEngagement: @escaping CoreSdkClient.GetCurrentEngagement
    ) async throws -> WelcomeViewModel {
        let site: CoreSdkClient.Site = try .mock(
            allowedFileContentTypes: ["image/jpeg"],
            allowedFileSenders: .init(operator: true, visitor: true)
        )
        var environment = WelcomeViewModel.Environment.mock(getCurrentEngagement: getCurrentEngagement)
        environment.fetchSiteConfigurations = { site }
        environment.secureConversations.fileUploadAvailabilityStream = fileUploadAvailabilityStream
        let model = WelcomeViewModel(environment: environment, availability: .mock)
        await model.start()
        model.availabilityStatus = .available(.queues(queueIds: []))
        return model
    }

    @MainActor
    func waitForSecureFileUploadAvailability(_ isAvailable: Bool, of model: WelcomeViewModel) async {
        guard model.isSecureFileUploadAvailable != isAvailable else { return }
        let reported = expectation(description: "Secure file upload availability is \(isAvailable)")
        reported.assertForOverFulfill = false
        model.delegate = { [weak model] event in
            guard case .renderProps = event, model?.isSecureFileUploadAvailable == isAvailable else { return }
            reported.fulfill()
        }
        await fulfillment(of: [reported], timeout: 1)
        model.delegate = nil
    }

    func filePickerButton(of model: WelcomeViewModel) -> SecureConversations.WelcomeViewSwiftUI.Props.FilePickerButton? {
        guard case .welcome(let props) = model.props() else {
            XCTFail("Expected welcome props")
            return nil
        }
        return props.filePickerButton
    }
}
