import XCTest

@testable import GliaWidgets

extension GliaTests {
    func testStartEngagementNoLongerThrowsErrorWhenEngagementAlreadyExists() async throws {
        var sdkEnv = Glia.Environment.failing
        sdkEnv.coreSDKConfigurator.configureWithInteractor = { _ in }
        sdkEnv.coreSdk.localeProvider = .mock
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
        sdkEnv.coreSdk.createLogger = { _ in logger }
        sdkEnv.coreSdk.secureConversations.getUnreadMessageCount = { 0 }
        sdkEnv.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }
        sdkEnv.conditionalCompilation.isDebug = { true }
        sdkEnv.coreSDKConfigurator.configureWithConfiguration = { _ in }
        let window = UIWindow(frame: .zero)
        window.makeKeyAndVisible()
        sdkEnv.uiApplication.windows = { [window] }
        let sdk = Glia(environment: sdkEnv)
        sdk.queuesMonitor = .mock()
        sdk.rootCoordinator = rootCoordinator
        try await sdk.configure(
            with: .mock(),
            theme: .mock()
        )
        let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")

        XCTAssertNoThrow(try engagementLauncher.startChat())
    }

    func testStartEngagementShowsSnackBarDuringActiveCallVisualizerEngagement() async throws {
        enum Call {
            case presentSnackBar
        }
        var calls: [Call] = []
        var snackBarMessage: String?
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.prefixedClosure = { _ in logger }
        logger.infoClosure = { _, _, _, _ in }
        var gliaEnv = Glia.Environment.failing
        gliaEnv.conditionalCompilation.isDebug = { false }
        gliaEnv.coreSdk.createLogger = { _ in logger }
        gliaEnv.coreSdk.localeProvider.getRemoteString = { _ in nil }
        gliaEnv.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }
        let sdk = Glia(environment: gliaEnv)
        sdk.queuesMonitor = .mock()
        sdk.environment.conditionalCompilation.isDebug = { true }
        sdk.environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        sdk.environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        let window = UIWindow(frame: .zero)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        sdk.environment.uiApplication.windows = { [window] }
        var snackBar: SnackBar = .mock
        snackBar.present = { message, _, _, _, _, _, _ in
            snackBarMessage = message
            calls.append(.presentSnackBar)
        }
        DependencyContainer.current.widgets.snackBar = snackBar

        try await sdk.configure(
            with: .mock(),
            theme: .mock()
        )
        let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueID")
        sdk.environment.coreSdk.getCurrentEngagement = { .mock(source: .callVisualizer) }
 
        try engagementLauncher.startChat()

        XCTAssertEqual(calls, [.presentSnackBar])
        XCTAssertEqual(snackBarMessage, Localization.EntryWidget.CallVisualizer.description)
    }

    func testStartEngagementWithNoQueueIds() async throws {
        var environment = Glia.Environment.failing
        var logger = CoreSdkClient.Logger.failing
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        environment.coreSdk.createLogger = { _ in logger }
        environment.conditionalCompilation.isDebug = { false }
        environment.createRootCoordinator = { _, _, _, _, _, _, _ in
                .mock(environment: .engagementCoordEnvironmentWithKeyWindow)
        }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        environment.coreSdk.localeProvider.getRemoteString = { _ in nil }
        environment.coreSdk.getCurrentEngagement = { nil }
        environment.coreSdk.secureConversations.getUnreadMessageCount = { 0 }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }
        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        try await sdk.configure(
            with: .mock(),
            theme: .mock()
        )
        let engagementLauncher = try sdk.getEngagementLauncher()

        XCTAssertNoThrow(
            try engagementLauncher.startChat()
        )
    }

    func testCompanyNameIsReceivedFromTheme() async throws {
        var environment = Glia.Environment.failing
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        environment.coreSdk.createLogger = { _ in logger }
        environment.print = .mock

        environment.coreSdk.createLogger = { _ in logger }
        environment.conditionalCompilation.isDebug = { true }
        var resultingViewFactory: ViewFactory?

        environment.createRootCoordinator = { _, viewFactory, _, _, _, _, _ in
            resultingViewFactory = viewFactory

            return .mock(
                interactor: .mock(environment: .failing),
                viewFactory: viewFactory,
                sceneProvider: nil,
                engagementLaunching: .direct(kind: .none),
                features: [],
                environment: .engagementCoordEnvironmentWithKeyWindow
            )
        }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSdk.localeProvider.getRemoteString = { _ in nil }
        environment.coreSdk.secureConversations.getUnreadMessageCount = { 0 }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }

        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        let theme = Theme()
        theme.call.connect.queue.firstText = "Glia 1"
        theme.chat.connect.queue.firstText = "Glia 2"

        try await sdk.configure(
            with: .mock(),
            theme: theme
        )
        do {
            let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
            try engagementLauncher.startChat()
        } catch {
            XCTFail("startEngagement unexpectedly failed with error \(error), but should succeed instead.")
        }

        let configuredSdkTheme = resultingViewFactory?.theme
        XCTAssertEqual(configuredSdkTheme?.call.connect.queue.firstText, "Glia 1")
        XCTAssertEqual(configuredSdkTheme?.chat.connect.queue.firstText, "Glia 2")
    }

    func testCompanyNameIsReceivedFromRemoteStrings() async throws {
        var environment = Glia.Environment.failing
        var resultingViewFactory: ViewFactory?

        environment.createRootCoordinator = { _, viewFactory, _, _, _, _, _ in
            resultingViewFactory = viewFactory

            return .mock(
                interactor: .mock(environment: .failing),
                viewFactory: viewFactory,
                sceneProvider: nil,
                engagementLaunching: .direct(kind: .none),
                features: [],
                environment: .engagementCoordEnvironmentWithKeyWindow
            )
        }
        environment.conditionalCompilation.isDebug = { true }
        environment.coreSdk.localeProvider.getRemoteString = { _ in "Glia" }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSdk.getCurrentEngagement = { nil }
        environment.coreSdk.secureConversations.getUnreadMessageCount = { 0 }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }

        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        environment.coreSdk.createLogger = { _ in logger }

        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        // Even if theme is set, the remote string takes priority.
        let theme = Theme()
        theme.call.connect.queue.firstText = "Glia 1"
        theme.chat.connect.queue.firstText = "Glia 2"

        try await sdk.configure(
            with: .mock(),
            theme: .mock()
        )
        // The launch is deferred until the pending status is resolved.
        await sdk.pendingInteraction?.pendingStatusTask?.value
        do {
            let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
            try engagementLauncher.startChat()
        } catch {
            XCTFail("startEngagement unexpectedly failed with error \(error), but should succeed instead.")
        }

        let configuredSdkTheme = resultingViewFactory?.theme
        XCTAssertEqual(configuredSdkTheme?.call.connect.queue.firstText, "Glia")
        XCTAssertEqual(configuredSdkTheme?.chat.connect.queue.firstText, "Glia")
    }

    func testCompanyNameIsReceivedFromConfiguration() async throws {
        var environment = Glia.Environment.failing
        environment.coreSdk.createLogger = { _ in .failing }
        environment.conditionalCompilation.isDebug = { true }
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        environment.coreSdk.createLogger = { _ in logger }

        var resultingViewFactory: ViewFactory?

        environment.createRootCoordinator = { _, viewFactory, _, _, _, _, _ in
            resultingViewFactory = viewFactory

            return .mock(
                interactor: .mock(environment: .failing),
                viewFactory: viewFactory,
                sceneProvider: nil,
                engagementLaunching: .direct(kind: .none),
                features: [],
                environment: .engagementCoordEnvironmentWithKeyWindow
            )
        }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSdk.localeProvider.getRemoteString = { _ in nil }
        environment.coreSdk.secureConversations.getUnreadMessageCount = { 0 }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }

        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        try await sdk.configure(
            with: .mock(companyName: "Glia"),
            theme: .mock()
        )
        do {
            let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
            try engagementLauncher.startChat()
        } catch {
            XCTFail("startEngagement unexpectedly failed with error \(error), but should succeed instead.")
        }

        let configuredSdkTheme = resultingViewFactory?.theme
        XCTAssertEqual(configuredSdkTheme?.call.connect.queue.firstText, "Glia")
        XCTAssertEqual(configuredSdkTheme?.chat.connect.queue.firstText, "Glia")
    }

    func testCompanyNameIsReceivedFromLocalStrings() async throws {
        var environment = Glia.Environment.failing
        environment.coreSdk.createLogger = { _ in .failing }
        environment.conditionalCompilation.isDebug = { true }
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        environment.coreSdk.createLogger = { _ in logger }
        environment.print = .mock
        var resultingViewFactory: ViewFactory?

        environment.createRootCoordinator = { _, viewFactory, _, _, _, _, _ in
            resultingViewFactory = viewFactory

            return .mock(
                interactor: .mock(environment: .failing),
                viewFactory: viewFactory,
                sceneProvider: nil,
                engagementLaunching: .direct(kind: .none),
                features: [],
                environment: .engagementCoordEnvironmentWithKeyWindow
            )
        }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSdk.localeProvider.getRemoteString = { _ in nil }
        environment.coreSdk.secureConversations.getUnreadMessageCount = { 0 }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }

        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        try await sdk.configure(
            with: .mock(),
            theme: .mock()
        )
        do {
            let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
            try engagementLauncher.startChat()
        } catch {
            XCTFail("startEngagement unexpectedly failed with error \(error), but should succeed instead.")
        }

        let configuredSdkTheme = resultingViewFactory?.theme
        XCTAssertEqual(configuredSdkTheme?.call.connect.queue.firstText, "")
        XCTAssertEqual(configuredSdkTheme?.chat.connect.queue.firstText, "")
    }

    func testCompanyNameIsReceivedFromThemeIfCustomLocalesIsEmpty() async throws {
        var environment = Glia.Environment.failing
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        environment.coreSdk.createLogger = { _ in logger }
        environment.print = .mock
        environment.conditionalCompilation.isDebug = { true }

        var resultingViewFactory: ViewFactory?

        environment.createRootCoordinator = { _, viewFactory, _, _, _, _, _ in
            resultingViewFactory = viewFactory

            return .mock(
                interactor: .mock(environment: .failing),
                viewFactory: viewFactory,
                sceneProvider: nil,
                engagementLaunching: .direct(kind: .none),
                features: [],
                environment: .engagementCoordEnvironmentWithKeyWindow
            )
        }

        environment.coreSdk.localeProvider.getRemoteString = { _ in "" }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSdk.getCurrentEngagement = { nil }
        environment.coreSdk.secureConversations.getUnreadMessageCount = { 0 }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }

        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        let theme = Theme()
        theme.call.connect.queue.firstText = "Glia 1"
        theme.chat.connect.queue.firstText = "Glia 2"

        try await sdk.configure(
            with: .mock(),
            theme: theme
        )
        do {
            let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
            try engagementLauncher.startChat()
        } catch {
            XCTFail("startEngagement unexpectedly failed with error \(error), but should succeed instead.")
        }

        let configuredSdkTheme = resultingViewFactory?.theme
        XCTAssertEqual(configuredSdkTheme?.call.connect.queue.firstText, "Glia 1")
        XCTAssertEqual(configuredSdkTheme?.chat.connect.queue.firstText, "Glia 2")
    }

    func testCompanyNameIsReceivedFromLocalFallbackIfCustomLocalesIsEmpty() async throws {
        var environment = Glia.Environment.failing
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        environment.coreSdk.createLogger = { _ in logger }
        environment.print = .mock
        environment.conditionalCompilation.isDebug = { true }

        var resultingViewFactory: ViewFactory?

        environment.createRootCoordinator = { _, viewFactory, _, _, _, _, _ in
            resultingViewFactory = viewFactory

            return .mock(
                interactor: .mock(environment: .failing),
                viewFactory: viewFactory,
                sceneProvider: nil,
                engagementLaunching: .direct(kind: .none),
                features: [],
                environment: .engagementCoordEnvironmentWithKeyWindow
            )
        }

        environment.coreSdk.localeProvider.getRemoteString = { _ in "" }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        environment.coreSdk.getCurrentEngagement = { nil }
        environment.coreSdk.secureConversations.getUnreadMessageCount = { 0 }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }

        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        try await sdk.configure(
            with: .mock(),
            theme: .mock()
        )
        let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
        try engagementLauncher.startChat()

        let configuredSdkTheme = resultingViewFactory?.theme
        let localFallbackCompanyName = ""
        XCTAssertEqual(configuredSdkTheme?.call.connect.queue.firstText, localFallbackCompanyName)
        XCTAssertEqual(configuredSdkTheme?.chat.connect.queue.firstText, localFallbackCompanyName)
    }

    func testStartEngagementChangesEngagementKindIfPendingSecureConversationExists() async throws {
        var environment = Glia.Environment.failing
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        environment.coreSdk.createLogger = { _ in logger }
        environment.print = .mock
        environment.conditionalCompilation.isDebug = { true }

        let engagementKind = EngagementKind.chat
        var engagementLaunching: EngagementCoordinator.EngagementLaunching = .direct(kind: engagementKind)

        environment.createRootCoordinator = { _, _, _, launching, _, _, _ in
            engagementLaunching = launching
            return .mock(environment: .engagementCoordEnvironmentWithKeyWindow)
        }

        environment.coreSdk.localeProvider.getRemoteString = { _ in "" }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        let uuIdGen = UUID.incrementing
        environment.coreSdk.getCurrentEngagement = { nil }
        environment.coreSdk.secureConversations.unreadMessageCountStream = {
            AsyncThrowingStream { continuation in
                continuation.yield(0)
                continuation.finish()
            }
        }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = {
            AsyncThrowingStream { continuation in
                continuation.yield(true)
                continuation.finish()
            }
        }
        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        try await sdk.configure(
            with: .mock(),
            theme: .mock()
        )
        await sdk.pendingInteraction?.pendingStatusTask?.value
        await sdk.pendingInteraction?.unreadMessageCountTask?.value
        let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
        try engagementLauncher.startChat()

        XCTAssertEqual(engagementLaunching.currentKind, .messaging(.chatTranscript))
        XCTAssertEqual(engagementLaunching.initialKind, engagementKind)
    }

    func testStartEngagementDoesNotChangeEngagementKindIfNoPendingSecureConversationExists() async throws {
        var environment = Glia.Environment.failing
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        environment.coreSdk.createLogger = { _ in logger }
        environment.print = .mock
        environment.conditionalCompilation.isDebug = { true }

        let engagementKind = EngagementKind.chat
        var engagementLaunching: EngagementCoordinator.EngagementLaunching = .direct(kind: engagementKind)

        environment.createRootCoordinator = { _, _, _, launching, _, _, _ in
            engagementLaunching = launching
            return .mock(environment: .engagementCoordEnvironmentWithKeyWindow)
        }

        environment.coreSdk.localeProvider.getRemoteString = { _ in "" }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        environment.coreSdk.getCurrentEngagement = { nil }
        environment.coreSdk.secureConversations.getUnreadMessageCount = { 0 }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }

        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        try await sdk.configure(
            with: .mock(),
            theme: .mock()
        )
        let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
        try engagementLauncher.startChat()

        XCTAssertEqual(engagementLaunching.currentKind, engagementKind)
    }

    func testStartEngagementWithMessagingIfPendingSecureConversationExists() async throws {
        var environment = Glia.Environment.failing
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        environment.coreSdk.createLogger = { _ in logger }
        environment.print = .mock
        environment.conditionalCompilation.isDebug = { true }
        environment.isAuthenticated = { true }

        let engagementKind = EngagementKind.messaging(.welcome)
        var engagementLaunching: EngagementCoordinator.EngagementLaunching = .direct(kind: engagementKind)

        environment.createRootCoordinator = { _, _, _, launching, _, _, _ in
            engagementLaunching = launching
            return .mock(environment: .engagementCoordEnvironmentWithKeyWindow)
        }

        environment.coreSdk.localeProvider.getRemoteString = { _ in "" }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        let uuIdGen = UUID.incrementing
        environment.coreSdk.getCurrentEngagement = { nil }
        environment.coreSdk.secureConversations.unreadMessageCountStream = {
            AsyncThrowingStream { continuation in
                continuation.yield(0)
                continuation.finish()
            }
        }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = {
            AsyncThrowingStream { continuation in
                continuation.yield(true)
                continuation.finish()
            }
        }

        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        try await sdk.configure(
            with: .mock(),
            theme: .mock()
        )
        await sdk.pendingInteraction?.pendingStatusTask?.value
        await sdk.pendingInteraction?.unreadMessageCountTask?.value
        let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
        try engagementLauncher.startSecureMessaging()

        XCTAssertEqual(engagementLaunching.currentKind, .messaging(.chatTranscript))
    }

    func testStartEngagementWaitsForLatePendingStatusAndShowsLeaveDialog() async throws {
        let recorder = PendingStatusLaunchRecorder()
        let sdk = try await makeSdkWithUnresolvedPendingStatus(recorder)

        try sdk.getEngagementLauncher(queueId: "queueId").startChat()
        recorder.scheduler.advance(by: .seconds(1))
        XCTAssertTrue(recorder.launchings.isEmpty)

        try XCTUnwrap(recorder.pendingStatus).yield(true)
        try XCTUnwrap(recorder.pendingStatus).finish()
        await sdk.pendingInteraction?.pendingStatusTask?.value
        recorder.scheduler.advance()
        XCTAssertEqual(recorder.launchings, [.indirect(kind: .messaging(.chatTranscript), initialKind: .chat)])

        // Passing the timeout afterwards must not start a second engagement.
        recorder.scheduler.advance(by: .seconds(2))
        XCTAssertEqual(recorder.launchings, [.indirect(kind: .messaging(.chatTranscript), initialKind: .chat)])
    }

    func testStartEngagementLaunchesDirectlyWhenPendingStatusTimesOut() async throws {
        let recorder = PendingStatusLaunchRecorder()
        let sdk = try await makeSdkWithUnresolvedPendingStatus(recorder)

        try sdk.getEngagementLauncher(queueId: "queueId").startChat()
        recorder.scheduler.advance(by: .seconds(1))
        XCTAssertTrue(recorder.launchings.isEmpty)

        recorder.scheduler.advance(by: .seconds(1))
        XCTAssertEqual(recorder.launchings, [.direct(kind: .chat)])

        // A status arriving after the timeout must not start a second engagement.
        try XCTUnwrap(recorder.pendingStatus).yield(true)
        try XCTUnwrap(recorder.pendingStatus).finish()
        await sdk.pendingInteraction?.pendingStatusTask?.value
        recorder.scheduler.advance()
        XCTAssertEqual(recorder.launchings, [.direct(kind: .chat)])
    }

    func testStartEngagementLaunchesDirectlyWhenPendingStatusFails() async throws {
        let recorder = PendingStatusLaunchRecorder()
        let sdk = try await makeSdkWithUnresolvedPendingStatus(recorder)

        try sdk.getEngagementLauncher(queueId: "queueId").startChat()
        XCTAssertTrue(recorder.launchings.isEmpty)

        try XCTUnwrap(recorder.pendingStatus).finish(throwing: GliaError.internalError)
        await sdk.pendingInteraction?.pendingStatusTask?.value
        recorder.scheduler.advance()
        XCTAssertEqual(recorder.launchings, [.direct(kind: .chat)])

        // Passing the timeout afterwards must not start a second engagement.
        recorder.scheduler.advance(by: .seconds(2))
        XCTAssertEqual(recorder.launchings, [.direct(kind: .chat)])
    }

    func testStartEngagementDoesNotWaitWhenPendingStatusAlreadyArrived() async throws {
        let recorder = PendingStatusLaunchRecorder()
        let sdk = try await makeSdkWithUnresolvedPendingStatus(recorder)
        try XCTUnwrap(recorder.pendingStatus).yield(true)
        try XCTUnwrap(recorder.pendingStatus).finish()
        await sdk.pendingInteraction?.pendingStatusTask?.value

        try sdk.getEngagementLauncher(queueId: "queueId").startChat()

        // The scheduler has not advanced, so the launch did not wait for it.
        XCTAssertEqual(recorder.launchings, [.indirect(kind: .messaging(.chatTranscript), initialKind: .chat)])
    }

    func testEngagementParamsDoNotLeakThroughEngagements() async throws {
        var environment = Glia.Environment.failing
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        environment.coreSdk.createLogger = { _ in logger }
        environment.print = .mock
        environment.conditionalCompilation.isDebug = { true }
        environment.gcd.mainQueue.async = { $0() }

        var engagementLaunching: EngagementCoordinator.EngagementLaunching = .direct(kind: .audioCall)

        environment.createRootCoordinator = { _, _, _, launching, _, _, _ in
            engagementLaunching = launching
            return .mock(environment: .engagementCoordEnvironmentWithKeyWindow)
        }

        environment.coreSdk.localeProvider.getRemoteString = { _ in "" }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        environment.coreSdk.secureConversations.getUnreadMessageCount = { 0 }
        environment.coreSdk.secureConversations.unreadMessageCountStream = { AsyncThrowingStream { $0.finish() } }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = { AsyncThrowingStream { $0.finish() } }
        environment.coreSdk.fetchSiteConfigurations = { try .mock() }

        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        let window = UIWindow(frame: .zero)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        sdk.environment.uiApplication.windows = { [window] }
        try await sdk.configure(
            with: .mock(),
            theme: .mock()
        )
        // Mock ongoing Audio engagement
        let engagement = CoreSdkClient.Engagement.mock(media: .init(audio: .twoWay, video: nil))
        sdk.environment.coreSdk.getCurrentEngagement = { engagement }

        let engagementLauncher = try sdk.getEngagementLauncher(queueId: "queueId")
        try engagementLauncher.startChat()
        XCTAssertEqual(engagementLaunching.currentKind, .audioCall)

        // End audio engagement
        sdk.environment.coreSdk.getCurrentEngagement = { nil }
        sdk.interactor?.end(with: .operatorHungUp)

        try engagementLauncher.startChat()

        XCTAssertEqual(engagementLaunching.currentKind, .chat)
    }
}

