@_spi(GliaWidgets) internal import GliaCoreSDK
import Foundation

class EngagementViewModel: CommonEngagementModel {
    typealias ActionCallback = (Action) -> Void
    typealias DelegateCallback = (DelegateEvent) -> Void

    var engagementAction: ActionCallback?
    var engagementDelegate: DelegateCallback?
    let interactor: Interactor
    let environment: Environment
    // Need to keep strong reference of `activeEngagement`,
    // to be able to fetch survey after ending engagement
    var activeEngagement: CoreSdkClient.Engagement?
    private(set) var hasViewAppeared: Bool
    private(set) var isViewActive = ObservableValue<Bool>(with: false)
    /// A flag indicating where enqueue will replace existing one.
    /// Used when 'Leave Current Conversation?' dialog is closed with 'Leave' button.
    let replaceExistingEnqueueing: Bool

    @MainActor var hideNoConnectionSnackBar: (() -> Void)?
    let disposeBag = CoreSdkClient.DisposableBag()
    /// The follow-up work started by the latest received interactor event, so tests can wait for it.
    private(set) var interactorEventFollowUpTask: Task<Void, Never>?

    init(
        interactor: Interactor,
        replaceExistingEnqueueing: Bool,
        environment: Environment
    ) {
        self.interactor = interactor
        self.environment = environment
        self.hasViewAppeared = false
        self.replaceExistingEnqueueing = replaceExistingEnqueueing
        self.interactor.addObserver(self) { [weak self] event in
            self?.receive(event)
        }
    }

    deinit {
        interactor.removeObserver(self)
    }

    func event(_ event: Event) {
        switch event {
        case .viewWillAppear:
            viewWillAppear()
        case .viewDidAppear:
            isViewActive.value = true
            viewDidAppear()
        case .viewDidDisappear:
            isViewActive.value = false
        }
    }

    @MainActor
    func navigationEvent(_ event: NavigationEvent) async {
        switch event {
        case .backTapped:
            switch interactor.state {
            case .none, .ended:
                await closeTapped()
            case .engaged where interactor.currentEngagement?.isTransferredSecureConversation == true:
                await closeTapped()
            case .engaged, .enqueueing, .enqueued:
                engagementDelegate?(.back)
            }
        case .closeTapped:
            await closeTapped()
        }
    }

    func viewDidAppear() {}

    func viewWillAppear() {}

    func start() async {}

    func enqueue(engagementKind: EngagementKind, replaceExisting: Bool) async {
        do {
            try await interactor.enqueueForEngagement(
                engagementKind: engagementKind,
                replaceExisting: replaceExisting
            )
        } catch let error as CoreSdkClient.GliaCoreError {
            await MainActor.run {
                self.handleError(error)
            }
        } catch {
            return
        }
    }

    /// Handles an event delivered outside of an async context: the state is applied synchronously,
    /// while the work that has to be awaited is started here, in one place.
    func receive(_ event: InteractorEvent) {
        interactorEvent(event)
        interactorEventFollowUpTask = Task { @MainActor [weak self] in
            await self?.interactorEventFollowUp(event)
        }
    }

    /// The awaited part of handling an event, run after `interactorEvent(_:)` has applied it.
    @MainActor
    func interactorEventFollowUp(_ event: InteractorEvent) async {
        guard case let .stateChanged(state) = event else { return }
        await updateFollowUp(for: state)
        if case let .enqueueing(engagementKind) = state {
            await confirmLiveObservationOrEnqueue(engagementKind)
        }
    }

    /// The awaited part of `update(for:)`.
    @MainActor
    func updateFollowUp(for state: InteractorState) async {}

    @MainActor
    private func confirmLiveObservationOrEnqueue(_ engagementKind: EngagementKind) async {
        do {
            let site = try await environment.fetchSiteConfigurations()
            if site.mobileConfirmDialogEnabled == false || interactor.skipLiveObservationConfirmations {
                await enqueue(
                    engagementKind: engagementKind,
                    replaceExisting: replaceExistingEnqueueing
                )
            } else {
                showLiveObservationConfirmation(in: engagementKind)
            }
        } catch {
            engagementAction?(.showAlert(.error(
                error: error,
                dismissed: { [weak self] in await self?.endSession() }
            )))
        }
    }

