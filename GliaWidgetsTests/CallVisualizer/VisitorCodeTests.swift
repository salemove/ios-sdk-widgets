@testable import GliaWidgets
import XCTest

class VisitorCodeTests: XCTestCase {
    func test_vc_deinit() {
        weak var weakViewController: CallVisualizer.VisitorCodeViewController?
        autoreleasepool {
            let viewController = CallVisualizer.VisitorCodeViewController(
                model: .mock(presentation: .alert(.init(UIViewController())))
            )
            viewController.loadViewIfNeeded()
            weakViewController = viewController
        }
        XCTAssertNil(weakViewController, "VisitorCodeViewController not deinitilized")
    }

    @MainActor
    func test_visitorCode_displayed() async {
        let visitorCode = "12345"
        let viewModel = CallVisualizer.VisitorCodeViewModel.mock(
            presentation: .alert(.init(UIViewController()))
        )
        viewModel.environment.requestVisitorCode = {
            try .init(code: visitorCode, expiresAt: .mock)
        }

        await viewModel.requestVisitorCode()

        XCTAssertEqual(viewModel.viewState, .success(visitorCode: visitorCode), "Visitor Code not displayed properly")
        XCTAssertEqual(viewModel.title, Localization.CallVisualizer.VisitorCode.title)
        XCTAssertEqual(
            viewModel.titleAccessibilityHint,
            Localization.CallVisualizer.VisitorCode.Title.Accessibility.hint
        )
    }

    @MainActor
    func test_error_displayed() async {
        let viewModel = CallVisualizer.VisitorCodeViewModel.mock(
            presentation: .alert(.init(UIViewController()))
        )
        viewModel.environment.requestVisitorCode = { throw CoreSdkClient.GliaCoreError.mock() }

        await viewModel.requestVisitorCode()

        XCTAssertEqual(viewModel.viewState, .error)
        XCTAssertEqual(viewModel.title, Localization.VisitorCode.failed)
        XCTAssertTrue(viewModel.titleAccessibilityHint.isEmpty)
    }

    func test_spinner_displayed() {
        let viewModel = CallVisualizer.VisitorCodeViewModel.mock(
            presentation: .alert(.init(UIViewController()))
        )

        XCTAssertEqual(viewModel.viewState, .loading)
        XCTAssertEqual(viewModel.title, Localization.CallVisualizer.VisitorCode.title)
    }

    @MainActor
    func test_refresh_requests_new_visitorCode_while_loading() async {
        let viewModel = CallVisualizer.VisitorCodeViewModel.mock(
            presentation: .alert(.init(UIViewController()))
        )
        viewModel.environment.requestVisitorCode = { throw CoreSdkClient.GliaCoreError.mock() }
        await viewModel.requestVisitorCode()
        XCTAssertEqual(viewModel.viewState, .error)

        var stateDuringRequest: CallVisualizer.VisitorCodeViewModel.ViewState?
        viewModel.environment.requestVisitorCode = { [weak viewModel] in
            stateDuringRequest = viewModel?.viewState
            return try .mock()
        }

        await viewModel.refreshTapped()

        XCTAssertEqual(stateDuringRequest, .loading)
        XCTAssertEqual(viewModel.viewState, .success(visitorCode: "123456"))
    }

    func test_closeButton_visibility() {
        let embedded = CallVisualizer.VisitorCodeViewModel.mock(
            presentation: .embedded(.init(UIView()), onEngagementAccepted: {})
        )
        XCTAssertTrue(embedded.isEmbedded)

        let alert = CallVisualizer.VisitorCodeViewModel.mock(
            presentation: .alert(.init(UIViewController()))
        )
        XCTAssertFalse(alert.isEmbedded)
    }

    func test_closeButton_tap_notifies_delegate() {
        let viewModel = CallVisualizer.VisitorCodeViewModel.mock(
            presentation: .alert(.init(UIViewController()))
        )
        var isCloseButtonTapReceived = false
        viewModel.delegate = { event in
            switch event {
            case .closeButtonTap:
                isCloseButtonTapReceived = true
            }
        }

        viewModel.closeTapped()

        XCTAssertTrue(isCloseButtonTapReceived)
    }

    func test_if_timer_is_scheduled() {
        let viewController = UIViewController()
        let viewModel = CallVisualizer.VisitorCodeViewModel.mock(
            presentation: .alert(.init(viewController))
        )
        viewModel.visitorCodeExpiresAt = .mock
        viewModel.viewState = .success(visitorCode: "123456")
        viewModel.scheduleVisitorCodeRefresh()
        XCTAssertTrue(viewModel.timer != nil)
    }

    func test_poweredBy_visibility() {
        var theme = Theme.mock()
        theme.showsPoweredBy = false
        let viewModel = CallVisualizer.VisitorCodeViewModel.mock(
            presentation: .alert(.init(UIViewController())),
            theme: theme
        )

        XCTAssertFalse(viewModel.isPoweredByShown)
    }
}
