import Foundation

struct EngagementDeeplinkHandler: DeeplinkHandler {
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
        case .start:
            let kindValue = queryItems?.first(where: { $0.name == QueryItem.kind })?.value
            guard let kind = kindValue.flatMap(DeeplinkEngagementKind.init(rawValue:)) else {
                context.actions.reportDeeplinkFailure("engagement_start_invalid_kind")
                return false
            }
            context.actions.startEngagement(kind)
            return true
        case .end:
            context.actions.requestEndEngagement()
            return true
        case .none:
            return false
        }
    }
}

extension EngagementDeeplinkHandler {
    enum Path: String {
        case start
        case end
    }

    enum QueryItem {
        static let kind = "kind"
    }
}
