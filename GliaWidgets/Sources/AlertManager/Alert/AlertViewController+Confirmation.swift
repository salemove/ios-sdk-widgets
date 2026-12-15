import UIKit

extension AlertViewController {
    func makeLeaveConversationAlertContent(
        with conf: ConfirmationAlertConfiguration,
        accessibilityIdentifier: String,
        confirmed: @escaping () -> Void,
        declined: (() -> Void)?
    ) -> AlertContent {
        var content = makeAlertContent(
            with: conf,
            accessibilityIdentifier: accessibilityIdentifier
        )
        let alertStyle = viewFactory.theme.alert
        var negativeButtonStyle = alertStyle.negativeNeutralAction
        var positiveButtonStyle = alertStyle.positiveAction

        if conf.switchButtonBackgroundColors {
            negativeButtonStyle = alertStyle.positiveAction
            positiveButtonStyle = alertStyle.negativeNeutralAction
        }

        negativeButtonStyle.title = conf.negativeTitle
        negativeButtonStyle.accessibility.hint = conf.negativeAccessibilityHint
        positiveButtonStyle.title = conf.positiveTitle
        positiveButtonStyle.accessibility.hint = conf.positiveAccessibilityHint

        let confirmButton = ActionButton.Props(
            style: negativeButtonStyle,
            tap: .sync(
                .init { [weak self] in self?.dismiss(animated: true) { confirmed() } }
            ),
            accessibilityIdentifier: "alert_negative_button"
        )
        let declineButton = ActionButton.Props(
            style: positiveButtonStyle,
            tap: .sync(
                .init { [weak self] in self?.dismiss(animated: true) { declined?() } }
            ),
            accessibilityIdentifier: "alert_positive_button"
        )
        content.actions = [declineButton, confirmButton]
        return content
    }

    func makeConfirmationAlertContent(
        with conf: ConfirmationAlertConfiguration,
        accessibilityIdentifier: String,
        confirmed: @escaping @MainActor () async -> Void,
        dismissed: (() -> Void)?
    ) -> AlertContent {
        var content = makeAlertContent(
            with: conf,
            accessibilityIdentifier: accessibilityIdentifier
        )
        content.closeTapped = { [weak self] in
            self?.dismiss(animated: true) {
                dismissed?()
            }
        }
        let alertStyle = viewFactory.theme.alert
        var negativeButtonStyle = alertStyle.negativeAction
        var positiveButtonStyle = alertStyle.positiveAction

        if conf.switchButtonBackgroundColors {
            negativeButtonStyle = alertStyle.positiveAction
            positiveButtonStyle = alertStyle.negativeAction
        }

        negativeButtonStyle.title = conf.negativeTitle
        negativeButtonStyle.accessibility.hint = conf.negativeAccessibilityHint
        positiveButtonStyle.title = conf.positiveTitle
        positiveButtonStyle.accessibility.hint = conf.positiveAccessibilityHint

        let declineButton = ActionButton.Props(
            style: negativeButtonStyle,
            tap: .sync(
                .init { [weak self] in
                    self?.dismiss(animated: true)
                }
            ),
            accessibilityIdentifier: "alert_negative_button"
        )
        let confirmButton = ActionButton.Props(
            style: positiveButtonStyle,
            tap: .async(
                .init { [weak self] in
                    await self?.dismissThenPerform(confirmed)
                }
            ),
            accessibilityIdentifier: "alert_positive_button"
        )

        content.actions = [declineButton, confirmButton]
        return content
    }

    private func makeAlertContent(
        with conf: ConfirmationAlertConfiguration,
        accessibilityIdentifier: String
    ) -> AlertContent {
        AlertContent(
            accessibilityIdentifier: accessibilityIdentifier,
            title: conf.title,
            message: conf.message,
            showsPoweredBy: conf.showsPoweredBy
        )
    }
}
