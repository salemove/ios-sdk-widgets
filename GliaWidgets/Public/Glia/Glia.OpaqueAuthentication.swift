@_spi(GliaWidgets) internal import GliaCoreSDK
import Foundation

extension Glia {
    /// Entry point for Visitor authentication.
    public struct Authentication {
        typealias Callback = (Result<Void, Error>) -> Void
        typealias RefreshCompletion = (Result<Void, Error>) -> Void
        typealias GetVisitor = () -> Void

        var authenticateWithIdToken: (_ idToken: IdToken, _ accessToken: AccessToken?, _ callback: @escaping Callback) -> Void
        var deauthenticateWithCallback: (_ shouldStopPushNotifications: Bool, @escaping Callback) -> Void
        var isAuthenticatedClosure: () -> Bool
        var refresh: (
            _ idToken: IdToken,
            _ externalAccessToken: AccessToken?,
            _ completion: @escaping RefreshCompletion
        ) -> Void
        var environment: Environment
        var storeTokenExpiredHandler: (_ handler: TokenExpiredHandler?) -> Void
    }
}

public extension Glia.Authentication {
    /// Called when the JWT the visitor is authenticated with expired. See `setTokenExpiredHandler(_:)`.
    typealias TokenExpiredHandler = () -> Void

    /// Sets the handler called when the backend refuses the JWT the visitor is authenticated with,
    /// which happens once it expired. The visitor stays authenticated and keeps its engagement, but
    /// its requests fail until `refresh(with:accessToken:)` succeeds with a new JWT. No alert is shown.
    ///
    /// Called once per expired JWT, on the main thread. A handler set after the JWT already expired
    /// is called immediately. The handler is shared SDK state: it outlives the `Authentication`
    /// instance it was set through.
    ///
    /// - Parameter handler: The handler, or `nil` to remove the current one.
    func setTokenExpiredHandler(_ handler: TokenExpiredHandler?) {
        environment.openTelemetry.logger.logMethodUse(
            sdkType: .widgetsSdk,
            className: Self.self,
            methodName: "setTokenExpiredHandler",
            methodParams: ["handler"]
        )
        storeTokenExpiredHandler(handler)
    }

    /// Authenticates the visitor with an ID token.
    ///
    /// Use this method when your app receives visitor authentication tokens from
    /// an external identity provider and wants to authenticate with Swift
    /// concurrency.
    ///
    /// - Parameters:
    ///   - idToken: JWT token for visitor authentication.
    ///   - accessToken: Access token for visitor authentication.
    /// - Throws: `Glia.Authentication.Error` when authentication fails.
    @MainActor
    func authenticate(
        with idToken: IdToken,
        accessToken: AccessToken?
    ) async throws {
        environment.openTelemetry.logger.logMethodUse(
            sdkType: .widgetsSdk,
            className: Self.self,
            methodName: "authenticate",
            methodParams: ["idToken", "accessToken"]
        )
        try await withCheckedThrowingContinuation { continuation in
            authenticateWithIdToken(idToken, accessToken) { result in
                continuation.resume(with: result)
            }
        }
    }

    /// Deauthenticates the current visitor.
    ///
    /// On success, closes all open SDK screens and deletes unsent messages and stored attachments.
    /// When it fails, the visitor stays authenticated and the screens stay open.
    ///
    /// - Parameter shouldStopPushNotifications: Indicates whether Push
    ///   Notifications should be stopped after deauthentication.
    /// - Throws: `Glia.Authentication.Error` when deauthentication fails.
    @MainActor
    func deauthenticate(
        shouldStopPushNotifications: Bool = false
    ) async throws {
        environment.openTelemetry.logger.logMethodUse(
            sdkType: .widgetsSdk,
            className: Self.self,
            methodName: "deauthenticate",
            methodParams: ["shouldStopPushNotifications"]
        )
        try await withCheckedThrowingContinuation { continuation in
            deauthenticateWithCallback(shouldStopPushNotifications) { result in
                continuation.resume(with: result)
            }
        }
    }