    func interactorEvent(_ event: InteractorEvent) {
        switch event {
        case .stateChanged(let state):
            stateChanged(state)
        case .error(let error):
            handleError(error)
        default:
            break
        }
    }

    func update(for state: InteractorState) {}

    func stateChanged(_ state: InteractorState) {
        update(for: state)

        switch state {
        case .engaged(let engagedOperator):
            engagementDelegate?(
                .engaged(
                    operatorImageUrl: engagedOperator?.picture?.url
                )
            )
            activeEngagement = environment.getCurrentEngagement()

        case .ended:
            // We no longer perform any checks in `EngagementViewModel`, regarding
            // survey, because these checks were performed several times at once
            // (because of inheritance from `EngagementViewModel`):
            // in `CallViewModel` and `ChatViewModel` when both are instantiated.
            // That resulted in conflicting view presentation attempts.
            // So this logic was moved to `ChatViewModel`, since it is always a part
            // of any engagement, where it will be performed only once.

            disposeBag.disposeAll()

        default:
            break
        }
    }

    @MainActor
    func endSession() async {
        do {
            try await interactor.endSession()
        } catch {
            // Finishing here would close the screen before the error alert is shown.
            environment.log.prefixed(Self.self).warning("Ending session failed: \(error)")
            return
        }
        self.engagementDelegate?(.finished)
    }

    func setViewAppeared() {
        hasViewAppeared = true
    }
}

// MARK: - Private
private extension EngagementViewModel {
    // Dialogs can outlive the screen, so they must not keep the view model alive: it would stay
    // subscribed to the interactor and act on the next visitor's engagement.
    @MainActor
    private func closeTapped() async {
        switch interactor.state {
        case .enqueueing, .enqueued:
            engagementAction?(.showAlert(.leaveQueue(confirmed: { [weak self] in await self?.endSession() })))
        case .engaged where interactor.currentEngagement?.isTransferredSecureConversation == false:
            engagementAction?(.showAlert(.endEngagement(confirmed: { [weak self] in await self?.endSession() })))
        default:
            await endSession()
        }
    }

    private func handleError(_ error: CoreSdkClient.SalemoveError) {
        engagementAction?(.showAlert(.error(
            error: error.error,
            dismissed: { [weak self] in
                guard let self else { return }
                // No queue ticket exists yet, so nothing else would move the interactor out of `.enqueueing`.
                if case .enqueueing = self.interactor.state {
                    await self.endSession()
                } else {
                    self.engagementDelegate?(.finished)
                }
            }
        )))
    }
}

// MARK: Live Observation

extension EngagementViewModel {
    private func showLiveObservationConfirmation(in engagementKind: EngagementKind) {
        engagementAction?(.showLiveObservationConfirmation(
            link: { [weak self] link in
                self?.engagementDelegate?(.openLink(link))
            },
            accepted: { [weak self] in
                guard let self else { return }
                await self.enqueue(
                    engagementKind: engagementKind,
                    replaceExisting: self.replaceExistingEnqueueing
                )
            },
            declined: { [weak self] in
                await self?.endSession()
            }
        ))
    }
}

extension EngagementViewModel: Hashable {
    static func == (lhs: EngagementViewModel, rhs: EngagementViewModel) -> Bool {
        return ObjectIdentifier(lhs) == ObjectIdentifier(rhs)
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(ObjectIdentifier(self))
    }
}

extension EngagementViewModel {
    enum Event {
        case viewWillAppear
        case viewDidAppear
        case viewDidDisappear
    }

    enum NavigationEvent {
        case backTapped
        case closeTapped
    }

    enum Action {
        case showEndButton
        case showCloseButton
        case showLiveObservationConfirmation(
            link: (WebViewController.Link) -> Void,
            accepted: () async -> Void,
            declined: () async -> Void
        )
        case showAlert(AlertInputType)
        case showSnackBarView(
            dismissTiming: SnackBar.DismissTiming,
            style: Theme.SnackBarStyle
        )
        case showNoConnectionSnackBarView(dismissTiming: SnackBar.DismissTiming)
    }

    enum DelegateEvent {
        case back
        case openLink(WebViewController.Link)
        case engaged(operatorImageUrl: String?)
        case finished
    }
}
