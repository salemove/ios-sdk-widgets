import Combine
@_spi(CortexFinancial) import GliaWidgets
import UIKit

extension AppState {
    /// Shows the accessibility markers that UI automation reads, and starts tracking engagement events.
    func installHarnessMarkers() {
        guard harnessMarkersWindow == nil,
              let windowScene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }

        let window = HarnessMarkersWindow(windowScene: windowScene)
        harnessMarkersWindow = window

        Glia.sharedInstance.onEvent = { [weak self] event in
            DispatchQueue.main.async {
                self?.engagementStateTracker.handle(event)
            }
        }

        $isConfigured
            .sink { [weak self] in self?.engagementStateTracker.setConfigured($0) }
            .store(in: &harnessCancellables)

        enableCoreDebugLogsIfRequested()

        engagementStateTracker.$state
            .combineLatest($isVisitorAuthenticated, $harnessLastError)
            .sink { [weak window] engagementState, isAuthenticated, lastError in
                window?.update(
                    engagementState: engagementState.rawValue,
                    authState: isAuthenticated ? "authenticated" : "unauthenticated",
                    lastError: lastError
                )
            }
            .store(in: &harnessCancellables)
    }

    /// Diagnostic aid, off by default: when the app is launched with `GLIA_HARNESS_CORE_LOG_FILE`
    /// set to a file path, Core's debug logs are switched on and standard output goes to that file.
    private func enableCoreDebugLogsIfRequested() {
        guard let path = ProcessInfo.processInfo.environment["GLIA_HARNESS_CORE_LOG_FILE"], !path.isEmpty else {
            return
        }
        freopen(path, "a", stdout)
        setvbuf(stdout, nil, _IOLBF, 0)
        $isConfigured
            .filter { $0 }
            .sink { _ in Glia.sharedInstance.configureLogLevel(level: .debug) }
            .store(in: &harnessCancellables)
    }

    func recordHarnessFailure(of operation: String, error: Error) {
        // Only payload-free enum cases are spelled out: payloads and other error
        // types may carry server messages or visitor data.
        // Exception: an authentication error's reason is the only clue to why the
        // backend refused a visitor, so it is included, shortened.
        let typeName = String(reflecting: type(of: error))
        let mirror = Mirror(reflecting: error)
        let reason: String
        if let authenticationError = error as? Glia.Authentication.Error {
            reason = "\(typeName):\(authenticationError.reason.prefix(200))"
        } else if mirror.displayStyle == .enum && mirror.children.isEmpty {
            reason = "\(typeName).\(error)"
        } else {
            reason = typeName
        }
        harnessLastError = "\(operation)_failed:\(reason)"
        debugPrint("Harness action failed. code='\(harnessLastError)'.")
    }
}

extension AppState: DeeplinkActions {
    func startEngagement(_ kind: DeeplinkEngagementKind) {
        harnessLastError = ""
        performAfterConfiguring { [weak self] in
            guard let self else { return }
            guard engagementLauncher != nil else {
                harnessLastError = "engagement_start_failed:launcher_unavailable"
                return
            }
            do {
                switch kind {
                case .chat:
                    try startChat()
                case .audio:
                    try startAudioCall()
                case .video:
                    try startVideoCall()
                case .secureMessaging:
                    try startSecureMessaging()
                }
            } catch {
                recordHarnessFailure(of: "engagement_start", error: error)
            }
        }
    }

    func requestEndEngagement() {
        harnessLastError = ""
        switch sdkFlowMode {
        case .completionHandlers:
            endEngagement { [weak self] result in
                if case let .failure(error) = result {
                    self?.recordHarnessFailure(of: "engagement_end", error: error)
                }
            }
        case .asyncAwait:
            Task { [weak self] in
                do {
                    try await self?.endEngagement()
                } catch {
                    self?.recordHarnessFailure(of: "engagement_end", error: error)
                }
            }
        }
    }

    func requestClearSession() {
        harnessLastError = ""
        clearSession()
        let isStillAuthenticated = authentication?.isAuthenticated ?? false
        isVisitorAuthenticated = isStillAuthenticated
        if !isStillAuthenticated {
            authentication = nil
        }
        // Runs after the `.ended` event that clearing an ongoing engagement posts.
        DispatchQueue.main.async { [weak self] in
            self?.engagementStateTracker.reset()
        }
    }

    func authenticateVisitor(with idToken: String) {
        harnessLastError = ""
        performAfterConfiguring { [weak self] in
            guard let self, let authentication = makeAuthenticationIfNeeded() else { return }
            switch sdkFlowMode {
            case .completionHandlers:
                authentication.authenticate(with: idToken, accessToken: nil) { [weak self] result in
                    DispatchQueue.main.async {
                        switch result {
                        case .success:
                            self?.isVisitorAuthenticated = true
                        case let .failure(error):
                            self?.isVisitorAuthenticated = false
                            self?.recordHarnessFailure(of: "authenticate", error: error)
                        }
                    }
                }
            case .asyncAwait:
                Task { [weak self] in
                    do {
                        try await authentication.authenticate(with: idToken, accessToken: nil)
                        self?.isVisitorAuthenticated = true
                    } catch {
                        self?.isVisitorAuthenticated = false
                        self?.recordHarnessFailure(of: "authenticate", error: error)
                    }
                }
            }
        }
    }

    func deauthenticateVisitor() {
        harnessLastError = ""
        performAfterConfiguring { [weak self] in
            guard let self, let authentication = makeAuthenticationIfNeeded() else { return }
            switch sdkFlowMode {
            case .completionHandlers:
                authentication.deauthenticate(
                    shouldStopPushNotifications: stopPushOnDeauthenticate
                ) { [weak self] result in
                    DispatchQueue.main.async {
                        switch result {
                        case .success:
                            self?.authentication = nil
                            self?.isVisitorAuthenticated = false
                        case let .failure(error):
                            self?.recordHarnessFailure(of: "deauthenticate", error: error)
                        }
                    }
                }
            case .asyncAwait:
                Task { [weak self] in
                    guard let self else { return }
                    do {
                        try await authentication.deauthenticate(shouldStopPushNotifications: stopPushOnDeauthenticate)
                        self.authentication = nil
                        isVisitorAuthenticated = false
                    } catch {
                        recordHarnessFailure(of: "deauthenticate", error: error)
                    }
                }
            }
        }
    }

    func reportDeeplinkFailure(_ code: String) {
        harnessLastError = code
    }

    private func makeAuthenticationIfNeeded() -> Glia.Authentication? {
        if let authentication {
            return authentication
        }
        do {
            let authentication = try Glia.sharedInstance.authentication(with: authenticationBehavior)
            self.authentication = authentication
            return authentication
        } catch {
            recordHarnessFailure(of: "authentication", error: error)
            return nil
        }
    }

    /// Mirrors the main screen: configures the SDK first when auto-configuration is on.
    private func performAfterConfiguring(_ action: @escaping () -> Void) {
        guard autoConfigureEnabled, !isConfigured else {
            applyPushNotificationConfig()
            action()
            return
        }

        switch sdkFlowMode {
        case .completionHandlers:
            configure { [weak self] result in
                switch result {
                case .success:
                    action()
                case let .failure(error):
                    self?.recordHarnessFailure(of: "configure", error: error)
                }
            }
        case .asyncAwait:
            Task { [weak self] in
                do {
                    try await self?.configure()
                    action()
                } catch {
                    self?.recordHarnessFailure(of: "configure", error: error)
                }
            }
        }
    }
}