    /// Refreshes the current visitor authentication tokens.
    ///
    /// Call this method after obtaining refreshed tokens from your identity
    /// provider.
    ///
    /// - Parameters:
    ///   - idToken: Refreshed JWT token for visitor authentication.
    ///   - accessToken: Refreshed access token for visitor authentication.
    /// - Throws: `Glia.Authentication.Error` when token refresh fails.
    @MainActor
    func refresh(
        with idToken: IdToken,
        accessToken: AccessToken?
    ) async throws {
        environment.openTelemetry.logger.logMethodUse(
            sdkType: .widgetsSdk,
            className: Self.self,
            methodName: "refresh",
            methodParams: ["idToken", "accessToken"]
        )
        try await withCheckedThrowingContinuation { continuation in
            refresh(idToken, accessToken) { result in
                continuation.resume(with: result)
            }
        }
    }
}

extension Glia.Authentication {
    /// Behavior for authentication and deauthentication.
    public enum Behavior {
        /// Restrict authentication and deauthentication during ongoing engagement.
        case forbiddenDuringEngagement
        /// Allow authentication and deauthentication during ongoing engagement.
        case allowedDuringEngagement
    }
}

extension Glia.Authentication.Behavior {
    init(with behavior: CoreSdkClient.AuthenticationBehavior) {
        switch behavior {
        case .forbiddenDuringEngagement:
            self = .forbiddenDuringEngagement
        case .allowedDuringEngagement:
            self = .allowedDuringEngagement
        @unknown default:
            self = .forbiddenDuringEngagement
        }
    }

    func toCoreSdk() -> CoreSdkClient.AuthenticationBehavior {
        switch self {
        case .forbiddenDuringEngagement:
            return .forbiddenDuringEngagement
        case .allowedDuringEngagement:
            return .allowedDuringEngagement
        }
    }
}

extension Glia {
    /// Initiates authentication with specified behavior, manages UI state reset, 
    /// and handles authentication operations.
    ///
    /// - Parameters:
    ///   - behavior: The behavior defining how authentication should be handled.
    ///
    /// - Throws:
    ///   - `GliaCoreError(reason: "SDK is not configured properly. Make sure it is fully configured and try again.")`
    ///   
    /// - Returns:
    ///   - `Authentication` object configured with authentication operations
    ///
    /// This method prepares the authentication process according to the given behavior, 
    /// ensuring the UI is reset to its initial state upon successful authentication or deauthentication.
    /// It returns an `Authentication` instance which provides methods to authenticate with an ID token
    /// and access token, deauthenticate, and check if currently authenticated. The method also
    /// configures logging environment and cleans up UI and navigation states as necessary.
    ///
    public func authentication(with behavior: Glia.Authentication.Behavior) throws -> Authentication {
        environment.openTelemetry.logger.logMethodUse(
            sdkType: .widgetsSdk,
            className: Self.self,
            methodName: "authentication",
            methodParams: ["behavior"]
        )
        let auth = try environment.coreSdk.authentication(behavior.toCoreSdk())

        return .init(
            authenticateWithIdToken: { [weak self] idToken, accessToken, callback in
                self?.loggerPhase.logger.prefixed(Self.self).info(
                    "Authenticate. Is external access token used: \(accessToken != nil)"
                )

                // We need to unsubscribe from listening to Interactor events
                // until authentication is finished to avoid
                // calling engagement restoration twice.
                self?.stopObservingInteractorEvents()

                let prevEngagementIsNotPresent = self?.environment.coreSdk.getNonTransferredSecureConversationEngagement() == nil

                auth.authenticate(
                    with: .init(rawValue: idToken),
                    externalAccessToken: accessToken.map { .init(rawValue: $0) },
                    shouldRequestPushNotificationSystemPermission: { [weak self] answerCallback in
                        self?.alertManager.present(in: .global, as: .requestPushNotificationsPermissions(confirmed: {
                            answerCallback(true)
                        }, declined: {
                            answerCallback(false)
                        }))
                    },
                    completion: { [weak self] result in
                        self?.handleAuthenticationResult(
                            result.mapError(Glia.Authentication.Error.init),
                            prevEngagementIsNotPresent: prevEngagementIsNotPresent,
                            callback: callback
                        )
                    }
                )
            },
            deauthenticateWithCallback: { [weak self] shouldStopPushNotifications, callback in
                self?.loggerPhase.logger.prefixed(Self.self).info("Unauthenticate")
                // Core drops the engagement before it reports the result.
                let hadCallVisualizerEngagement = self?.environment.coreSdk
                    .getNonTransferredSecureConversationEngagement()
                    .map { $0.source == .callVisualizer } ?? false
                auth.deauthenticate(shouldStopPushNotifications: shouldStopPushNotifications) { result in
                    let result = result.mapError(Glia.Authentication.Error.init)
                    self?.handleDeauthenticationResult(result, hadCallVisualizerEngagement: hadCallVisualizerEngagement)
                    callback(result)
                }
            },
            isAuthenticatedClosure: {
                auth.isAuthenticated
            },
            refresh: { idToken, accessToken, completion in
                auth.refresh(
                    with: .init(rawValue: idToken),
                    externalAccessToken: accessToken.map { .init(rawValue: $0) }
                ) { result in
                    completion(result.mapError(Glia.Authentication.Error.init))
                }
            },
            environment: .create(with: loggerPhase.logger),
            storeTokenExpiredHandler: auth.setTokenExpiredHandler
        )
    }

