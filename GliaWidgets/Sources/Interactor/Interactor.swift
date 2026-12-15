@_spi(GliaWidgets) internal import GliaCoreSDK
import Foundation
import Combine

enum InteractorState {
    case none
    case enqueueing(EngagementKind)
    case enqueued(CoreSdkClient.QueueTicket, EngagementKind)
    case engaged(CoreSdkClient.Operator?)
    case ended(EndEngagementReason)

    var isEnded: Bool {
        guard case .ended = self else { return false }
        return true
    }

    var isQueueing: Bool {
        switch self {
        case .enqueueing, .enqueued:
            return true
        case .none, .engaged, .ended:
            return false
        }
    }

    var enqueueingEngagementKind: EngagementKind? {
        switch self {
        case .enqueued(_, let engagementKind), .enqueueing(let engagementKind):
            return engagementKind
        case .none, .engaged, .ended:
            return nil
        }
    }
}

enum EndEngagementReason {
    case byOperator
    case byVisitor
    case byError
}

private enum SurveyEligibility {
    case unavailable
    case pendingVisitorEnd(requestID: UUID, engagement: CoreSdkClient.Engagement?)
    case eligible(CoreSdkClient.Engagement)
}

enum InteractorEvent {
    case stateChanged(InteractorState)
    case receivedMessage(CoreSdkClient.Message)
    case messagesUpdated([CoreSdkClient.Message])
    case typingStatusUpdated(CoreSdkClient.OperatorTypingStatus)
    case upgradeOffer(CoreSdkClient.MediaUpgradeOffer, answer: CoreSdkClient.AnswerWithSuccessBlock)
    case updateOffer(CoreSdkClient.MediaUpgradeOffer)
    case audioStreamAdded(CoreSdkClient.AudioStreamable)
    case audioStreamError(CoreSdkClient.SalemoveError)
    case videoStreamAdded(CoreSdkClient.VideoStreamable)
    case videoStreamError(CoreSdkClient.SalemoveError)
    case error(CoreSdkClient.SalemoveError)
    case engagementTransferred(CoreSdkClient.Operator?)
    case engagementTransferring
    case onLiveToSecureConversationsEngagementTransferring
    case onEngagementRequest(CoreSdkClient.Request, answer: Command<Bool>)
}

class Interactor {
    typealias EventHandler = (InteractorEvent) -> Void

    @Published private(set) var queueIds: [String]?

    var engagedOperator: CoreSdkClient.Operator? {
        switch state {
        case .engaged(let engagedOperator):
            return engagedOperator
        default:
            return nil
        }
    }

    var isEngaged: Bool {
        switch state {
        case .engaged:
            return true
        default:
            return false
        }
    }

    let visitorContext: Configuration.VisitorContext?
    @Published private(set) var currentEngagement: CoreSdkClient.Engagement?

    // The last observed engagement, retained for post-engagement UI decisions.
    private(set) var endedEngagement: CoreSdkClient.Engagement?
    private var surveyEligibility: SurveyEligibility = .unavailable

    private var observers = [() -> (AnyObject?, EventHandler)]()
    private var cancellables = Set<AnyCancellable>()
    @Published var state: InteractorState = .none {
        willSet {
            if case .enqueueing = newValue {
                invalidateSurveyEligibility()
            }
        }
    }
    var environment: Environment

    /// Skips Live Observation confirmation alerts/snackbars in
    /// specific cases. For example after restarting engagement
    /// after authentication.
    var skipLiveObservationConfirmations = false

    init(
        visitorContext: Configuration.VisitorContext?,
        environment: Environment
    ) {
        self.visitorContext = visitorContext
        self.environment = environment

        $state
            .removeDuplicates()
            .sink { [weak self] newState in
                self?.notify(.stateChanged(newState))
            }
            .store(in: &cancellables)
        $queueIds
            .removeDuplicates()
            .compactMap { $0 }
            .sink { [weak self] queueIds in
                Task { [weak self] in
                    do {
                        _ = try await self?.environment.queuesMonitor.fetchAndMonitorQueues(queuesIds: queueIds)
                    } catch {
                        self?.environment.log.prefixed(Self.self).warning(
                            "Failed to fetch and monitor queues: \(error)"
                        )
                    }
                }
            }
            .store(in: &cancellables)
    }

    func addObserver(_ observer: AnyObject, handler: @escaping EventHandler) {
        guard !observers.contains(where: { $0().0 === observer }) else { return }
        observers.append { [weak observer] in (observer, handler) }
    }

    func removeObserver(_ observer: AnyObject) {
        // Observers are kept alive until the list is updated. Releasing the last
        // reference to one of them while the list is being modified would run its
        // deinit, which calls back into this method.
        let resolvedObservers = observers.map { (entry: $0, observer: $0().0) }
        observers = resolvedObservers
            .filter { $0.observer !== observer }
            .map(\.entry)
    }

