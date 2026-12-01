import Foundation
import XCTest
@testable import GliaWidgets

final class EngagementCoordinatorTests: XCTestCase {
    var coordinator: EngagementCoordinator!

    override func setUp() {
        coordinator = createCoordinator()
    }

    // Start

    func test_startText() throws {
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.start()

        XCTAssertEqual(coordinator.interactor.state, .none)
        let viewController = coordinator.navigationPresenter.viewControllers.first as? ChatViewController
        XCTAssertNotNil(viewController)
        XCTAssertNotNil(coordinator.gliaViewController)

        XCTAssertEqual(calledEvents.count, 1)
        XCTAssertEqual(calledEvents.first, .started)
    }

    func test_startAudioCall() throws {
        let coordinator = createCoordinator(withKind: .audioCall)
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.start()

        XCTAssertEqual(coordinator.interactor.state, .enqueueing(.audioCall))
        let viewController = coordinator.navigationPresenter.viewControllers.first as? CallViewController
        XCTAssertNotNil(viewController)
        XCTAssertNotNil(coordinator.gliaViewController)

        XCTAssertEqual(calledEvents.count, 1)
        XCTAssertEqual(calledEvents.first, .started)
    }

    func test_startVideoCall() throws {
        let coordinator = createCoordinator(withKind: .videoCall)
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.start()

        XCTAssertEqual(coordinator.interactor.state, .enqueueing(.videoCall))
        let viewController = coordinator.navigationPresenter.viewControllers.first as? CallViewController
        XCTAssertNotNil(viewController)
        XCTAssertNotNil(coordinator.gliaViewController)

        XCTAssertEqual(calledEvents.count, 1)
        XCTAssertEqual(calledEvents.first, .started)
    }

    func test_startMessagingWelcome() throws {
        let coordinator = createCoordinator(withKind: .messaging(.welcome))
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.start()

        XCTAssertEqual(coordinator.interactor.state, .none)
        let viewController = coordinator.navigationPresenter.viewControllers.first as? SecureConversations.WelcomeViewController
        XCTAssertNotNil(viewController)
        XCTAssertNotNil(coordinator.gliaViewController)

        XCTAssertEqual(calledEvents.count, 1)
        XCTAssertEqual(calledEvents.first, .started)
    }

    func test_startMessagingChatTranscript() throws {
        let coordinator = createCoordinator(withKind: .messaging(.chatTranscript))
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.start()

        XCTAssertEqual(coordinator.interactor.state, .none)
        let viewController = coordinator.navigationPresenter.viewControllers.first as? ChatViewController
        XCTAssertNotNil(viewController)
        XCTAssertNotNil(coordinator.gliaViewController)

        XCTAssertEqual(calledEvents.count, 1)
        XCTAssertEqual(calledEvents.first, .started)
    }

    // End

    func test_endChatWithSurvey() throws {
        let survey: CoreSdkClient.Survey = try .mock()
        let engagement: CoreSdkClient.Engagement = .mock(
            fetchSurvey: { _, completion in completion(.success(survey)) },
            actionOnEnd: .showSurvey
        )
        coordinator.interactor.environment.coreSdk.getCurrentEngagement = { engagement }
        coordinator.interactor.onEngagementChanged(engagement)
        coordinator.interactor.end(with: .operatorHungUp)
        coordinator.interactor.onEngagementChanged(nil)
        coordinator.end(surveyPresentation: .presentSurvey)

        let surveyViewController = coordinator.gliaPresenter.topMostViewController as? Survey.ViewController
        XCTAssertNotNil(surveyViewController)
    }