    private func handleDeauthenticationResult(
        _ result: Result<Void, Glia.Authentication.Error>,
        hadCallVisualizerEngagement: Bool
    ) {
        switch result {
        case .success:
            clearVisitorUIAndData()
            // `.ended` is not reported: the visitor logged out, the operator did not end the engagement.
            if hadCallVisualizerEngagement {
                callVisualizer.closeScreens()
            }
        case .failure:
            engagementRestorationState = .none
        }
    }

    private func handleAuthenticationResult(
        _ result: Result<Void, Glia.Authentication.Error>,
        prevEngagementIsNotPresent: Bool,
        callback: @escaping Glia.Authentication.Callback
    ) {
        // Wait for possible engagement (if there is one)
        // to get restored along with `rootCoordinator`
        // and bubble view.
        environment.gcd.mainQueue.asyncAfterDeadline(.now() + .seconds(1)) { [weak self] in
            switch result {
            case .success:
                let interactor = self?.interactor
                let viewFactory = self?.rootCoordinator?.viewFactory
                let sceneProvider = self?.rootCoordinator?.sceneProvider

                // Attempt to restore ongoing engagement after configuration.
                // Skip restoring transferred Secure Conversation.
                if let ongoingEngagement = self?.environment.coreSdk.getNonTransferredSecureConversationEngagement(),
                   let configuration = self?.configuration, prevEngagementIsNotPresent,
                   let interactor {
                    self?.closeRootCoordinator()
                    Task { @MainActor in
                        await self?.restoreOngoingEngagement(
                            configuration: configuration,
                            currentEngagement: ongoingEngagement,
                            interactor: interactor,
                            features: self?.features ?? .all,
                            maximize: false
                        )
                    }
                } else {
                    // Handle authentication with possibility to restart engagement.
                    self?.restartEngagementIfNeeded(
                        interactor: interactor,
                        viewFactory: viewFactory,
                        sceneProvider: sceneProvider,
                        features: self?.features
                    )
                }
            case .failure:
                break
            }

            // We need to subscribe on Interactor events again
            // once authentication is finished, whether it succeeded or not.
            self?.startObservingInteractorEvents()
            callback(result)
        }
    }

