@testable import GliaWidgets
import XCTest

extension GliaTests {
    @MainActor
    func test_skipLiveObservationConfirmations() async throws {
        var sdkEnv = Glia.Environment.failing
        sdkEnv.coreSDKConfigurator.configureWithInteractor = { _ in }
        let rootCoordinator = EngagementCoordinator.mock(
            engagementLaunching: .direct(kind: .chat),
            environment: .engagementCoordEnvironmentWithKeyWindow
        )
        sdkEnv.createRootCoordinator = { _, _, _, _, _, _, _ in
            rootCoordinator
        }
        sdkEnv.print.printClosure = { _, _, _ in }
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        logger.warningClosure = { _, _, _, _ in }
        sdkEnv.coreSdk.createLogger = { _ in logger }
        sdkEnv.gcd.mainQueue.async = { $0() }
        let siteMock = try CoreSdkClient.Site.mock()
        sdkEnv.coreSdk.fetchSiteConfigurations = { siteMock }
        sdkEnv.conditionalCompilation.isDebug = { true }
        sdkEnv.coreSDKConfigurator.configureWithConfiguration = { _ in }
        sdkEnv.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }

        let window = UIWindow(frame: .zero)
        window.rootViewController = .init()
        window.makeKeyAndVisible()
        sdkEnv.uiApplication.windows = { [window] }
        enum Call {
            case snackBarPresent
        }

        var calls: [Call] = []
        var snackBar: SnackBar = .mock
        snackBar.present = { _, _, _, _, _, _, _ in
            calls.append(.snackBarPresent)
        }
        DependencyContainer.current.widgets.snackBar = snackBar

        sdkEnv.coreSdk.getQueues = { [] }
        sdkEnv.coreSdk.queueUpdatesStream = { _ in AsyncThrowingStream { $0.finish() } }

        let sdk = Glia(environment: sdkEnv)
        sdk.rootCoordinator = rootCoordinator

        try await sdk.configure(with: .mock(), features: .all)
        sdk.stringProvidingPhase = .configured { _ in
            return ""
        }
        guard let interactor = sdk.interactor else {
            XCTFail("Interactor missing")
            return
        }

        let engagement = CoreSdkClient.Engagement.mock()
        await sdk.restoreOngoingEngagement(
            configuration: .mock(),
            currentEngagement: engagement,
            interactor: interactor,
            features: .all,
            maximize: false
        )

        try XCTAssertTrue(XCTUnwrap(sdk.interactor?.skipLiveObservationConfirmations))
        XCTAssertEqual(calls, [.snackBarPresent])

        // end restored engagement
        sdk.interactor?.end(with: .visitorHungUp)

        let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
        try engagementLauncher.startChat()

