@_spi(GliaWidgets) internal import GliaCoreSDK
import Foundation
import Combine
import UIKit

/// Call Visualizer is a feature for operators to transfer their visitors from conventional communication methods,
/// such as a phone call, to Glia solution. The visitor needs to provide to the operator a visitor code,
/// which they will find in their app either via alert or embedded view. By telling the code to the operator, they can
/// initiate engagement with the visitor directly through the app.
///
/// Call Visualizer class facilitates everything related to this feature:
///  1. Requesting and displaying visitor code
///  2. Starting an engagement once the visitor code has been submitted by the operator
///  3. Handling engagement, featuring video calling, screen sharing, and much more in future.
public final class CallVisualizer {
    private var environment: Environment
    var delegate: ((Action) -> Void)?
    private var interactorSubscription: AnyCancellable?
    private var pendingVisitorCodeAlertTask: Task<Void, Never>?
    private(set) var activeInteractor: Interactor? {
        willSet {
            // try restoring video if initial interactor has state 'engaged'
            if activeInteractor == nil, case .engaged = newValue?.state {
                restoreVideoIfPossible()
            }
        }
    }
    lazy var coordinator: Coordinator = {
        let viewFactory = ViewFactory(
            with: environment.theme,
            messageRenderer: nil,
            environment: .create(with: environment)
        )
        return Coordinator(
            environment: .create(
                with: environment,
                viewFactory: viewFactory,
                eventHandler: { [weak self] event in
                    switch event {
                    case .minimized:
                        self?.environment.eventHandler?(.minimized)
                    case .maximized:
                        self?.environment.eventHandler?(.maximized)
                    }
                }
            )
        )
    }()

    init(environment: Environment) {
        self.environment = environment
    }

    /// Show VisitorCode popup alert for current Visitor.
    ///
    /// Call Visualizer Operators use the Visitor's code to start a Call Visualizer Engagement with the Visitor.
    ///
    /// Each Visitor code is generated on demand and is unique for every Visitor on a particular site. Upon the first time
    /// this function is called for a Visitor the code is generated and returned. For each successive call thereafter the
    /// same code will be returned as long as the code has not expired. During that time the code can be used to initiate an engagement.
    /// Once Operator uses the Visitor code to initiate an engagement, the code will expire immediately. When the Visitor Code
    /// expires this function will return a new Visitor code.
    ///
    /// - Parameters:
    ///   - source: The current `viewController` to present from.
    ///
    public func showVisitorCodeViewController(from source: UIViewController) {
        environment.openTelemetry.logger.logMethodUse(
            sdkType: .widgetsSdk,
            className: Self.self,
            methodName: "showVisitorCodeViewController",
            methodParams: ["source"]
        )
        environment.log.prefixed(Self.self).info("Show Visitor Code Dialog")
        pendingVisitorCodeAlertTask?.cancel()
        pendingVisitorCodeAlertTask = Task { @MainActor [weak self] in
            // `hideVisitorCodeViewController` cancels the task if called before presentation.
            // Once presenting, the handle is cleared so hiding dismisses the alert instead.
            guard let self, !Task.isCancelled else { return }
            self.pendingVisitorCodeAlertTask = nil
            await self.coordinator.showVisitorCodeViewController(by: .alert(.init(source)))
        }
    }

    /// Closes the VisitorCode popup alert if it is currently visible.
    public func hideVisitorCodeViewController() {
        environment.openTelemetry.logger.logMethodUse(
            sdkType: .widgetsSdk,
            className: Self.self,
            methodName: "hideVisitorCodeViewController"
        )
        environment.log.prefixed(Self.self).info("Hide Visitor Code Dialog")
        closeVisitorCodeDialog()
    }

    /// Show VisitorCode embedded view for current Visitor.
    ///
    /// Call Visualizer Operators use the Visitor's code to start a Call Visualizer Engagement with the Visitor.
    ///
    /// Each Visitor code is generated on demand and is unique for every Visitor on a particular site. Upon the first time
    /// this function is called for a Visitor the code is generated and returned. For each successive call thereafter the
    /// same code will be returned as long as the code has not expired. During that time the code can be used to initiate an engagement.
    /// Once Operator uses the Visitor code to initiate an engagement, the code will expire immediately. When the Visitor Code
    /// expires this function will return a new Visitor code.
    ///
    /// - Parameters:
    ///   - container: The view into which you want to embed VisitorCode view.
    ///   - onEngagementAccepted: callback can be used, that is called when engagement has been accepted.
    ///     One of the use cases may be calling for visitor code again, because in the moment when engagement
    ///     was accepted, the displayed visitor code became obsolete.
    ///
    public func embedVisitorCodeView(
        into container: UIView,
        onEngagementAccepted: @escaping () -> Void
    ) {
        environment.openTelemetry.logger.logMethodUse(
            sdkType: .widgetsSdk,
            className: Self.self,
            methodName: "embedVisitorCodeView",
            methodParams: ["container", "onEngagementAccepted"]
        )
        environment.log.prefixed(Self.self).info("Show Visitor Code Dialog")
        Task {
            await coordinator.showVisitorCodeViewController(
                by: .embedded(.init(container), onEngagementAccepted: onEngagementAccepted)
            )
        }
    }

