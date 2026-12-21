import Foundation

@MainActor
final class DeeplinksService {
    private let context: DeeplinkContext
    private let handlers: [Host: DeeplinkHandler.Type]

    convenience init(
        appState: AppState,
        showSettings: @MainActor @escaping () -> Void
    ) {
        self.init(
            context: DeeplinkContext(
                appState: appState,
                actions: appState,
                showSettings: showSettings
            ),
            handlers: [
                .configure: ConfigurationDeeplinkHandler.self,
                .widgets: SettingsDeeplinkHandler.self,
                .engagement: EngagementDeeplinkHandler.self,
                .session: SessionDeeplinkHandler.self,
                .auth: AuthenticationDeeplinkHandler.self
            ]
        )
    }

    init(
        context: DeeplinkContext,
        handlers: [Host: DeeplinkHandler.Type]
    ) {
        self.context = context
        self.handlers = handlers
    }

    @discardableResult
    func openUrl(_ url: URL) -> Bool {
        handleDeepLink(url)
    }

    @discardableResult
    private func handleDeepLink(_ link: URL) -> Bool {
        guard let components = URLComponents(url: link, resolvingAgainstBaseURL: false),
              let host = components.host,
              let deeplink = Host(rawValue: host),
              let deeplinkHandler = handlers[deeplink] else {
            // The host is logged instead of the URL, as query items may carry tokens.
            debugPrint("URL is not valid. host='\(link.host ?? "")'.")
            return false
        }

        let handler = deeplinkHandler.init(context: context)
        return handler.handleDeeplink(
            with: link.lastPathComponent,
            queryItems: components.queryItems
        )
    }
}

extension DeeplinksService {
    enum Host: String {
        case configure
        case widgets
        case engagement
        case session
        case auth
    }
}