        try XCTAssertFalse(XCTUnwrap(sdk.interactor?.skipLiveObservationConfirmations))
    }

    @MainActor
    func test_restoreOngoingIfPresentShouldNotRestoreIfCoordinatorisPresent() async throws {
        // CoreSDK mock
        var sdkEnv = Glia.Environment.failing
        sdkEnv.coreSDKConfigurator.configureWithInteractor = { _ in }
        let rootCoordinator = EngagementCoordinator.mock(
            engagementLaunching: .direct(kind: .chat),
            environment: .engagementCoordEnvironmentWithKeyWindow
        )
        sdkEnv.createRootCoordinator = { _, _, _, _, _, _, _ in
            rootCoordinator
        }
        sdkEnv.print.printClosure = { _, _, _ in }
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        logger.warningClosure = { _, _, _, _ in }
        sdkEnv.coreSdk.createLogger = { _ in logger }
        sdkEnv.gcd.mainQueue.async = { $0() }
        sdkEnv.coreSdk.localeProvider.getRemoteString = { _ in nil }
        let siteMock = try CoreSdkClient.Site.mock()
        sdkEnv.coreSdk.fetchSiteConfigurations = { siteMock }
        sdkEnv.conditionalCompilation.isDebug = { true }
        sdkEnv.coreSDKConfigurator.configureWithConfiguration = { _ in }
        sdkEnv.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }

        let window = UIWindow(frame: .zero)
        window.rootViewController = .init()
        window.makeKeyAndVisible()
        sdkEnv.uiApplication.windows = { [window] }
        sdkEnv.coreSdk.getQueues = { [] }
        sdkEnv.coreSdk.queueUpdatesStream = { _ in AsyncThrowingStream { $0.finish() } }
        let engagement = CoreSdkClient.Engagement.mock()
        let engagmentStarted = Boxed<Bool>(value: false)
        sdkEnv.coreSdk.getCurrentEngagement = { [engagmentStarted] in
            engagmentStarted.value ? engagement : nil
        }

        // WidgetSDK
        let sdk = Glia(environment: sdkEnv)
        try await sdk.configure(with: .mock(), features: .all)
        // The launch is deferred until the pending status is resolved.
        await waitUntil { sdk.pendingInteraction?.isPendingStatusResolved == true }

        // Start chat engagement
        let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
        try engagementLauncher.startChat()
        engagmentStarted.value = true

        // try restore
        await sdk.restoreOngoingEngagementIfPresent()

        XCTAssertNotEqual(sdk.engagementRestorationState, .restored)
    }

    @MainActor
    func test_restoreOngoingIfPresentShouldNotRestoreIfWeAlreadyRestoring() async throws {
        // CoreSDK mock
        var sdkEnv = Glia.Environment.failing
        sdkEnv.coreSDKConfigurator.configureWithInteractor = { _ in }
        let rootCoordinator = EngagementCoordinator.mock(
            engagementLaunching: .direct(kind: .chat),
            environment: .engagementCoordEnvironmentWithKeyWindow
        )
        sdkEnv.createRootCoordinator = { _, _, _, _, _, _, _ in
            rootCoordinator
        }
        sdkEnv.print.printClosure = { _, _, _ in }
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        logger.warningClosure = { _, _, _, _ in }
        sdkEnv.coreSdk.createLogger = { _ in logger }
        sdkEnv.gcd.mainQueue.async = { $0() }
        sdkEnv.coreSdk.localeProvider.getRemoteString = { _ in nil }
        let siteMock = try CoreSdkClient.Site.mock()
        sdkEnv.coreSdk.fetchSiteConfigurations = { siteMock }
        sdkEnv.conditionalCompilation.isDebug = { true }
        sdkEnv.coreSDKConfigurator.configureWithConfiguration = { _ in }
        sdkEnv.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }

        let window = UIWindow(frame: .zero)
        window.rootViewController = .init()
        window.makeKeyAndVisible()
        sdkEnv.uiApplication.windows = { [window] }
        sdkEnv.coreSdk.getQueues = { [] }
        sdkEnv.coreSdk.queueUpdatesStream = { _ in AsyncThrowingStream { $0.finish() } }
        let engagement = CoreSdkClient.Engagement.mock()
        let configured = Boxed<Bool>(value: false)
        sdkEnv.coreSdk.getCurrentEngagement = { [configured] in
            configured.value ? engagement : nil
        }

        // WidgetSDK
        let sdk = Glia(environment: sdkEnv)
        try await sdk.configure(with: .mock(), features: .all)
        configured.value = true

        // Set restoring engagement state
        sdk.engagementRestorationState = .restoring

        // try restore
        await sdk.restoreOngoingEngagementIfPresent()

        XCTAssertNotEqual(sdk.engagementRestorationState, .restored)
    }

    @MainActor
    func test_restoreOngoingSecureConversationEngagement() async throws {
        var sdkEnv = Glia.Environment.failing
        sdkEnv.coreSDKConfigurator.configureWithInteractor = { _ in }
        sdkEnv.createRootCoordinator = { _, _, _, engagementLaunching, _, _, _ in
            EngagementCoordinator.mock(
                engagementLaunching: engagementLaunching,
                environment: .engagementCoordEnvironmentWithKeyWindow
            )
        }
        sdkEnv.print.printClosure = { _, _, _ in }
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        sdkEnv.coreSdk.createLogger = { _ in logger }
        let siteMock = try CoreSdkClient.Site.mock()
        sdkEnv.coreSdk.fetchSiteConfigurations = { siteMock }
        sdkEnv.conditionalCompilation.isDebug = { true }
        sdkEnv.coreSDKConfigurator.configureWithConfiguration = { _ in }
        let uuidGen = UUID.incrementing
        sdkEnv.coreSdk.secureConversations.unreadMessageCountStream = { AsyncThrowingStream { $0.finish() } }
        sdkEnv.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }
        sdkEnv.gcd.mainQueue.async = { $0() }

        let window = UIWindow(frame: .zero)
        window.rootViewController = .init()
        window.makeKeyAndVisible()
        sdkEnv.uiApplication.windows = { [window] }
        enum Call {
            case snackBarPresent
            case engagementStarted
            case minimized
        }

        var calls: [Call] = []
        var snackBar: SnackBar = .mock
        snackBar.present = { _, _, _, _, _, _, _ in
            calls.append(.snackBarPresent)
        }
        DependencyContainer.current.widgets.snackBar = snackBar

        let sdk = Glia(environment: sdkEnv)
        try await sdk.configure(with: .mock(), features: .all)
        sdk.environment.coreSdk.getCurrentEngagement = { .mock() }
        sdk.stringProvidingPhase = .configured { _ in
            return ""
        }
        sdk.onEvent = { event in
            switch event {
            case .started:
                calls.append(.engagementStarted)
            case .minimized:
                calls.append(.minimized)
            default:
                XCTFail("Unexpected event received")
            }
        }
        guard let interactor = sdk.interactor else {
            XCTFail("Interactor missing")
            return
        }
        interactor.state = .engaged(.mock())

        // Will be removed when async state observing is implemented
        await waitUntil {
            sdk.rootCoordinator?.gliaViewController != nil
        }
        XCTAssertNotNil(sdk.rootCoordinator?.gliaViewController)
        XCTAssertEqual(calls, [.engagementStarted, .minimized, .snackBarPresent])
    }

    func test_sdkDoesNotRestoreOngoingTransferredSecureConversation() async throws {
        var sdkEnv = Glia.Environment.failing
        sdkEnv.coreSDKConfigurator.configureWithInteractor = { _ in }
        sdkEnv.createRootCoordinator = { _, _, _, _, _, _, _ in
            XCTFail("SDK should not create root coordinator")
            return .mock()
        }
        sdkEnv.print.printClosure = { _, _, _ in }
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        sdkEnv.coreSdk.createLogger = { _ in logger }
        let siteMock = try CoreSdkClient.Site.mock()
        sdkEnv.coreSdk.fetchSiteConfigurations = { siteMock }
        sdkEnv.conditionalCompilation.isDebug = { true }
        sdkEnv.coreSDKConfigurator.configureWithConfiguration = { _ in }
        let uuidGen = UUID.incrementing
        sdkEnv.coreSdk.secureConversations.unreadMessageCountStream = { AsyncThrowingStream { $0.finish() } }
        sdkEnv.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }
        sdkEnv.gcd.mainQueue.async = { $0() }

        let window = UIWindow(frame: .zero)
        window.rootViewController = .init()
        window.makeKeyAndVisible()
        sdkEnv.uiApplication.windows = { [window] }

        var snackBar: SnackBar = .mock
        snackBar.present = { _, _, _, _, _, _, _ in
            XCTFail("SDK should not present snackBar")
        }
        DependencyContainer.current.widgets.snackBar = snackBar

        let sdk = Glia(environment: sdkEnv)
        try await sdk.configure(with: .mock(), features: .all)
        sdk.environment.coreSdk.getCurrentEngagement = {
            .mock(status: .transferring, capabilities: .init(text: true))
        }
        sdk.stringProvidingPhase = .configured { _ in
            return ""
        }
        sdk.onEvent = { _ in
            XCTFail("Unexpected event received")
        }
        guard let interactor = sdk.interactor else {
            XCTFail("Interactor missing")
            return
        }
        interactor.state = .engaged(.mock())

        XCTAssertNil(sdk.rootCoordinator?.gliaViewController)
    }

    @MainActor
    func test_sdkRestoresMessagingWhenOngoingEngagementExistsAndPendingInteractionIsTrue() async throws {
        enum Call {
            case snackBarPresent
            case engagementStarted
            case minimized
            case maximized
        }
        var calls: [Call] = []
        var sdkEnv = Glia.Environment.failing
        sdkEnv.coreSDKConfigurator.configureWithInteractor = { _ in }
        var launching: EngagementCoordinator.EngagementLaunching?
        sdkEnv.createRootCoordinator = { _, _, _, engagementLaunching, _, _, _ in
            launching = engagementLaunching
            return EngagementCoordinator.mock(
                engagementLaunching: engagementLaunching,
                environment: .engagementCoordEnvironmentWithKeyWindow
            )
        }
        sdkEnv.print.printClosure = { _, _, _ in }
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        sdkEnv.coreSdk.createLogger = { _ in logger }
        let siteMock = try CoreSdkClient.Site.mock()
        sdkEnv.coreSdk.fetchSiteConfigurations = { siteMock }
        sdkEnv.conditionalCompilation.isDebug = { true }
        sdkEnv.coreSDKConfigurator.configureWithConfiguration = { _ in }

        var snackBar: SnackBar = .mock
        snackBar.present = { _, _, _, _, _, _, _ in
            calls.append(.snackBarPresent)
        }
        DependencyContainer.current.widgets.snackBar = snackBar

        let uuidGen = UUID.incrementing
        sdkEnv.coreSdk.secureConversations.unreadMessageCountStream = { AsyncThrowingStream { $0.finish() } }
        sdkEnv.coreSdk.secureConversations.pendingSecureConversationStatusStream = {
            AsyncThrowingStream { continuation in
                continuation.yield(true)
                continuation.finish()
            }
        }
        sdkEnv.gcd.mainQueue.async = { $0() }

        let window = UIWindow(frame: .zero)
        window.rootViewController = .init()
        window.makeKeyAndVisible()
        sdkEnv.uiApplication.windows = { [window] }

        let sdk = Glia(environment: sdkEnv)
        try await sdk.configure(with: .mock(), features: .all)
        sdk.environment.coreSdk.getCurrentEngagement = { .mock() }
        sdk.stringProvidingPhase = .configured { _ in
            return ""
        }
        sdk.onEvent = { event in
            switch event {
            case .started:
                calls.append(.engagementStarted)
            case .minimized:
                calls.append(.minimized)
            default:
                XCTFail("Unexpected event received")
            }
        }
        guard let interactor = sdk.interactor else {
            XCTFail("Interactor missing")
            return
        }
        interactor.state = .engaged(.mock())

        // Will be removed when async state observing is implemented
        await waitUntil {
            sdk.rootCoordinator?.gliaViewController != nil
        }
        XCTAssertNotNil(sdk.rootCoordinator?.gliaViewController)
        XCTAssertEqual(launching, .direct(kind: .messaging(.chatTranscript)))
        XCTAssertEqual(calls, [.engagementStarted, .minimized, .snackBarPresent])
    }

    @MainActor
    func test_restoreOngoingEngagementResetsStateWhenMobileObservationIsDisabled() async throws {
        let site = try CoreSdkClient.Site.mock(mobileObservationEnabled: false)
        let (sdk, interactor) = try await makeConfiguredSdkForRestoreStateTests {
            site
        }

        await sdk.restoreOngoingEngagement(
            configuration: .mock(),
            currentEngagement: .mock(),
            interactor: interactor,
            features: .all,
            maximize: false
        )

        XCTAssertEqual(sdk.engagementRestorationState, .restored)
    }

    @MainActor
    func test_restoreOngoingEngagementResetsStateWhenSiteConfigurationFetchFails() async throws {
        let expectedError = NSError(domain: "restore-site-config", code: 1)
        let (sdk, interactor) = try await makeConfiguredSdkForRestoreStateTests {
            throw expectedError
        }

        await sdk.restoreOngoingEngagement(
            configuration: .mock(),
            currentEngagement: .mock(),
            interactor: interactor,
            features: .all,
            maximize: false
        )

        XCTAssertEqual(sdk.engagementRestorationState, .restored)
    }

    @MainActor
    func test_restoreOngoingEngagementMarksRestoredBeforeFetchingSiteConfiguration() async throws {
        let site = try CoreSdkClient.Site.mock(mobileObservationEnabled: false)
        var sdkReference: Glia?
        var stateDuringSiteFetch: EngagementRestorationState?
        let (sdk, interactor) = try await makeConfiguredSdkForRestoreStateTests {
            stateDuringSiteFetch = await MainActor.run { sdkReference?.engagementRestorationState }
            return site
        }
        sdkReference = sdk

        await sdk.restoreOngoingEngagement(
            configuration: .mock(),
            currentEngagement: .mock(),
            interactor: interactor,
            features: .all,
            maximize: false
        )

        XCTAssertEqual(stateDuringSiteFetch, .restored)
    }

    @MainActor
    func test_configureRestoresOngoingEngagementBeforeCompleting() async throws {
        var sdkEnv = Glia.Environment.failing
        sdkEnv.coreSDKConfigurator.configureWithInteractor = { _ in }
        sdkEnv.createRootCoordinator = { _, _, _, engagementLaunching, _, _, _ in
            EngagementCoordinator.mock(
                engagementLaunching: engagementLaunching,
                environment: .engagementCoordEnvironmentWithKeyWindow
            )
        }
        sdkEnv.print.printClosure = { _, _, _ in }
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        logger.warningClosure = { _, _, _, _ in }
        sdkEnv.coreSdk.createLogger = { _ in logger }
        let site = try CoreSdkClient.Site.mock(mobileObservationEnabled: false)
        sdkEnv.coreSdk.fetchSiteConfigurations = { site }
        sdkEnv.conditionalCompilation.isDebug = { true }
        sdkEnv.coreSdk.localeProvider.getRemoteString = { _ in nil }
        var isEngagementRestoredByCore = false
        sdkEnv.coreSDKConfigurator.configureWithConfiguration = { _ in
            isEngagementRestoredByCore = true
        }
        sdkEnv.coreSdk.getCurrentEngagement = {
            isEngagementRestoredByCore ? .mock() : nil
        }
        sdkEnv.coreSdk.secureConversations.unreadMessageCountStream = { AsyncThrowingStream { $0.finish() } }
        sdkEnv.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }
        sdkEnv.gcd.mainQueue.async = { $0() }
        sdkEnv.coreSdk.getQueues = { [] }
        sdkEnv.coreSdk.queueUpdatesStream = { _ in AsyncThrowingStream { $0.finish() } }

        let window = UIWindow(frame: .zero)
        window.rootViewController = .init()
        window.makeKeyAndVisible()
        sdkEnv.uiApplication.windows = { [window] }

        let sdk = Glia(environment: sdkEnv)
        sdk.stringProvidingPhase = .configured { _ in "" }
        try await sdk.configure(with: .mock(), features: .all)

        XCTAssertNotNil(sdk.rootCoordinator)
        XCTAssertEqual(sdk.engagementRestorationState, .restored)
    }

    @MainActor
    func test_engagedStateRestoresEngagementAfterSuccessfulAuthentication() async throws {
        try await assertEngagedStateRestoresEngagement(afterAuthenticationResult: .success(()))
    }

    @MainActor
    func test_engagedStateRestoresEngagementAfterFailedAuthentication() async throws {
        try await assertEngagedStateRestoresEngagement(
            afterAuthenticationResult: .failure(CoreSdkClient.SalemoveError.mock())
        )
    }
}

