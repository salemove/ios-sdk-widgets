import SwiftUI
import UIKit

class AlertViewController: UIViewController, Replaceable {
    let viewFactory: ViewFactory

    /// Indicating presentation priority of an alert.
    /// Based on comparing values we can decide whether an alert can be replaced with another alert.
    var presentationPriority: PresentationPriority {
        type.presentationPriority
    }

    var onDismissed: (() -> Void)?

    private let type: AlertType
    private var alertHostingController: UIHostingController<AlertContentView>?
    private var isDismissingToPerformAction = false

    init(
        type: AlertType,
        viewFactory: ViewFactory
    ) {
        self.type = type
        self.viewFactory = viewFactory
        super.init(nibName: nil, bundle: nil)
        self.modalPresentationStyle = .overFullScreen
        self.modalTransitionStyle = .crossDissolve
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override public func loadView() {
        super.loadView()
        let view = UIView()

        if case let AlertType.message(conf, _, _, _) = type, !conf.shouldShowCloseButton {
            view.backgroundColor = UIColor.clear
            view.isUserInteractionEnabled = false
        } else {
            view.backgroundColor = UIColor.black.withAlphaComponent(0.2)
            view.isUserInteractionEnabled = true
        }

        self.view = view
    }

    override public func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        showAlertView(animated: animated)
    }

    private func showAlertView(animated: Bool) {
        guard alertHostingController == nil else { return }

        guard let content = makeAlertContent() else { return }
        let hostingController = UIHostingController(
            rootView: AlertContentView(
                content: content,
                style: viewFactory.theme.alert
            )
        )
        alertHostingController = hostingController

        addChild(hostingController)
        guard let alertView = hostingController.view else { return }
        alertView.backgroundColor = .clear
        view.addSubview(alertView)
        hostingController.didMove(toParent: self)
        alertView.translatesAutoresizingMaskIntoConstraints = false

        // The hosting view spans the whole safe area and the alert is centered in it by
        // SwiftUI, which sizes multiline content reliably, unlike a self-sizing hosting view.
        NSLayoutConstraint.activate([
            alertView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            alertView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
            alertView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            alertView.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor)
        ])

        alertView.transform = CGAffineTransform(scaleX: 0.1, y: 0.1)
        UIView.animate(
            withDuration: animated ? 0.4 : 0.0,
            delay: 0.0,
            usingSpringWithDamping: 0.8,
            initialSpringVelocity: 0.7,
            options: .curveEaseInOut,
            animations: {
                alertView.transform = .identity
            },
            completion: nil
        )
    }

    private func hideAlertView(animated: Bool) {
        UIView.animate(
            withDuration: animated ? 0.4 : 0.0,
            delay: 0.0,
            usingSpringWithDamping: 0.8,
            initialSpringVelocity: 0.7,
            options: .curveEaseInOut,
            animations: {
                self.alertHostingController?.view.transform = CGAffineTransform(scaleX: 0.1, y: 0.1)
            }, completion: { _ in
                self.alertHostingController = nil
                self.onDismissed?()
            }
        )
    }

    private func makeAlertContent() -> AlertContent? {
        switch type {
        case let .message(conf, accessibilityIdentifier, dismissed, _):
            return makeMessageAlertContent(
                with: conf,
                accessibilityIdentifier: accessibilityIdentifier,
                dismissed: dismissed
            )
        case let .confirmation(conf, accessibilityIdentifier, confirmed, _, dismissed):
            return makeConfirmationAlertContent(
                with: conf,
                accessibilityIdentifier: accessibilityIdentifier,
                confirmed: confirmed,
                dismissed: dismissed
            )
        case let .leaveConversation(conf, accessibilityIdentifier, confirmed, declined, _):
            return makeLeaveConversationAlertContent(
                with: conf,
                accessibilityIdentifier: accessibilityIdentifier,
                confirmed: confirmed,
                declined: declined
            )
        case let .singleAction(conf, accessibilityIdentifier, actionTapped, _):
            return makeSingleActionAlertContent(
                with: conf,
                accessibilityIdentifier: accessibilityIdentifier,
                actionTapped: actionTapped
            )
        case let .singleMediaUpgrade(conf, accepted, declined, _):
            return makeMediaUpgradeAlertContent(
                with: conf,
                accepted: accepted,
                declined: declined
            )
        case let .liveObservationConfirmation(conf, link1, link2, accepted, declined, _):
            return makeLiveObservationAlertContent(
                with: conf,
                link1: link1,
                link2: link2,
                accepted: accepted,
                declined: declined
            )
        case .systemAlert:
            /// This should never be called because system alerts are
            /// displayed as UIAlertController and not AlertContentView. We only need
            /// this case to differenciate between alert types.
            return nil
        case let .view(conf, accessibilityIdentifier, dismissed, _):
            return makeMessageAlertContent(
                with: conf,
                accessibilityIdentifier: accessibilityIdentifier,
                dismissed: dismissed
            )
        case let .requestPushNotificationsPermissions(conf, accepted, declined, _):
            return makeRequestPNPermissionsAlertContent(
                with: conf,
                accepted: accepted,
                declined: declined
            )
        }
    }

    @MainActor
    func dismissThenPerform(_ action: @MainActor () async -> Void) async {
        guard !isDismissingToPerformAction else { return }
        isDismissingToPerformAction = true
        await withCheckedContinuation { continuation in
            dismiss(animated: true) {
                continuation.resume()
            }
        }
        await action()
    }

    override func dismiss(animated: Bool, completion: (() -> Void)? = nil) {
        hideAlertView(animated: animated)
        // UIKit never invokes the completion when there is nothing to dismiss
        // or a dismissal is already in progress, which would drop the action
        // or leave an awaiting continuation suspended forever.
        let hasPresentationToDismiss = presentingViewController != nil || presentedViewController != nil
        guard hasPresentationToDismiss, !isBeingDismissed else {
            completion?()
            return
        }
        super.dismiss(animated: animated, completion: completion)
    }
}
