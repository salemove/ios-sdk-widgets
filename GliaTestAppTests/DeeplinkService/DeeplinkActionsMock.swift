@testable import GliaTestApp
import XCTest

@MainActor
final class DeeplinkActionsMock: DeeplinkActions {
    enum Call: Equatable {
        case startEngagement(DeeplinkEngagementKind)
        case requestEndEngagement
        case requestClearSession
        case authenticateVisitor(String)
        case deauthenticateVisitor
        case reportDeeplinkFailure(String)
    }

    private(set) var calls: [Call] = []

    func startEngagement(_ kind: DeeplinkEngagementKind) {
        calls.append(.startEngagement(kind))
    }

    func requestEndEngagement() {
        calls.append(.requestEndEngagement)
    }

    func requestClearSession() {
        calls.append(.requestClearSession)
    }

    func authenticateVisitor(with idToken: String) {
        calls.append(.authenticateVisitor(idToken))
    }

    func deauthenticateVisitor() {
        calls.append(.deauthenticateVisitor)
    }

    func reportDeeplinkFailure(_ code: String) {
        calls.append(.reportDeeplinkFailure(code))
    }
}

extension DeeplinkContext {
    @MainActor
    static func mock(actions: DeeplinkActions) -> DeeplinkContext {
        DeeplinkContext(appState: AppState(), actions: actions, showSettings: {})
    }
}

@MainActor
func handle(_ urlString: String, with handler: DeeplinkHandler) throws -> Bool {
    let url = try XCTUnwrap(URL(string: urlString))
    let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
    return handler.handleDeeplink(with: url.lastPathComponent, queryItems: components?.queryItems)
}