    public func resume() {
        environment.openTelemetry.logger.logMethodUse(
            sdkType: .widgetsSdk,
            className: Self.self,
            methodName: "resume"
        )
        coordinator.resume()
    }
}

// MARK: - Internal

extension CallVisualizer {
    func handleAcceptedUpgrade() {
        environment.log.prefixed(Self.self).info("Incoming Call Visualizer engagement auto accepted")
        coordinator.handleAcceptedUpgrade()
    }

    @MainActor
    func handleEngagementRequest(request: CoreSdkClient.Request, answer: Command<Bool>) async {
        await coordinator.handleEngagementRequest(request: request, answer: answer)
    }

    func addVideoStream(stream: CoreSdkClient.VideoStreamable) {
        coordinator.addVideoStream(stream: stream)
    }

    func endSession() {
        environment.gcd.mainQueue.async { [weak self] in
            MainActor.assumeIsolated {
                self?.endSessionOnMain()
            }
        }
    }

    func closeVisitorCodeDialog() {
        pendingVisitorCodeAlertTask?.cancel()
        pendingVisitorCodeAlertTask = nil
        coordinator.closeVisitorCode(event: .closeRequested)
    }

    /// Closes the video screen, bubble and snack bar without reporting `.ended` to the integrator.
    func closeScreens() {
        environment.gcd.mainQueue.async { [weak self] in
            MainActor.assumeIsolated {
                self?.coordinator.end()
            }
        }
    }

    @MainActor
    private func endSessionOnMain() {
        coordinator.end()
        activeInteractor?.cleanup()
        delegate?(.engagementEnded)
    }

    @MainActor
    func handleRestoredEngagement() async {
        await coordinator.showSnackBarIfNeeded()
    }

    func restoreVideoIfPossible() {
        guard let engagement = environment.getCurrentEngagement(), engagement.source == .callVisualizer && engagement.mediaStreams.video != nil else {
            return
        }
        coordinator.restoreVideoCall()
    }
}

// MARK: - Interactor Events

extension CallVisualizer {
    func startObservingInteractorEvents() {
        interactorSubscription = environment.interactorPublisher
            .sink { [weak self] newInteractor in
                guard let self else { return }
                handleInteractorEvents(newInteractor)
            }
    }

    func handleInteractorEvents(_ newInteractor: Interactor?) {
        self.activeInteractor?.removeObserver(self)
        self.activeInteractor = newInteractor
        newInteractor?.addObserver(self) { [weak self] event in
            guard let self else { return }
            if case .stateChanged(.ended(.byOperator)) = event,
               let endedEngagement = activeInteractor?.endedEngagement,
               endedEngagement.source == .callVisualizer {
                endSession()
                environment.log.prefixed(Self.self).info("Call visualizer engagement ended")
                return
            }
            guard
                let engagement = self.environment.getCurrentEngagement(),
                engagement.source == .callVisualizer
            else {
                switch event {
                case let .onEngagementRequest(request, answer):
                    Task {
                        await self.handleEngagementRequest(request: request, answer: answer)
                    }
                default:
                    break
                }
                return
            }
            switch event {
            case let .upgradeOffer(offer, answer):
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    let operators = await self.engagedOperatorNamesForUpgradeOffer()
                    // The visitor may have been logged out while the names were being requested.
                    guard let engagement = self.environment.getCurrentEngagement(),
                          engagement.source == .callVisualizer else { return }
                    self.environment.alertManager.present(
                        in: .global,
                        as: .mediaUpgrade(
                            operators: operators,
                            offer: offer,
                            accepted: { [weak self] in
                                self?.handleAcceptedUpgrade()
                            },
                            answer: answer
                        )
                    )
                }
            case let .videoStreamAdded(stream):
                addVideoStream(stream: stream)
            case let .stateChanged(state):
                if case .engaged = state {
                    environment.log.prefixed(Self.self).info("New Call visualizer engagement loaded")
                    delegate?(.engagementStarted)
                    environment.log.prefixed(Self.self).info("Engagement started")
                }
            default:
                break
            }
        }
    }

    @MainActor
    private func engagedOperatorNamesForUpgradeOffer() async -> String {
        do {
            return try await environment.coreSdk.requestEngagedOperator()?
                .compactMap { $0.name }
                .joined(separator: ", ") ?? ""
        } catch {
            environment.log.prefixed(Self.self).warning(
                "Failed to request engaged operator for upgrade offer: \(error)"
            )
            return ""
        }
    }
}