    @MainActor
    func test_failedSurveySubmitPresentsNoAlert() async throws {
        var submitCount = 0
        var alertLogMessages: [String] = []
        var alertLog = CoreSdkClient.Logger.mock
        alertLog.prefixedClosure = { _ in alertLog }
        alertLog.infoClosure = { message, _, _, _ in alertLogMessages.append("\(message)") }
        var warningLogMessages: [String] = []
        var coordinatorLog = CoreSdkClient.Logger.mock
        coordinatorLog.prefixedClosure = { _ in coordinatorLog }
        coordinatorLog.warningClosure = { message, _, _, _ in warningLogMessages.append("\(message)") }
        coordinator = createCoordinator(
            with: .direct(kind: .chat),
            environment: .mock(
                submitSurveyAnswer: { _, _, _ in
                    submitCount += 1
                    throw CoreSdkClient.GliaCoreError(reason: "Submit failed")
                },
                log: coordinatorLog,
                alertManager: .mock(environment: .mock(log: alertLog))
            )
        )
        let survey: CoreSdkClient.Survey = try .mock()
        let engagement: CoreSdkClient.Engagement = .mock(
            fetchSurvey: { _, completion in completion(.success(survey)) },
            actionOnEnd: .showSurvey
        )
        coordinator.interactor.environment.coreSdk.getCurrentEngagement = { engagement }
        coordinator.interactor.onEngagementChanged(engagement)
        coordinator.interactor.end(with: .operatorHungUp)
        coordinator.interactor.onEngagementChanged(nil)
        coordinator.end(surveyPresentation: .presentSurvey)
        let surveyViewController = try XCTUnwrap(coordinator.gliaPresenter.topMostViewController as? Survey.ViewController)

        await surveyViewController.props.submit(surveyViewController.props)
        await waitUntil { !warningLogMessages.isEmpty }

        XCTAssertEqual(submitCount, 1)
        XCTAssertEqual(alertLogMessages, [])
        XCTAssertEqual(warningLogMessages, ["Submitting survey answers failed: Submit failed"])
    }

    func test_endChatWithoutSurvey() throws {
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        let survey: CoreSdkClient.Survey = try .mock()
        coordinator.start()

        let engagement: CoreSdkClient.Engagement = .mock(fetchSurvey: { _, completion in completion(.success(survey)) })
        coordinator.interactor.setCurrentEngagement(engagement)
        coordinator.interactor.state = .ended(.byVisitor)
        coordinator.end(surveyPresentation: .doNotPresentSurvey)

        XCTAssertEqual(coordinator.navigationPresenter.viewControllers.count, 0)
        XCTAssertEqual(coordinator.engagementLaunching.currentKind, .none)
        XCTAssertTrue(calledEvents.contains(.ended))
    }

    // Chat coordinator delegate events

    func test_chatCoordinatorBackOnInteractorStateNone() {
        coordinator.start()

        XCTAssertNotEqual(coordinator.coordinators.count, 0)

        let chatCoordinator = coordinator.coordinators.last as? ChatCoordinator

        chatCoordinator?.delegate?(.back)
        let flowCoordinator = coordinator.coordinators.last

        XCTAssertNil(flowCoordinator)
    }

    func test_chatCoordinatorBackOnInteractorStateAny() {
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.start()

        coordinator.interactor.state = .enqueueing(.chat)

        let chatCoordinator = coordinator.coordinators.last as? ChatCoordinator
        chatCoordinator?.delegate?(.back)

        XCTAssertEqual(calledEvents.last, .minimized)
    }

    func test_chatCoordinatorBackCall() {
        coordinator = createCoordinator(withKind: .audioCall)

        var calledEvents: [EngagementCoordinator.DelegateEvent] = []
        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.start()

        let chatCoordinator = coordinator.coordinators.last as? ChatCoordinator
        chatCoordinator?.delegate?(.back)

        XCTAssertNotNil(coordinator.navigationPresenter.viewControllers.first as? EngagementViewController)
    }

    func test_chatCoordinatorBackCallFromChat() throws {
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.start()

        let chatCoordinator = coordinator.coordinators.last as? ChatCoordinator

        let mediaUpgradeOffer = try XCTUnwrap(
            CoreSdkClient.MediaUpgradeOffer(
                type: .audio,
                direction: .twoWay
            )
        )
        chatCoordinator?.delegate?(
            .mediaUpgradeAccepted(
                offer: mediaUpgradeOffer,
                answer: { _, success in success?(true, nil) }
            )
        )
        chatCoordinator?.delegate?(.back)

        XCTAssertEqual(calledEvents.last, .minimized)
    }

