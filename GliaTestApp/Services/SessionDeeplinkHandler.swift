import Foundation

struct SessionDeeplinkHandler: DeeplinkHandler {
    private let context: DeeplinkContext

    init(context: DeeplinkContext) {
        self.context = context
    }

    @MainActor
    func handleDeeplink(
        with path: String?,
        queryItems: [URLQueryItem]?
    ) -> Bool {
        guard path == Path.clear.rawValue else { return false }
        context.actions.requestClearSession()
        return true
    }
}

extension SessionDeeplinkHandler {
    enum Path: String {
        case clear
    }
}
