@testable import GliaWidgets
import SnapshotTesting
import XCTest

// swiftlint:disable type_name
final class VisitorCodeViewControllerDynamicTypeFontTests: SnapshotTestCase {
    func testVisitorCodeAlertWhenLoading() {
        // The spinner is animating, so each orientation is captured
        // from a view controller that has just appeared.
        makeViewController(
            presentation: .alert(.init(UIViewController())),
            viewState: .loading
        ).assertSnapshot(as: .extra3LargeFont, in: .portrait)
        makeViewController(
            presentation: .alert(.init(UIViewController())),
            viewState: .loading
        ).assertSnapshot(as: .extra3LargeFont, in: .landscape)
    }

    func testVisitorCodeAlertWhenError() {
        let viewController = makeViewController(
            presentation: .alert(.init(UIViewController())),
            viewState: .error
        )
        viewController.assertSnapshot(as: .extra3LargeFont, in: .portrait)
        viewController.assertSnapshot(as: .extra3LargeFont, in: .landscape)
    }

    func testVisitorCodeAlertWhenSuccess() {
        let viewController = makeViewController(
            presentation: .alert(.init(UIViewController())),
            viewState: .success(visitorCode: "12345")
        )
        viewController.assertSnapshot(as: .extra3LargeFont, in: .portrait)
        viewController.assertSnapshot(as: .extra3LargeFont, in: .landscape)
    }

    func testVisitorCodeEmbeddedWhenLoading() {
        // The spinner is animating, so each orientation is captured
        // from a view controller that has just appeared.
        makeViewController(
            presentation: .embedded(.init(UIView()), onEngagementAccepted: {}),
            viewState: .loading
        ).assertSnapshot(as: .extra3LargeFont, in: .portrait)
        makeViewController(
            presentation: .embedded(.init(UIView()), onEngagementAccepted: {}),
            viewState: .loading
        ).assertSnapshot(as: .extra3LargeFont, in: .landscape)
    }

    func testVisitorCodeEmbeddedWhenError() {
        let viewController = makeViewController(
            presentation: .embedded(.init(UIView()), onEngagementAccepted: {}),
            viewState: .error
        )
        viewController.assertSnapshot(as: .extra3LargeFont, in: .portrait)
        viewController.assertSnapshot(as: .extra3LargeFont, in: .landscape)
    }
    func testVisitorCodeEmbeddedWhenSuccess() {
        let viewController = makeViewController(
            presentation: .embedded(.init(UIView()), onEngagementAccepted: {}),
            viewState: .success(visitorCode: "12345")
        )
        viewController.assertSnapshot(as: .extra3LargeFont, in: .portrait)
        viewController.assertSnapshot(as: .extra3LargeFont, in: .landscape)
    }

    private func makeViewController(
        presentation: CallVisualizer.Presentation,
        viewState: CallVisualizer.VisitorCodeViewModel.ViewState
    ) -> CallVisualizer.VisitorCodeViewController {
        let viewModel = CallVisualizer.VisitorCodeViewModel.mock(
            presentation: presentation,
            theme: Theme()
        )
        viewModel.viewState = viewState
        return CallVisualizer.VisitorCodeViewController(model: viewModel)
    }
}
// swiftlint:enable type_name