    private func restartEngagementIfNeeded(
        interactor: Interactor?,
        viewFactory: ViewFactory?,
        sceneProvider: SceneProvider?,
        features: Features?
    ) {
        engagementRestorationState = .restoring
        closeRootCoordinator()
        // Restart engagement happens implicitly, however, to create RootCoordinator
        // queueId, engagementKind, etc. are needed.
        // Copy existed interactor, viewFactory, and feature list in case the engagement
        // should be restarted with the same options.
        guard let interactor = interactor,
              let viewFactory = viewFactory,
              let features = features else {
            engagementRestorationState = .restored
            return
        }

        var handled = false
        let sessionID = visitorSessionID

        interactor.$currentEngagement
            .receive(on: DispatchQueue.main)
            .sink { [weak self] engagement in
                guard let self, !handled else { return }
                guard let engagement,
                      !engagement.isTransferredSecureConversation,
                      engagement.restartedFromEngagementId != nil else { return }

                handled = true

                // Only start if restoreOngoingEngagementIfPresent hasn't already done it
                guard rootCoordinator == nil else {
                    engagementRestorationState = .restored
                    return
                }

                interactor.skipLiveObservationConfirmations = true
                startRootCoordinator(
                    with: interactor,
                    viewFactory: viewFactory,
                    sceneProvider: sceneProvider,
                    engagementKind: .init(media: engagement.mediaStreams),
                    features: features,
                    maximize: false
                )
                rootCoordinator?.gliaViewController?.minimize(animated: false)
                engagementRestorationState = .restored
            }
            .store(in: &visitorCancelBag)

        // Fallback: if no restarted engagement arrives within 20 seconds, give up
        environment.gcd.mainQueue.asyncAfterDeadline(.now() + .seconds(20)) { [weak self] in
            guard let self, !handled, visitorSessionID == sessionID else { return }
            handled = true
            closeRootCoordinator()
            engagementRestorationState = .restored
        }
    }
}

extension Glia.Authentication {
    /// JWT token represented by `String`.
    public typealias IdToken = String

    /// Access token represented by `String`.
    public typealias AccessToken = String

    /// Authenticate visitor.
    ///
    /// - Parameters:
    ///   - idToken: JWT token for visitor authentication.
    ///   - accessToken: Access token for visitor authentication.
    ///   - completion: Completion handler.
    ///
    public func authenticate(
        with idToken: IdToken,
        accessToken: AccessToken?,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        Task { @MainActor in
            do {
                try await authenticate(with: idToken, accessToken: accessToken)
                completion(.success(()))
            } catch {
                completion(.failure(Self.authenticationError(from: error)))
            }
        }
    }

    /// Deauthenticate Visitor.
    ///
    /// On success, closes all open SDK screens and deletes unsent messages and stored attachments.
    /// When it fails, the visitor stays authenticated and the screens stay open.
    ///
    /// - Parameters:
    ///   - shouldStopPushNotifications: Boolean that indicates whether to stop Push Notifications after deauthentication or not.
    ///   - completion: Completion handler.
    ///
    public func deauthenticate(
        shouldStopPushNotifications: Bool = false,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        Task { @MainActor in
            do {
                try await deauthenticate(shouldStopPushNotifications: shouldStopPushNotifications)
                completion(.success(()))
            } catch {
                completion(.failure(Self.authenticationError(from: error)))
            }
        }
    }

    /// Initialize placeholder instance.
    /// Useful during unit testing.
    public var isAuthenticated: Bool {
        environment.openTelemetry.logger.logMethodUse(
            sdkType: .widgetsSdk,
            className: Self.self,
            methodName: "isAuthenticated"
        )
        return self.isAuthenticatedClosure()
    }

    /// Refresh access token
    ///
    /// - Parameters:
    ///   - idToken: ID Token
    ///   - accessToken: External access token
    ///   - completion: Completion handler.
    ///
    public func refresh(
        with idToken: IdToken,
        accessToken: AccessToken?,
        completion: @escaping (Result<Void, Error>) -> Void
    ) {
        Task { @MainActor in
            do {
                try await refresh(with: idToken, accessToken: accessToken)
                completion(.success(()))
            } catch {
                completion(.failure(Self.authenticationError(from: error)))
            }
        }
    }

    private static func authenticationError(from error: Swift.Error) -> Glia.Authentication.Error {
        if let error = error as? Glia.Authentication.Error {
            return error
        }
        return .init(reason: error.localizedDescription)
    }
}

extension Glia.Authentication {
    /// Authentication error.
    public struct Error: Swift.Error {
        /// Reason of error.
        public var reason: String
    }
}

extension Glia.Authentication.Error {
    init(error: CoreSdkClient.SalemoveError) {
        self.reason = error.reason
    }
}