    func notify(_ event: InteractorEvent) {
        observers
            .compactMap { $0() }
            .filter { $0.0 != nil }
            .forEach {
                let handler = $0.1

                environment.gcd.mainQueue.async {
                    handler(event)
                }
            }
    }

    private func performOnMain(_ work: @escaping (Interactor) -> Void) {
        environment.gcd.mainQueue.async { [weak self] in
            guard let self else { return }
            work(self)
        }
    }
}

extension Interactor {
    func setQueuesIds(_ queueIds: [String]) {
        self.queueIds = queueIds
    }

    @MainActor
    func enqueueForEngagement(
        engagementKind: EngagementKind,
        replaceExisting: Bool
    ) async throws {
        invalidateSurveyEligibility()

        switch engagementKind {
        case .chat:
             environment.log.prefixed(Self.self).info("Start queueing for chat engagement")
        case .audioCall, .videoCall:
            environment.log.prefixed(Self.self).info("Start queueing for media engagement")
        case .messaging, .none:
            break
        }

        let options = engagementKind == .audioCall || engagementKind == .videoCall
        ? CoreSdkClient.EngagementOptions(mediaDirection: .twoWay)
        : nil

        let coreSdkVisitorContext: CoreSdkClient.VisitorContext? = (self.visitorContext?.assetId)
            .map(CoreSdkClient.VisitorContext.AssetId.init(rawValue:))
            .map(CoreSdkClient.VisitorContext.ContextType.assetId)
            .map(CoreSdkClient.VisitorContext.init(_:))

        let engagementOptions: CoreSdkClient.QueueForEngagementOptions = .init(
            queueIds: queueIds ?? [],
            visitorContext: coreSdkVisitorContext,
            // shouldCloseAllQueues is `true` by default core sdk,
            // here it is passed explicitly
            shouldCloseAllQueues: true,
            mediaType: engagementKind.mediaType,
            engagementOptions: options
        )
        do {
            let ticket = try await environment.coreSdk.queueForEngagement(
                engagementOptions,
                replaceExisting
            )
            switch state {
            case .enqueueing:
                state = .enqueued(ticket, engagementKind)
            case .ended(.byVisitor):
                // Visitor left the queue while the ticket was being created.
                await cancelOrphanedQueueTicket(ticket)
            default:
                break
            }
        } catch {
            guard !(error is CancellationError), state != .ended(.byVisitor) else {
                throw error
            }
            self.environment.log.prefixed(Self.self).info("Queue for engagement stopped due to error or empty queue")
            self.state = .ended(.byError)
            throw error
        }
    }

    func sendMessagePreview(_ message: String) async throws -> Bool {
        try await environment.coreSdk.sendMessagePreview(message)
    }

    func send(messagePayload: CoreSdkClient.SendMessagePayload) async throws -> CoreSdkClient.Message {
        try await environment.coreSdk.sendMessageWithMessagePayload(messagePayload)
    }

    func sendFile(file: CoreSdkClient.EngagementFile) async throws -> CoreSdkClient.Message {
        try await environment.coreSdk.sendFile(file)
    }

    @MainActor
    func endSession() async throws {
        switch state {
        case .none:
            break
        case .enqueueing:
            state = .ended(.byVisitor)
        case let .enqueued(ticket, _):
            try await exitQueue(ticket: ticket)
        case .engaged where currentEngagement?.isTransferredSecureConversation == true:
            break
        case .engaged:
            try await endEngagement()
        case .ended:
            // `cleanup` is called once survey fetching is already initiated,
            // so no need to store `endedEngagement` anymore.
            cleanup()
        }
    }

    @MainActor
    private func cancelOrphanedQueueTicket(_ ticket: CoreSdkClient.QueueTicket) async {
        environment.log.prefixed(Self.self).info("Cancel queue ticket created after leaving the queue")
        do {
            _ = try await environment.coreSdk.cancelQueueTicket(ticket)
        } catch {
            environment.log.prefixed(Self.self).warning("Cancelling queue ticket failed: \(error)")
        }
    }

    @MainActor
    func exitQueue(ticket: CoreSdkClient.QueueTicket) async throws {
        environment.log.prefixed(Self.self).info("Cancel queue ticket")
        do {
            _ = try await environment.coreSdk.cancelQueueTicket(ticket)
            state = .ended(.byVisitor)
        } catch {
            throw error
        }
    }

