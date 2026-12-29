import Combine
import XCTest

@testable import GliaWidgets

extension GliaTests {
    @MainActor
    func testClearVisitorDataCallsCoreWithoutInteraction() async throws {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        var events: [GliaEvent] = []
        sdk.onEvent = { events.append($0) }
        var clearSessionCalls: [Bool] = []
        sdk.environment.coreSdk.getCurrentEngagement = { nil }
        sdk.environment.coreSdk.clearSession = { stopPushNotifications in
            clearSessionCalls.append(stopPushNotifications)
        }

        sdk.clearVisitorData()

        XCTAssertEqual(clearSessionCalls, [true])
        XCTAssertEqual(events, [])
    }

    @MainActor
    func testClearVisitorDataEndsEngagementAndClosesUI() async throws {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        var events: [GliaEvent] = []
        try sdk.getEngagementLauncher(queueId: "mockedQueueId").startChat()
        sdk.onEvent = { events.append($0) }
        weak var rootCoordinator = sdk.rootCoordinator
        XCTAssertNotNil(rootCoordinator)
        sdk.environment.coreSdk.getCurrentEngagement = { .mock() }
        var clearSessionCalls: [Bool] = []
        sdk.environment.coreSdk.clearSession = { stopPushNotifications in
            clearSessionCalls.append(stopPushNotifications)
            // Core drops the engagement while clearing.
            sdk.environment.coreSdk.getCurrentEngagement = { nil }
        }

        sdk.clearVisitorData()

        XCTAssertEqual(clearSessionCalls, [true])
        XCTAssertNil(sdk.rootCoordinator)
        XCTAssertNil(rootCoordinator)
        XCTAssertEqual(sdk.interactor?.state, InteractorState.none)
        XCTAssertEqual(events.filter { $0 == .ended }, [.ended])
    }

    @MainActor
    func testClearVisitorDataCancelsQueueAndClosesUI() async throws {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        var events: [GliaEvent] = []
        sdk.environment.coreSdk.getCurrentEngagement = { nil }
        try sdk.getEngagementLauncher(queueId: "mockedQueueId").startChat()
        sdk.interactor?.state = .enqueued(.mock, .chat)
        sdk.onEvent = { events.append($0) }
        weak var rootCoordinator = sdk.rootCoordinator
        XCTAssertNotNil(rootCoordinator)
        sdk.environment.coreSdk.clearSession = { _ in }

        sdk.clearVisitorData()

        XCTAssertNil(sdk.rootCoordinator)
        XCTAssertNil(rootCoordinator)
        XCTAssertEqual(sdk.interactor?.state, InteractorState.none)
        XCTAssertEqual(events.filter { $0 == .ended }, [.ended])
    }

    @MainActor
    func testClearVisitorDataEndsCallVisualizerEngagement() async throws {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        var events: [GliaEvent] = []
        let ended = expectation(description: "Ended event")
        sdk.onEvent = {
            events.append($0)
            if $0 == .ended {
                ended.fulfill()
            }
        }
        sdk.environment.coreSdk.getCurrentEngagement = { .mock(source: .callVisualizer) }
        sdk.environment.coreSdk.clearSession = { _ in
            sdk.environment.coreSdk.getCurrentEngagement = { nil }
        }

        sdk.clearVisitorData()

        await fulfillment(of: [ended], timeout: 1)
        XCTAssertEqual(events, [.ended])
    }

    @MainActor
    func testClearVisitorDataCallsCoreWhenSdkIsNotConfigured() async throws {
        var environment = Self.makeClearVisitorDataEnvironment()
        var clearSessionCalls: [Bool] = []
        environment.coreSdk.getCurrentEngagement = { .mock() }
        environment.coreSdk.clearSession = { stopPushNotifications in
            clearSessionCalls.append(stopPushNotifications)
        }
        let sdk = Glia(environment: environment)

        sdk.clearVisitorData()

        XCTAssertEqual(clearSessionCalls, [true])
    }

    @MainActor
    func testClearVisitorDataClearsCoreSessionBeforeClosingUI() async throws {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        sdk.environment.coreSdk.getCurrentEngagement = { nil }
        try sdk.getEngagementLauncher(queueId: "mockedQueueId").startChat()
        var wasUIOpenWhenClearingCoreSession: Bool?
        sdk.environment.coreSdk.clearSession = { _ in
            wasUIOpenWhenClearingCoreSession = sdk.rootCoordinator != nil
        }

        sdk.clearVisitorData()

        XCTAssertEqual(wasUIOpenWhenClearingCoreSession, true)
        XCTAssertNil(sdk.rootCoordinator)
    }

