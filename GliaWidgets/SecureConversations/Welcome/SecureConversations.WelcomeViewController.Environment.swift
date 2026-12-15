@_spi(GliaWidgets) internal import GliaCoreSDK
import Foundation

extension SecureConversations.WelcomeViewController {
    struct Environment {
        let gcd: GCD
        let uiScreen: UIKitBased.UIScreen
        let uiApplication: UIKitBased.UIApplication
        let notificationCenter: FoundationBased.NotificationCenter
        var log: CoreSdkClient.Logger
    }
}

extension SecureConversations.WelcomeViewController.Environment {
    static func create(with environment: SecureConversations.Coordinator.Environment) -> Self {
        .init(
            gcd: environment.gcd,
            uiScreen: environment.uiScreen,
            uiApplication: environment.uiApplication,
            notificationCenter: environment.notificationCenter,
            log: environment.log
        )
    }
}

#if DEBUG
extension SecureConversations.WelcomeViewController.Environment {
    static func mock(
        gcd: GCD = .mock,
        uiScreen: UIKitBased.UIScreen = .mock,
        uiApplication: UIKitBased.UIApplication = .mock,
        notificationCenter: FoundationBased.NotificationCenter = .mock,
        log: CoreSdkClient.Logger = .mock
    ) -> Self {
        .init(
            gcd: gcd,
            uiScreen: uiScreen,
            uiApplication: uiApplication,
            notificationCenter: notificationCenter,
            log: log
        )
    }
}
#endif