private extension GliaTests {
    @MainActor
    func makeConfiguredSdkForRestoreStateTests(
        fetchSiteConfigurations: @escaping CoreSdkClient.FetchSiteConfigurations
    ) async throws -> (sdk: Glia, interactor: Interactor) {
        var sdkEnv = Glia.Environment.failing
        sdkEnv.coreSDKConfigurator.configureWithInteractor = { _ in }
        sdkEnv.createRootCoordinator = { _, _, _, engagementLaunching, _, _, _ in
            EngagementCoordinator.mock(
                engagementLaunching: engagementLaunching,
                environment: .engagementCoordEnvironmentWithKeyWindow
            )
        }
        sdkEnv.print.printClosure = { _, _, _ in }

        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        logger.warningClosure = { _, _, _, _ in }
        sdkEnv.coreSdk.createLogger = { _ in logger }
        sdkEnv.coreSdk.fetchSiteConfigurations = fetchSiteConfigurations
        sdkEnv.conditionalCompilation.isDebug = { true }
        sdkEnv.coreSDKConfigurator.configureWithConfiguration = { _ in }
        sdkEnv.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }
        sdkEnv.gcd.mainQueue.async = { $0() }

        let window = UIWindow(frame: .zero)
        window.rootViewController = .init()
        window.makeKeyAndVisible()
        sdkEnv.uiApplication.windows = { [window] }
        sdkEnv.coreSdk.getQueues = { [] }
        sdkEnv.coreSdk.queueUpdatesStream = { _ in AsyncThrowingStream { $0.finish() } }

