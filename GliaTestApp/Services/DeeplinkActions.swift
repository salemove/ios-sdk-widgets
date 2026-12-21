import Foundation

enum DeeplinkEngagementKind: String, CaseIterable {
    case chat
    case audio
    case video
    case secureMessaging = "secure_messaging"
}

/// Actions that deeplinks trigger. Results of asynchronous work are reported
/// through the harness markers, so the deeplink handlers only validate input.
@MainActor
protocol DeeplinkActions: AnyObject {
    func startEngagement(_ kind: DeeplinkEngagementKind)
    func requestEndEngagement()
    func requestClearSession()
    func authenticateVisitor(with idToken: String)
    func deauthenticateVisitor()
    func reportDeeplinkFailure(_ code: String)
}
