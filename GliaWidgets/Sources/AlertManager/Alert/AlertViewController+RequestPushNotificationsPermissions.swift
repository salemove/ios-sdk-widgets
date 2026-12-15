import Foundation

extension AlertViewController {
    func makeRequestPNPermissionsAlertContent(
        with conf: ConfirmationAlertConfiguration,
        accepted: @escaping () -> Void,
        declined: @escaping () -> Void
    ) -> AlertContent {
        var content = AlertContent(
            title: conf.title,
            message: conf.message,
            showsPoweredBy: conf.showsPoweredBy
        )

        let alertStyle = viewFactory.theme.alert
        var declineButtonStyle = alertStyle.negativeAction
        declineButtonStyle.title = conf.negativeTitle
        declineButtonStyle.accessibility.hint = conf.negativeAccessibilityHint

        var acceptButtonStyle = alertStyle.positiveAction
        acceptButtonStyle.title = conf.positiveTitle
        acceptButtonStyle.accessibility.hint = conf.positiveAccessibilityHint

        let declineButton = ActionButton.Props(
            style: declineButtonStyle,
            tap: .sync(
                .init { [weak self] in self?.dismiss(animated: true, completion: declined) }
            )
        )

        let acceptButton = ActionButton.Props(
            style: acceptButtonStyle,
            tap: .sync(
                .init { [weak self] in self?.dismiss(animated: true, completion: accepted) }
            )
        )
        content.actions = [declineButton, acceptButton]

        return content
    }
}