        let sdk = Glia(environment: sdkEnv)
        try await sdk.configure(with: .mock(), features: .all)
        sdk.stringProvidingPhase = .configured { _ in "" }

        return (sdk, try XCTUnwrap(sdk.interactor))
    }

    @MainActor
    func assertEngagedStateRestoresEngagement(
        afterAuthenticationResult authenticationResult: Result<Void, Error>,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        var gliaEnv = Glia.Environment.failing
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        gliaEnv.coreSdk.createLogger = { _ in logger }
        gliaEnv.conditionalCompilation.isDebug = { true }
        gliaEnv.coreSdk.secureConversations.unreadMessageCountStream = { AsyncThrowingStream { $0.finish() } }
        gliaEnv.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }
        gliaEnv.coreSDKConfigurator.configureWithInteractor = { _ in }
        gliaEnv.coreSDKConfigurator.configureWithConfiguration = { _ in }
        let authentication = CoreSdkClient.Authentication(authenticateWithIdToken: { _, _, _, completion in
            completion(authenticationResult)
        })
        gliaEnv.coreSdk.authentication = { _ in authentication }
        let currentEngagement = Boxed<CoreSdkClient.Engagement?>(value: nil)
        gliaEnv.coreSdk.getCurrentEngagement = { [currentEngagement] in currentEngagement.value }
        gliaEnv.gcd.mainQueue.async = { $0() }
        gliaEnv.gcd.mainQueue.asyncAfterDeadline = { _, callback in callback() }
        gliaEnv.coreSdk.fetchSiteConfigurations = { try .mock() }
        gliaEnv.coreSdk.localeProvider.getRemoteString = { _ in nil }
        gliaEnv.createRootCoordinator = { _, _, _, engagementLaunching, _, _, _ in
            EngagementCoordinator.mock(
                engagementLaunching: engagementLaunching,
                environment: .engagementCoordEnvironmentWithKeyWindow
            )
        }
        let window = UIWindow(frame: .zero)
        window.rootViewController = .init()
        window.makeKeyAndVisible()
        gliaEnv.uiApplication.windows = { [window] }
        let originalSnackBar = DependencyContainer.current.widgets.snackBar
        defer { DependencyContainer.current.widgets.snackBar = originalSnackBar }
        DependencyContainer.current.widgets.snackBar = .mock

        let sdk = Glia(environment: gliaEnv)
        try await sdk.configure(with: .mock(), theme: .mock())

        try? await sdk.authentication(with: .allowedDuringEngagement)
            .authenticate(with: "IdToken", accessToken: nil)

        XCTAssertNil(sdk.rootCoordinator, file: file, line: line)

        currentEngagement.value = .mock()
        sdk.interactor?.state = .engaged(.mock())

        await waitUntil(file: file, line: line) {
            sdk.rootCoordinator?.gliaViewController != nil
        }
    }
}
