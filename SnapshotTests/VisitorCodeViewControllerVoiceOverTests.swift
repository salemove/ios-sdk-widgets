import AccessibilitySnapshot
@testable import GliaWidgets
import SnapshotTesting
import XCTest

final class VisitorCodeViewControllerVoiceOverTests: SnapshotTestCase {
    func testVisitorCodeAlertWhenLoading() {
        let viewController = makeViewController(
            presentation: .alert(.init(UIViewController())),
            viewState: .loading
        )
        viewController.assertSnapshot(as: .accessibilityImage)
    }

    func testVisitorCodeAlertWhenError() {
        let viewController = makeViewController(
            presentation: .alert(.init(UIViewController())),
            viewState: .error
        )
        viewController.assertSnapshot(as: .accessibilityImage)
    }

    func testVisitorCodeAlertWhenSuccess() {
        let viewController = makeViewController(
            presentation: .alert(.init(UIViewController())),
            viewState: .success(visitorCode: "12345")
        )
        viewController.assertSnapshot(as: .accessibilityImage)
    }

    func testVisitorCodeEmbeddedWhenLoading() {
        let viewController = makeViewController(
            presentation: .embedded(.init(UIView()), onEngagementAccepted: {}),
            viewState: .loading
        )
        viewController.assertSnapshot(as: .accessibilityImage)
    }

    func testVisitorCodeEmbeddedWhenError() {
        let viewController = makeViewController(
            presentation: .embedded(.init(UIView()), onEngagementAccepted: {}),
            viewState: .error
        )
        viewController.assertSnapshot(as: .accessibilityImage)
    }
    func testVisitorCodeEmbeddedWhenSuccess() {
        let viewController = makeViewController(
            presentation: .embedded(.init(UIView()), onEngagementAccepted: {}),
            viewState: .success(visitorCode: "12345")
        )
        viewController.assertSnapshot(as: .accessibilityImage)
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