    @MainActor
    func testDeauthenticateClosesEngagementUI() async throws {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        let authentication = CoreSdkClient.Authentication(deauthenticateWithCallback: { _, callback in
            callback(.success(()))
        })
        sdk.environment.coreSdk.authentication = { _ in authentication }
        sdk.environment.coreSdk.getCurrentEngagement = { nil }
        try sdk.getEngagementLauncher(queueId: "mockedQueueId").startChat()
        weak var rootCoordinator = sdk.rootCoordinator
        XCTAssertNotNil(rootCoordinator)

        try await sdk.authentication(with: .allowedDuringEngagement).deauthenticate()

        XCTAssertNil(sdk.rootCoordinator)
        XCTAssertNil(rootCoordinator)
        XCTAssertEqual(sdk.interactor?.state, InteractorState.none)
    }

    @MainActor
    func testClearVisitorDataDeletesAttachmentsAndCachedImages() async throws {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        sdk.environment.coreSdk.getCurrentEngagement = { nil }
        sdk.environment.coreSdk.clearSession = { _ in }
        let stored = observeStoredData(of: sdk)

        sdk.clearVisitorData()

        await fulfillment(of: [stored.attachmentDeleted, stored.imagesCleared], timeout: 1)
    }

    @MainActor
    func testDeauthenticateDeletesAttachmentsAndCachedImages() async throws {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        stubDeauthentication(of: sdk, result: .success(()))
        sdk.environment.coreSdk.getCurrentEngagement = { nil }
        let stored = observeStoredData(of: sdk)

        try await sdk.authentication(with: .allowedDuringEngagement).deauthenticate()

        await fulfillment(of: [stored.attachmentDeleted, stored.imagesCleared], timeout: 1)
    }

    @MainActor
    func testFailedDeauthenticateKeepsUIAndCachedImages() async throws {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        stubDeauthentication(of: sdk, result: .failure(CoreSdkClient.GliaCoreError.mock()))
        sdk.environment.coreSdk.getCurrentEngagement = { nil }
        sdk.environment.imageViewCache.removeAll = { XCTFail("Images must stay cached") }
        sdk.environment.fileManager.contentsOfDirectoryAtPath = { _ in
            XCTFail("Attachments must stay stored")
            return []
        }
        try sdk.getEngagementLauncher(queueId: "mockedQueueId").startChat()

        do {
            try await sdk.authentication(with: .allowedDuringEngagement).deauthenticate()
            XCTFail("Expected deauthentication to fail")
        } catch {}

        XCTAssertNotNil(sdk.rootCoordinator)
    }

    @MainActor
    func testDeauthenticateClosesCallVisualizerScreensWithoutEndedEvent() async throws {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        var events: [GliaEvent] = []
        sdk.onEvent = { events.append($0) }
        sdk.environment.coreSdk.getCurrentEngagement = { .mock(source: .callVisualizer) }
        let authentication = CoreSdkClient.Authentication(deauthenticateWithCallback: { _, callback in
            // Core drops the engagement before it reports the result.
            sdk.environment.coreSdk.getCurrentEngagement = { nil }
            callback(.success(()))
        })
        sdk.environment.coreSdk.authentication = { _ in authentication }
        sdk.callVisualizer.coordinator = .init(environment: .mock)
        sdk.callVisualizer.coordinator.showVideoCallViewController()
        XCTAssertNotNil(sdk.callVisualizer.coordinator.videoCallCoordinator)

        try await sdk.authentication(with: .allowedDuringEngagement).deauthenticate()

        XCTAssertNil(sdk.callVisualizer.coordinator.videoCallCoordinator)
        XCTAssertEqual(events, [])
    }

    @MainActor
    func testLogoutCancelsWorkWaitingForPreviousVisitor() async throws {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        sdk.environment.coreSdk.getCurrentEngagement = { nil }
        sdk.environment.coreSdk.clearSession = { _ in }
        var isWorkCancelled = false
        AnyCancellable { isWorkCancelled = true }.store(in: &sdk.visitorCancelBag)
        let previousSessionID = sdk.visitorSessionID

        sdk.clearVisitorData()

        XCTAssertTrue(isWorkCancelled)
        XCTAssertNotEqual(sdk.visitorSessionID, previousSessionID)
    }

