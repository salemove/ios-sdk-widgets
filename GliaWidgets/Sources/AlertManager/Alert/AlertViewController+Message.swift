import UIKit

extension AlertViewController {
    func makeMessageAlertContent(
        with conf: MessageAlertConfiguration,
        accessibilityIdentifier: String?,
        dismissed: (@MainActor () async -> Void)?
    ) -> AlertContent {
        AlertContent(
            accessibilityIdentifier: accessibilityIdentifier,
            title: conf.title,
            message: conf.message,
            showsCloseButton: conf.shouldShowCloseButton,
            closeTapped: { [weak self] in
                await self?.dismissThenPerform {
                    await dismissed?()
                }
            }
        )
    }
}
