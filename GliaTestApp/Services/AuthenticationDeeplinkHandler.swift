import Foundation

struct AuthenticationDeeplinkHandler: DeeplinkHandler {
    private let context: DeeplinkContext

    init(context: DeeplinkContext) {
        self.context = context
    }

    @MainActor
    func handleDeeplink(
        with path: String?,
        queryItems: [URLQueryItem]?
    ) -> Bool {
        switch path.flatMap(Path.init(rawValue:)) {
        case .authenticate:
            let token = queryItems?.first(where: { $0.name == QueryItem.token })?.value ?? ""
            guard !token.isEmpty else {
                context.actions.reportDeeplinkFailure("authenticate_missing_token")
                return false
            }
            context.actions.authenticateVisitor(with: token)
            return true
        case .deauthenticate:
            context.actions.deauthenticateVisitor()
            return true
        case .none:
            return false
        }
    }
}

extension AuthenticationDeeplinkHandler {
    enum Path: String {
        case authenticate
        case deauthenticate
    }

    enum QueryItem {
        static let token = "token"
    }
}