extension EngagementCoordinator.Environment: Transformable {
    static var engagementCoordEnvironmentWithKeyWindow: Self {
        EngagementCoordinator.Environment.mock().transform {
            $0.uiApplication = .failing.transform {
                $0.windows = { [ .mock() ] }
                $0.preferredContentSizeCategory = { .unspecified }
            }
        }
    }
}

private final class PendingStatusLaunchRecorder {
    var launchings: [EngagementCoordinator.EngagementLaunching] = []
    let scheduler = TestScheduler()
    var pendingStatus: AsyncThrowingStream<Bool, Error>.Continuation?
}

private extension GliaTests {
    /// Configures the SDK with a pending status stream that has not delivered anything yet.
    func makeSdkWithUnresolvedPendingStatus(_ recorder: PendingStatusLaunchRecorder) async throws -> Glia {
        var environment = Glia.Environment.failing
        var logger = CoreSdkClient.Logger.failing
        logger.configureLocalLogLevelClosure = { _ in }
        logger.configureRemoteLogLevelClosure = { _ in }
        logger.infoClosure = { _, _, _, _ in }
        logger.prefixedClosure = { _ in logger }
        environment.coreSdk.createLogger = { _ in logger }
        environment.print = .mock
        environment.conditionalCompilation.isDebug = { true }
        environment.createRootCoordinator = { _, _, _, launching, _, _, _ in
            recorder.launchings.append(launching)
            return .mock(environment: .engagementCoordEnvironmentWithKeyWindow)
        }
        environment.combineScheduler = .init(
            mainScheduler: .init(recorder.scheduler),
            globalScheduler: .init(CoreSdkClient.ImmediateScheduler())
        )
        environment.coreSdk.localeProvider.getRemoteString = { _ in "" }
        environment.coreSDKConfigurator.configureWithInteractor = { _ in }
        environment.coreSDKConfigurator.configureWithConfiguration = { _ in }
        environment.coreSdk.getCurrentEngagement = { nil }
        environment.coreSdk.secureConversations.unreadMessageCountStream = { AsyncThrowingStream { _ in } }
        environment.coreSdk.secureConversations.pendingSecureConversationStatusStream = {
            AsyncThrowingStream { recorder.pendingStatus = $0 }
        }

        let sdk = Glia(environment: environment)
        sdk.queuesMonitor = .mock()
        try await sdk.configure(with: .mock(), theme: .mock())
        return sdk
    }
}
