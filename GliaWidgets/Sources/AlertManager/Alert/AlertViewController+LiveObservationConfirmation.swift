import UIKit

extension AlertViewController {
    func makeLiveObservationAlertView(
        with conf: ConfirmationAlertConfiguration,
        link1: @escaping (WebViewController.Link) -> Void,
        link2: @escaping (WebViewController.Link) -> Void,
        accepted: @escaping @MainActor () async -> Void,
        declined: @escaping @MainActor () async -> Void
    ) -> AlertView {
        let alertView = viewFactory.makeAlertView()
        alertView.title = conf.title
        alertView.message = conf.message
        alertView.showsPoweredBy = conf.showsPoweredBy
        alertView.showsCloseButton = false

        let alertStyle = viewFactory.theme.alert
        var declineButtonStyle = alertStyle.negativeAction
        declineButtonStyle.title = conf.negativeTitle
        declineButtonStyle.accessibility.hint = conf.negativeAccessibilityHint

        var acceptButtonStyle = alertStyle.positiveAction
        acceptButtonStyle.title = conf.positiveTitle
        acceptButtonStyle.accessibility.hint = conf.positiveAccessibilityHint

        if let firstLinkButton = linkButton(
            for: conf.firstLinkButtonUrl,
            style: alertStyle.firstLinkAction,
            action: .init(closure: link1)
        ) {
            alertView.addLinkButton(firstLinkButton)
        }

        if let secondLinkButton = linkButton(
            for: conf.secondLinkButtonUrl,
            style: alertStyle.secondLinkAction,
            action: .init(closure: link2)
        ) {
            alertView.addLinkButton(secondLinkButton)
        }

        let declineButton = ActionButton(
            props: .init(
                style: declineButtonStyle,
                tap: .async(
                    .init { [weak self] in
                        await self?.dismissThenPerform(declined)
                    }
                ),
                accessibilityIdentifier: "alert_negative_button"
            )
        )

        let acceptButton = ActionButton(
            props: .init(
                style: acceptButtonStyle,
                tap: .async(
                    .init { [weak self] in
                        await self?.dismissThenPerform(accepted)
                    }
                ),
                accessibilityIdentifier: "alert_positive_button"
            )
        )
        alertView.addActionView(declineButton)
        alertView.addActionView(acceptButton)

        return alertView
    }

    private func linkButton(
        for url: String?,
        style: ActionButtonStyle,
        action: Command<(WebViewController.Link)>
    ) -> ActionButton? {
        guard !style.title.isEmpty,
              let buttonUrlString = url,
              let buttonUrl = URL(string: buttonUrlString)
        else { return nil }
        return ActionButton(
            props: .init(
                style: style,
                height: 45,
                tap: .sync(
                    .init { action((title: style.title, url: buttonUrl)) }
                )
            )
        )
    }
}
