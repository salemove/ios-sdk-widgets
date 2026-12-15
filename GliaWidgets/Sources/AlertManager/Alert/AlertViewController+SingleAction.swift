import UIKit

extension AlertViewController {
    func makeSingleActionAlertContent(
        with conf: SingleActionAlertConfiguration,
        accessibilityIdentifier: String,
        actionTapped: @escaping @MainActor () async -> Void
    ) -> AlertContent {
        var buttonStyle = viewFactory.theme.alert.positiveAction
        buttonStyle.title = conf.buttonTitle ?? ""
        let button = ActionButton.Props(
            style: buttonStyle,
            tap: .async(
                .init { [weak self] in
                    self?.dismiss(animated: true)
                    await actionTapped()
                }
            ),
            accessibilityIdentifier: accessibilityIdentifier
        )

        return AlertContent(
            title: conf.title,
            message: conf.message,
            actions: [button]
        )
    }
}
