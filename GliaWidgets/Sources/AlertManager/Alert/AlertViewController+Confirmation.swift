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
        let (negativeButtonStyle, positiveButtonStyle) = actionStyles(
            for: conf,
            negative: viewFactory.theme.alert.negativeNeutralAction,
            switchingBackgroundColors: conf.switchButtonBackgroundColors
        )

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
        let (negativeButtonStyle, positiveButtonStyle) = actionStyles(
            for: conf,
            negative: viewFactory.theme.alert.negativeAction,
            switchingBackgroundColors: conf.switchButtonBackgroundColors
        )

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

    func actionStyles(
        for conf: ConfirmationAlertConfiguration,
        negative: ActionButtonStyle,
        switchingBackgroundColors: Bool = false
    ) -> (negative: ActionButtonStyle, positive: ActionButtonStyle) {
        let positive = viewFactory.theme.alert.positiveAction
        var negativeStyle = switchingBackgroundColors ? positive : negative
        var positiveStyle = switchingBackgroundColors ? negative : positive
        negativeStyle.title = conf.negativeTitle
        negativeStyle.accessibility.hint = conf.negativeAccessibilityHint
        positiveStyle.title = conf.positiveTitle
        positiveStyle.accessibility.hint = conf.positiveAccessibilityHint
        return (negativeStyle, positiveStyle)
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
