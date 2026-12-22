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

        let (declineButtonStyle, acceptButtonStyle) = actionStyles(
            for: conf,
            negative: viewFactory.theme.alert.negativeAction
        )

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
