import XCTest
import UIKit
@testable import GliaWidgets

final class AlertViewControllerTests: XCTestCase {
    @MainActor
    func test_confirmationCloseInvokesDismissedCallback() async throws {
        var dismissed = false
        var closed = false
        let controller = ImmediateDismissAlertViewController(
            type: .confirmation(
                conf: .mock(),
                accessibilityIdentifier: "confirmation",
                confirmed: {},
                onClose: { closed = true },
                dismissed: { dismissed = true }
            ),
            viewFactory: .mock()
        )
        let alert = controller.makeConfirmationAlertContent(
            with: .mock(),
            accessibilityIdentifier: "confirmation",
            confirmed: {},
            dismissed: { dismissed = true }
        )

        await alert.closeTapped?()

        XCTAssertTrue(dismissed)
        XCTAssertFalse(closed)
    }

    @MainActor
    func test_confirmationActionWaitsForDismissalCompletion() async throws {
        var confirmed = false
        let controller = DeferredDismissAlertViewController(type: .confirmation(
            conf: .mock(), accessibilityIdentifier: "confirmation", confirmed: {}, onClose: {}, dismissed: nil
        ), viewFactory: .mock())
        let alert = controller.makeConfirmationAlertContent(
            with: .mock(), accessibilityIdentifier: "confirmation",
            confirmed: { confirmed = true }, dismissed: nil
        )
        let button = try XCTUnwrap(alert.actions.first {
            $0.accessibilityIdentifier == "alert_positive_button"
        })
        guard case let .async(command) = button.tap else { return XCTFail("Expected async action") }
        let task = Task { await command() }
        await waitUntil { controller.dismissalCompletion != nil }
        XCTAssertFalse(confirmed)

        controller.dismissalCompletion?()
        await task.value
        XCTAssertTrue(confirmed)
    }

    @MainActor
    func test_liveObservationActionsWaitForDismissalCompletion() async throws {
        for title in ["Cancel", "Allow"] {
            var accepted = false
            var declined = false
            let controller = DeferredDismissAlertViewController(type: .confirmation(
                conf: .mock(), accessibilityIdentifier: "confirmation", confirmed: {}, onClose: {}, dismissed: nil
            ), viewFactory: .mock())
            let alert = controller.makeLiveObservationAlertContent(
                with: .liveObservationMock(), link1: { _ in }, link2: { _ in },
                accepted: { accepted = true }, declined: { declined = true }
            )
            let button = try XCTUnwrap(alert.actions.first { $0.style.title == title })
            guard case let .async(command) = button.tap else { return XCTFail("Expected async action") }
            let task = Task { await command() }
            await waitUntil { controller.dismissalCompletion != nil }
            XCTAssertFalse(accepted)
            XCTAssertFalse(declined)

            controller.dismissalCompletion?()
            await task.value
            XCTAssertEqual(accepted, title == "Allow")
            XCTAssertEqual(declined, title == "Cancel")
        }
    }

    @MainActor
    func test_messageCloseButtonInvokesDismissedAfterDismissalCompletion() async throws {
        var dismissed = false
        let controller = DeferredDismissAlertViewController(
            type: .message(conf: .mock(), accessibilityIdentifier: nil, dismissed: nil, onClose: {}),
            viewFactory: .mock()
        )
        let alert = controller.makeMessageAlertContent(
            with: .mock(),
            accessibilityIdentifier: nil,
            dismissed: { dismissed = true }
        )
        XCTAssertTrue(alert.showsCloseButton)
        let closeTapped = try XCTUnwrap(alert.closeTapped)

        let task = Task { await closeTapped() }
        await waitUntil { controller.dismissalCompletion != nil }
        XCTAssertFalse(dismissed)

        controller.dismissalCompletion?()
        await task.value
        XCTAssertTrue(dismissed)
    }

    @MainActor
    func test_dismissThenPerformRunsActionWhenNotPresented() async {
        var performed = false
        let controller = AlertViewController.mock(
            type: .message(conf: .mock(), accessibilityIdentifier: nil, dismissed: nil, onClose: {})
        )

        await controller.dismissThenPerform { performed = true }

        XCTAssertTrue(performed)
    }

    @MainActor
    func test_dismissThenPerformRunsActionOnlyOnce() async {
        var performCount = 0
        let controller = ImmediateDismissAlertViewController(
            type: .message(conf: .mock(), accessibilityIdentifier: nil, dismissed: nil, onClose: {}),
            viewFactory: .mock()
        )

        await controller.dismissThenPerform { performCount += 1 }
        await controller.dismissThenPerform { performCount += 1 }

        XCTAssertEqual(performCount, 1)
    }

    func test_isSingleActionReplaceable() {
        /// `lhs` is a `AlertKind` which we want to test whether it can be replaced
        /// `rhs` is an array of tuples which contains `AlertKind` to compare with `lhs` and
        /// a `Bool` value is indicating whether lhs `AlertKind` can be replaced with rhs `AlertKind`
        let data: [(lhs: AlertKind, rhs: [(AlertKind, Bool)])] = [
            (.message, [(.message, true),
                        (.singleAction, true),
                        (.singleMediaUpgrade, true),
                        (.confirmation, true)]),
            (.singleAction, [(.message, false),
                             (.singleAction, true),
                             (.singleMediaUpgrade, true),
                             (.confirmation, false)]),
            (.singleMediaUpgrade, [(.message, false),
                                   (.singleAction, true),
                                   (.singleMediaUpgrade, true),
                                   (.confirmation, false)]),
            (.confirmation, [(.message, false),
                             (.singleAction, true),
                             (.singleMediaUpgrade, true),
                             (.confirmation, true)])
        ]

        func test(
            replaceable: Replaceable,
            data: (kind: AlertKind, isReplaceable: Bool)
        ) {
            let alert = AlertViewController.mock(type: AlertKind.mock(type: data.kind))
            XCTAssertEqual(replaceable.isReplaceable(with: alert), data.isReplaceable)
        }

        data.forEach { item in
            let alert = AlertViewController.mock(type: AlertKind.mock(type: item.lhs))
            item.rhs.forEach {
                test(replaceable: alert, data: $0)
            }
        }
    }
}

private final class ImmediateDismissAlertViewController: AlertViewController {
    override func dismiss(animated: Bool, completion: (() -> Void)? = nil) {
        completion?()
    }
}

private final class DeferredDismissAlertViewController: AlertViewController {
    var dismissalCompletion: (() -> Void)?

    override func dismiss(animated: Bool, completion: (() -> Void)? = nil) {
        dismissalCompletion = completion
    }
}