    @MainActor
    func endEngagement() async throws {
        let requestID = UUID()
        surveyEligibility = .pendingVisitorEnd(
            requestID: requestID,
            engagement: currentEngagement
        )

        do {
            _ = try await environment.coreSdk.endEngagement()
        } catch {
            if case let .pendingVisitorEnd(pendingRequestID, _) = surveyEligibility,
               pendingRequestID == requestID {
                surveyEligibility = .unavailable
            }
            throw error
        }

        guard case let .pendingVisitorEnd(pendingRequestID, endingEngagement) = surveyEligibility,
              pendingRequestID == requestID else { return }

        if let endingEngagement,
           currentEngagement == nil || currentEngagement?.id == endingEngagement.id,
           endedEngagement?.id == endingEngagement.id {
            surveyEligibility = .eligible(endingEngagement)
        } else {
            surveyEligibility = .unavailable
        }
        state = .ended(.byVisitor)
    }

    /**
        Clean up interactor.
     
        Used to clean up:
        * Cached `endedEngagement` used for post-engagement UI decisions.
        * Survey eligibility.
        * Interactor `state`.
    */
    func cleanup(_ policy: CleanupPolicy = .clearEndedEngagement) {
        switch policy {
        case .keepEndedEngagement:
            break
        case .clearEndedEngagement:
            endedEngagement = nil
            invalidateSurveyEligibility()
        }

        state = .none
    }

    func takeSurveyEligibleEngagement() -> CoreSdkClient.Engagement? {
        guard case let .eligible(engagement) = surveyEligibility else {
            return nil
        }
        surveyEligibility = .unavailable
        return engagement
    }

    private func invalidateSurveyEligibility() {
        surveyEligibility = .unavailable
    }
}

// MARK: - Interactable

extension Interactor: CoreSdkClient.Interactable {
    var onEngagementChanged: CoreSdkClient.EngagementChangedBlock {
        return { [weak self] engagement in
            self?.performOnMain { interactor in
                interactor.currentEngagement = engagement

                if let engagement {
                    interactor.endedEngagement = engagement
                    if case let .pendingVisitorEnd(_, pendingEngagement?) = interactor.surveyEligibility,
                       pendingEngagement.id == engagement.id {
                        return
                    }
                    interactor.invalidateSurveyEligibility()
                    return
                }

                // Engagement became nil. Keep the last engagement for post-engagement UI
                // decisions when one was observed; otherwise clear all lifecycle state.
                interactor.cleanup(interactor.endedEngagement != nil ? .keepEndedEngagement : .clearEndedEngagement)
            }
        }
    }

    var onMediaUpgradeOffer: CoreSdkClient.MediaUgradeOfferBlock {
        return { [weak self] offer, answer in
            self?.notify(.upgradeOffer(offer, answer: answer))
        }
    }

    var onEngagementTransferMediaUpdate: CoreSdkClient.MediaUpdateBlock {
        return { [weak self] offer in
            self?.notify(.updateOffer(offer))
        }
    }

    var onEngagementRequest: CoreSdkClient.RequestOfferBlock {
        return { [weak self, environment] request, answer  in
            let action = Command<Bool> { agreed in
                let completion: CoreSdkClient.SuccessBlock = { _, error in
                    if let reason = error?.reason {
                        environment.log.prefixed(Self.self).warning("Answering engagement request failed: \(reason)")
                    }
                }
                let coreSdkVisitorContext: CoreSdkClient.VisitorContext? = (self?.visitorContext?.assetId)
                    .map(CoreSdkClient.VisitorContext.AssetId.init(rawValue:))
                    .map(CoreSdkClient.VisitorContext.ContextType.assetId)
                    .map(CoreSdkClient.VisitorContext.init(_:))
                answer(coreSdkVisitorContext, agreed, completion)
            }
            self?.notify(.onEngagementRequest(request, answer: action))
        }
    }

    var onEngagementTransfer: CoreSdkClient.EngagementTransferBlock {
        return { [weak self] operators in
            self?.performOnMain { interactor in
                let engagedOperator = operators?.first

                interactor.state = .engaged(engagedOperator)
                interactor.notify(.engagementTransferred(engagedOperator))
            }
        }
    }

    var onEngagementTransferring: CoreSdkClient.EngagementTransferringBlock {
        return { [weak self, environment] in
            environment.log.prefixed(Self.self).info(
                "Transfer engagement",
                function: "\(\Interactor.onEngagementTransferring)"
            )
            self?.notify(.engagementTransferring)
        }
    }

    var onLiveToSecureConversationsEngagementTransferring: CoreSdkClient.EngagementTransferringBlock {
        return { [weak self, environment] in
            environment.log.prefixed(Self.self).info(
                "Live to Secure Conversations Engagement Transfer",
                function: "\(\Interactor.onLiveToSecureConversationsEngagementTransferring)"
            )
            self?.notify(.onLiveToSecureConversationsEngagementTransferring)
        }
    }

    var onOperatorTypingStatusUpdate: CoreSdkClient.OperatorTypingStatusUpdate {
        return { [weak self] operatorTypingStatus in
            self?.notify(.typingStatusUpdated(operatorTypingStatus))
        }
    }

