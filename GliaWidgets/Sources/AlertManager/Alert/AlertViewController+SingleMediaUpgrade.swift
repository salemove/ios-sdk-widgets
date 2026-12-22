import UIKit

extension AlertViewController {
    func makeMediaUpgradeAlertContent(
        with conf: SingleMediaUpgradeAlertConfiguration,
        accepted: @escaping () -> Void,
        declined: @escaping () -> Void
    ) -> AlertContent {
        var declineButtonStyle = viewFactory.theme.alert.negativeAction
        declineButtonStyle.title = conf.decline

        var acceptButtonStyle = viewFactory.theme.alert.positiveAction
        acceptButtonStyle.title = conf.accept

        let declineButton = ActionButton.Props(
            style: declineButtonStyle,
            tap: .sync(
                .init { [weak self] in self?.dismiss(animated: true, completion: declined) }
            ),
            accessibilityIdentifier: "alert_negative_button"
        )

        let acceptButton = ActionButton.Props(
            style: acceptButtonStyle,
            tap: .sync(
                .init { [weak self] in self?.dismiss(animated: true, completion: accepted) }
            ),
            accessibilityIdentifier: "alert_positive_button"
        )

        return AlertContent(
            titleImage: conf.titleImage,
            title: conf.title,
            actions: [declineButton, acceptButton],
            showsPoweredBy: conf.showsPoweredBy
        )
    }
}
