import Foundation
import XCTest
@testable import GliaWidgets

final class CallVisualizerCoordinatorTests: XCTestCase {
    var coordinator: CallVisualizer.Coordinator!
    var viewController = UIViewController()

    override func setUp() {
        coordinator = .init(environment: .mock)
    }

    @MainActor
    func testVisitorCodeCanCloseWhileRequestIsPending() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = scene.windows.first
        let oldRootViewController = window?.rootViewController
        window?.rootViewController = viewController
        defer { window?.rootViewController = oldRootViewController }
        let requestStarted = expectation(description: "Visitor code request started")
        var resumeRequest: CheckedContinuation<Void, Never>?
        coordinator.environment.requestVisitorCode = {
            await withCheckedContinuation { continuation in
                resumeRequest = continuation
                requestStarted.fulfill()
            }
            return try .mock()
        }
        let presentation = Task { @MainActor in
            await coordinator.showVisitorCodeViewController(by: .alert(.init(viewController)))
        }
        await fulfillment(of: [requestStarted], timeout: 1)

        coordinator.closeVisitorCode(event: .closeRequested)
        XCTAssertNil(coordinator.visitorCodeCoordinator)

        resumeRequest?.resume()
        await presentation.value
        XCTAssertNil(
            coordinator.visitorCodeCoordinator,
            "Completing the request must not restore the closed coordinator"
        )
    }

    @MainActor
    func test_showVisitorCodeViewController() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = scene.windows.first
        let oldRootViewController = window?.rootViewController
        window?.rootViewController = viewController
        defer { window?.rootViewController = oldRootViewController }

        await coordinator.showVisitorCodeViewController(by: .alert(.init(viewController)))

        XCTAssertTrue(viewController.presentedViewController is CallVisualizer.VisitorCodeViewController)
    }

    @MainActor
    func test_embeddedVisitorCodeIsKeptAfterEngagementIsAcceptedAndReleasedWhenReplaced() async {
        final class CapturedByIntegrator {}
        var captured: CapturedByIntegrator? = CapturedByIntegrator()
        weak var weakCaptured = captured
        let container = UIView()
        await coordinator.showVisitorCodeViewController(
            by: .embedded(.init(container), onEngagementAccepted: { [captured] in _ = captured })
        )
        captured = nil
        weak var weakVisitorCodeCoordinator = coordinator.visitorCodeCoordinator
        XCTAssertNotNil(weakVisitorCodeCoordinator)
        XCTAssertNotNil(weakCaptured)

        coordinator.closeVisitorCode()
        XCTAssertNotNil(weakVisitorCodeCoordinator, "The embedded view still needs its coordinator to refresh the code")

        await coordinator.showVisitorCodeViewController(
            by: .embedded(.init(container), onEngagementAccepted: {})
        )

        await waitUntil { weakVisitorCodeCoordinator == nil && weakCaptured == nil }
        XCTAssertNil(weakVisitorCodeCoordinator)
        XCTAssertNil(weakCaptured)
    }

    @MainActor
    func test_visitorCodeAlertIsReleasedAfterCloseButtonIsTapped() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = scene.windows.first
        let oldRootViewController = window?.rootViewController
        window?.rootViewController = viewController
        defer { window?.rootViewController = oldRootViewController }
        await coordinator.showVisitorCodeViewController(by: .alert(.init(viewController)))
        weak var weakVisitorCodeCoordinator = coordinator.visitorCodeCoordinator
        XCTAssertNotNil(weakVisitorCodeCoordinator)

        weakVisitorCodeCoordinator?.viewModel?.delegate(.closeButtonTap)

        await waitUntil { weakVisitorCodeCoordinator == nil }
        XCTAssertNil(weakVisitorCodeCoordinator)
    }

    @MainActor
    func test_embeddedVisitorCodeNotifiesAboutAcceptanceOncePerEmbedding() async {
        let container = UIView()
        var acceptedCount = 0
        await coordinator.showVisitorCodeViewController(
            by: .embedded(.init(container), onEngagementAccepted: { acceptedCount += 1 })
        )
        var completedCount = 0

        coordinator.closeVisitorCode { completedCount += 1 }
        coordinator.closeVisitorCode { completedCount += 1 }

        await waitUntil { completedCount == 2 }
        XCTAssertEqual(acceptedCount, 1)
        XCTAssertEqual(completedCount, 2)
    }

    @MainActor
    func test_embeddedVisitorCodeIsReleasedWithoutNotifyingWhenContainerIsGone() async {
        var container: UIView? = UIView()
        var acceptedCount = 0
        if let container {
            await coordinator.showVisitorCodeViewController(
                by: .embedded(.init(container), onEngagementAccepted: { acceptedCount += 1 })
            )
        }
        weak var weakVisitorCodeCoordinator = coordinator.visitorCodeCoordinator
        container = nil
        var isCompleted = false

        coordinator.closeVisitorCode { isCompleted = true }

        await waitUntil { weakVisitorCodeCoordinator == nil }
        XCTAssertNil(weakVisitorCodeCoordinator)
        XCTAssertEqual(acceptedCount, 0)
        XCTAssertTrue(isCompleted)
    }

    @MainActor
    func test_embeddedVisitorCodeDoesNotRetainContainerView() async {
        var container: UIView? = UIView()
        weak var weakContainer = container
        if let container {
            await coordinator.showVisitorCodeViewController(
                by: .embedded(.init(container), onEngagementAccepted: {})
            )
        }
        XCTAssertNotNil(coordinator.visitorCodeCoordinator)

        container = nil

        await waitUntil { weakContainer == nil }
        XCTAssertNil(weakContainer)
    }

    @MainActor
    func test_visitorCodeAlertDoesNotRetainPresentingViewController() async {
        var presentingViewController: UIViewController? = UIViewController()
        weak var weakPresentingViewController = presentingViewController
        if let presentingViewController {
            await coordinator.showVisitorCodeViewController(by: .alert(.init(presentingViewController)))
        }
        XCTAssertNotNil(coordinator.visitorCodeCoordinator)

        presentingViewController = nil

        await waitUntil { weakPresentingViewController == nil }
        XCTAssertNil(weakPresentingViewController)
    }

    @MainActor
    func test_declineEngagementEndsCoordinatorWhenEndingEngagementFails() async {
        var interactorEnv = Interactor.Environment.mock
        interactorEnv.coreSdk.endEngagement = {
            throw CoreSdkClient.GliaCoreError.mock()
        }
        let interactor = Interactor.mock(environment: interactorEnv)
        let presentingViewController = UIViewController()
        var environment = CallVisualizer.Coordinator.Environment.mock
        environment.interactorPublisher = .mock(interactor)
        environment.presenter = .init(presenter: { presentingViewController })
        coordinator = .init(environment: environment)
        coordinator.showVideoCallViewController()
        XCTAssertFalse(presentingViewController.view.subviews.isEmpty)

        await coordinator.declineEngagement()

        XCTAssertTrue(presentingViewController.view.subviews.isEmpty)
    }

    func test_handleAcceptedUpgrade() {
        var calledEvents: [CallVisualizer.Coordinator.DelegateEvent] = []
        coordinator.environment.eventHandler = { calledEvents.append($0) }
        coordinator.handleAcceptedUpgrade()

        XCTAssertTrue(calledEvents.contains(.maximized))
    }

    func test_handleEngagementRequestAccepted() async throws {
        let site = CoreSdkClient.Site(
            id: .mock, defaultOperatorPicture: nil,
            alwaysUseDefaultOperatorPicture: false,
            allowedFileContentTypes: [],
            allowedFileSenders: try .mock(),
            maskingRegularExpressions: [],
            visitorAppDefaultLocale: "",
            mobileConfirmDialogEnabled: false,
            mobileObservationIndicationEnabled: true,
            mobileObservationVideoFps: try videoFps(),
            mobileObservationEnabled: true,
            readOnlySettings: nil,
            accountId: nil
        )

        coordinator.environment.fetchSiteConfigurations = { site }

        var answers: [Bool] = []
        let answer = Command<Bool> { boolean in
            answers.append(boolean)
        }

        let request = CoreSdkClient.Request(id: "123", outcome: .accepted, platform: nil)
        await coordinator.handleEngagementRequest(request: request, answer: answer)
        XCTAssertEqual(answers, [true])
    }

    @MainActor
    func test_handleEngagementRequestAcceptedMobileConfirmDialogEnabled() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = scene.windows.first
        let oldRootViewController = window?.rootViewController
        window?.rootViewController = viewController
        defer { window?.rootViewController = oldRootViewController }

        let presenter = CallVisualizer.Presenter(presenter: { self.viewController })
        coordinator.environment.presenter = presenter

        let site = CoreSdkClient.Site(
            id: .mock, defaultOperatorPicture: nil,
            alwaysUseDefaultOperatorPicture: false,
            allowedFileContentTypes: [],
            allowedFileSenders: try .mock(),
            maskingRegularExpressions: [],
            visitorAppDefaultLocale: "",
            mobileConfirmDialogEnabled: true,
            mobileObservationIndicationEnabled: true,
            mobileObservationVideoFps: try videoFps(),
            mobileObservationEnabled: true,
            readOnlySettings: nil,
            accountId: nil
        )

        coordinator.environment.fetchSiteConfigurations = { site }

        let answer = Command<Bool> { _ in }
        let request = CoreSdkClient.Request(id: "123", outcome: .accepted, platform: nil)
        await coordinator.handleEngagementRequest(request: request, answer: answer)

        XCTAssertTrue(coordinator.environment.presenter.getInstance()?.presentedViewController is AlertViewController)
    }

    @MainActor
    func test_handleEngagementRequestTimeOutDismissedConfirmationDialog() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = scene.windows.first
        let oldRootViewController = window?.rootViewController
        window?.rootViewController = viewController
        defer { window?.rootViewController = oldRootViewController }

        let presenter = CallVisualizer.Presenter(presenter: { self.viewController })
        coordinator.environment.presenter = presenter

        let site = CoreSdkClient.Site(
            id: .mock, defaultOperatorPicture: nil,
            alwaysUseDefaultOperatorPicture: false,
            allowedFileContentTypes: [],
            allowedFileSenders: try .mock(),
            maskingRegularExpressions: [],
            visitorAppDefaultLocale: "",
            mobileConfirmDialogEnabled: true,
            mobileObservationIndicationEnabled: true,
            mobileObservationVideoFps: try videoFps(),
            mobileObservationEnabled: true,
            readOnlySettings: nil,
            accountId: nil
        )

        coordinator.environment.fetchSiteConfigurations = { site }

        let answer = Command<Bool> { _ in }
        let request = CoreSdkClient.Request(id: "123", outcome: .timedOut, platform: nil)
        await coordinator.handleEngagementRequest(request: request, answer: answer)

        XCTAssertFalse(coordinator.environment.presenter.getInstance()?.presentedViewController is AlertViewController)
    }

    func test_showSnackBarIfNeeded() async throws {
        let site = CoreSdkClient.Site(
            id: .mock, defaultOperatorPicture: nil,
            alwaysUseDefaultOperatorPicture: false,
            allowedFileContentTypes: [],
            allowedFileSenders: try .mock(),
            maskingRegularExpressions: [],
            visitorAppDefaultLocale: "",
            mobileConfirmDialogEnabled: true,
            mobileObservationIndicationEnabled: true,
            mobileObservationVideoFps: try videoFps(),
            mobileObservationEnabled: true,
            readOnlySettings: nil,
            accountId: nil
        )

        coordinator.environment.fetchSiteConfigurations = { site }

        var presentCallCounter = 0
        var snackBar: SnackBar = .mock
        snackBar.present = { _, _, _, _, _, _, _ in
            presentCallCounter += 1
        }
        DependencyContainer.current.widgets.snackBar = snackBar

        await coordinator.showSnackBarIfNeeded()

        XCTAssertEqual(presentCallCounter, 1)
    }

    private func videoFps() throws -> CoreSdkClient.Site.VideoFps {
        let jsonDecoder = JSONDecoder()
        let json = ["unlimited": 30, "metered": 30]
        let data = try JSONSerialization.data(withJSONObject: json)

        return try jsonDecoder.decode(
            CoreSdkClient.Site.VideoFps.self,
            from: data
        )
    }
}