    @MainActor
    func testLogoutClosesOpenAlert() async throws {
        let (window, sdk) = try await makeSdkWithAlertWindow()
        defer { window.isHidden = true }
        sdk.alertManager.present(in: .root(try XCTUnwrap(window.rootViewController)), as: .leaveQueue(confirmed: {}))
        XCTAssertNotNil(window.rootViewController?.presentedViewController)

        sdk.clearVisitorData()

        await waitUntil { window.rootViewController?.presentedViewController == nil }
    }

    @MainActor
    func testLogoutKeepsPushPermissionAlertThatCoreWaitsFor() async throws {
        let (window, sdk) = try await makeSdkWithAlertWindow()
        defer { window.isHidden = true }
        sdk.alertManager.present(
            in: .root(try XCTUnwrap(window.rootViewController)),
            as: .requestPushNotificationsPermissions(confirmed: {}, declined: {})
        )

        sdk.clearVisitorData()

        XCTAssertNotNil(window.rootViewController?.presentedViewController)
    }
}

private extension GliaTests {
    @MainActor
    func makeSdkWithAlertWindow() async throws -> (UIWindow, Glia) {
        let sdk = try await makeConfiguredSdkForClearVisitorData()
        sdk.environment.coreSdk.getCurrentEngagement = { nil }
        sdk.environment.coreSdk.clearSession = { _ in }
        sdk.alertManager.setViewControllerPresentationAnimated(false)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        return (window, sdk)
    }

    func stubDeauthentication(of sdk: Glia, result: Result<Void, Error>) {
        let authentication = CoreSdkClient.Authentication(deauthenticateWithCallback: { _, callback in
            callback(result)
        })
        sdk.environment.coreSdk.authentication = { _ in authentication }
    }

    func observeStoredData(
        of sdk: Glia
    ) -> (attachmentDeleted: XCTestExpectation, imagesCleared: XCTestExpectation) {
        let attachmentDeleted = expectation(description: "Attachment deleted")
        let imagesCleared = expectation(description: "Image cache cleared")
        sdk.environment.fileManager.contentsOfDirectoryAtPath = { _ in ["file-id"] }
        sdk.environment.fileManager.removeItemAtPath = { path in
            XCTAssertTrue(path.hasSuffix("GliaWidgets/Attachments/file-id"))
            attachmentDeleted.fulfill()
        }
        sdk.environment.imageViewCache.removeAll = { imagesCleared.fulfill() }
        return (attachmentDeleted, imagesCleared)
    }

    static func makeClearVisitorDataEnvironment() -> Glia.Environment {
        var environment = Glia.Environment.failing
        var logger = CoreSdkClient.Logger.failing
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        environment.coreSdk.createLogger = { _ in logger }
        environment.print = .mock
        environment.conditionalCompilation.isDebug = { true }
        environment.gcd.mainQueue.async = { $0() }
        environment.gcd.mainQueue.asyncIfNeeded = { $0() }
        environment.fileManager.urlsForDirectoryInDomainMask = { _, _ in [.mock] }
        environment.fileManager.contentsOfDirectoryAtPath = { _ in [] }
        environment.imageViewCache.removeAll = {}
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = {
            AsyncThrowingStream { $0.finish() }
        }
        return environment
    }

    func makeConfiguredSdkForClearVisitorData() async throws -> Glia {
        var environment = Self.makeClearVisitorDataEnvironment()
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSdk.localeProvider.getRemoteString = { _ in nil }
        environment.coreSdk.secureConversations.getUnreadMessageCount = { 0 }
        environment.callVisualizerPresenter = .init(presenter: { nil })
        var engCoordEnvironment = EngagementCoordinator.Environment.engagementCoordEnvironmentWithKeyWindow
        engCoordEnvironment.fileManager = .mock
        environment.createRootCoordinator = { _, _, _, _, _, _, _ in
            EngagementCoordinator.mock(environment: engCoordEnvironment)
        }
        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        try await sdk.configure(with: .mock(), theme: .mock())
        // A launch right after `configure` is deferred until the pending status is resolved.
        await sdk.pendingInteraction?.pendingStatusTask?.value
        return sdk
    }
}