    var onMessagesUpdated: CoreSdkClient.MessagesUpdateBlock {
        return { [weak self] messages in
            self?.notify(.messagesUpdated(messages))
        }
    }

    var onAudioStreamAdded: CoreSdkClient.AudioStreamAddedBlock {
        return { [weak self] stream, error in
            self?.performOnMain { interactor in
                if let stream {
                    interactor.notify(.audioStreamAdded(stream))
                    interactor.currentEngagement = interactor.environment.coreSdk.getCurrentEngagement()
                } else if let error {
                    interactor.notify(.audioStreamError(error))
                }
            }
        }
    }

    var onVideoStreamAdded: CoreSdkClient.VideoStreamAddedBlock {
        return { [weak self] stream, error in
            self?.performOnMain { interactor in
                if let stream {
                    interactor.notify(.videoStreamAdded(stream))
                    interactor.currentEngagement = interactor.environment.coreSdk.getCurrentEngagement()
                } else if let error {
                    interactor.notify(.videoStreamError(error))
                }
            }
        }
    }

    func receive(message: CoreSdkClient.Message) {
        notify(.receivedMessage(message))
    }

    @MainActor
    func start() async {
        currentEngagement = environment.coreSdk.getCurrentEngagement()
        let wasEndedBeforeRequest = state.isEnded
        let operators: [CoreSdkClient.Operator]?
        do {
            operators = try await environment.coreSdk.requestEngagedOperator()
        } catch {
            environment.log.prefixed(Self.self).warning(
                "Failed to request engaged operator: \(error)"
            )
            operators = nil
        }
        // The engagement may have ended while the engaged operator was being requested.
        guard wasEndedBeforeRequest || !state.isEnded else { return }
        let engagedOperator = operators?.first
        state = .engaged(engagedOperator)
    }

    func start(engagement: CoreSdkClient.Engagement) {
        switch engagement.source {
        case .coreEngagement:
            Task { @MainActor in
               await start()
            }
        case .callVisualizer:
            Task { @MainActor in
                await start()
            }
        case .unknown(let type):
            environment.log.prefixed(Self.self).warning("Unknown engagement started (type='\(type)').")
        @unknown default:
            assertionFailure("Unexpected case in 'EngaagementSource' enum.")
        }
    }

    func end(with reason: CoreSdkClient.EngagementEndingReason) {
        // Core clears its engagement as soon as this callback returns.
        let endingEngagement = environment.coreSdk.getCurrentEngagement()
        performOnMain { interactor in
            let endReason: EndEngagementReason
            interactor.endedEngagement = endingEngagement

            switch reason {
            case .visitorHungUp:
                endReason = .byVisitor
            case .operatorHungUp, .followUp:
                endReason = .byOperator
            case .error:
                endReason = .byError
            @unknown default:
                endReason = .byError
            }

            if let endedEngagement = interactor.endedEngagement {
                interactor.surveyEligibility = .eligible(endedEngagement)
            } else {
                interactor.surveyEligibility = .unavailable
            }
            interactor.state = .ended(endReason)
        }
    }

    func fail(error: CoreSdkClient.SalemoveError) {
        // Fail is called from CoreSDK when access token expiration happens
        // and it leads to fetchQueues failure that stops queues observing
        // Also when token expires CoreSDK makes force deauthentication which
        // allows to refetch the queues without errors
        Task { [environment, queueIds] in
            do {
                _ = try await environment.queuesMonitor.fetchAndMonitorQueues(queuesIds: queueIds ?? [])
            } catch {
                environment.log.prefixed(Self.self).warning(
                    "Failed to restart queues monitoring after interactor failure: \(error)"
                )
            }
        }
        notify(.error(error))
    }
}

extension InteractorState: Equatable {
    static func == (lhs: InteractorState, rhs: InteractorState) -> Bool {
        switch (lhs, rhs) {
        case (.none, .none),
             (.enqueueing, .enqueueing),
             (.enqueued, .enqueued):
            return true

        case (.ended(let lhsReason), .ended(let rhsReason)):
            return lhsReason == rhsReason

        case (.engaged(let lhsOperator), .engaged(let rhsOperator)):
            return lhsOperator == rhsOperator

        default:
            return false
        }
    }
}

#if DEBUG
extension Interactor {
    func setCurrentEngagement(_ engagement: CoreSdkClient.Engagement?) {
        currentEngagement = engagement
    }

    func setEndedEngagement(_ engagement: CoreSdkClient.Engagement?) {
        endedEngagement = engagement
    }
}
#endif

extension Interactor {
    enum CleanupPolicy {
        /// Reset state but keep `endedEngagement` (for survey flow)
        case keepEndedEngagement
        /// Reset state and clear `endedEngagement`
        case clearEndedEngagement
    }
}