    func test_chatCoordinatorEngaged() throws {
        coordinator.start()

        let chatCoordinator = coordinator.coordinators.last as? ChatCoordinator
        chatCoordinator?.delegate?(.engaged(operatorImageUrl: URL.mock.absoluteString))

        switch try XCTUnwrap(coordinator.gliaViewController).bubbleKind {
        case .userImage(let url):
            XCTAssertEqual(url, URL.mock.absoluteString)
        default: XCTFail("Unexpected case")
        }
    }

    func test_chatCoordinatorSecureTranscriptUpgradedToLiveChat() throws {
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.start()

        let chatCoordinator = coordinator.coordinators.last as? ChatCoordinator
        chatCoordinator?.delegate?(.finished)

        let flowCoordinator = coordinator.coordinators.last

        XCTAssertNil(flowCoordinator)
    }

    func test_closeCoordinatorWithoutHavingEngagement() throws {
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.start()

        let chatCoordinator = coordinator.coordinators.last as? ChatCoordinator
        chatCoordinator?.delegate?(.finished)

        XCTAssertEqual(calledEvents.last, .closed)
    }

    func test_startingCallCoordinatorShouldChangeInteractorStateToEnguqed() throws {
        let coordinator = createCoordinator(withKind: .audioCall)
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.start()

        XCTAssertEqual(coordinator.interactor.state, .enqueueing(.audioCall))

        XCTAssertEqual(calledEvents.count, 1)
        XCTAssertEqual(calledEvents.first, .started)
    }

    func test_startingCallCoordinatorShoulNotChangeInteractorStateIfAlreadyEngagedAndRestoring() throws {
        let engagementRestorationState: () -> (EngagementRestorationState) = {
            .restoring
        }
        let coordinator = createCoordinator(withKind: .audioCall, engagementRestorationState: engagementRestorationState)
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []

        coordinator.delegate = { event in
            calledEvents.append(event)
        }

        coordinator.interactor.state = .engaged(nil)

        coordinator.start()

        XCTAssertEqual(coordinator.interactor.state, .engaged(nil))

        XCTAssertEqual(calledEvents.count, 1)
        XCTAssertEqual(calledEvents.first, .started)
    }

    // End

    func test_endCallsDismissalCompletionWhenGliaViewControllerIsMissing() {
        XCTAssertNil(coordinator.gliaViewController)
        var dismissalCompletionCallCount = 0

        coordinator.end(surveyPresentation: .doNotPresentSurvey) {
            dismissalCompletionCallCount += 1
        }

        XCTAssertEqual(dismissalCompletionCallCount, 1)
    }

    func test_endCallsDismissalCompletionAfterDismissingGliaViewController() {
        var calledEvents: [EngagementCoordinator.DelegateEvent] = []
        coordinator.delegate = { calledEvents.append($0) }
        coordinator.start()
        var dismissalCompletionCallCount = 0

        coordinator.end(surveyPresentation: .doNotPresentSurvey) {
            dismissalCompletionCallCount += 1
        }

        XCTAssertEqual(dismissalCompletionCallCount, 1)
        XCTAssertEqual(calledEvents.last, .closed)
    }
}

extension EngagementCoordinatorTests {
    func createCoordinator(
        withKind engagementKind: EngagementKind = .chat,
        engagementRestorationState: @escaping () -> (EngagementRestorationState) = { .none }
    ) -> EngagementCoordinator {
        return createCoordinator(with: .direct(kind: engagementKind), engagementRestorationState: engagementRestorationState)
    }

    func createCoordinator(
        with engagementLaunching: EngagementCoordinator.EngagementLaunching,
        engagementRestorationState: @escaping () -> (EngagementRestorationState) = { .none },
        environment: EngagementCoordinator.Environment = .mock()
    ) -> EngagementCoordinator {
        var env = environment
        env.dismissManager.dismissViewControllerAnimateWithCompletion = { _, _, completion in
            completion?()
        }
        let window = UIWindow(frame: .zero)
        window.rootViewController = .init()
        window.makeKeyAndVisible()
        env.uiApplication.windows = { [window] }
        return EngagementCoordinator(
            interactor: .mock(),
            viewFactory: .mock(),
            sceneProvider: MockedSceneProvider(),
            engagementLaunching: engagementLaunching,
            features: [],
            engagementRestorationState: engagementRestorationState,
            environment: env
        )
    }
}
