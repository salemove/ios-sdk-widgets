import Combine
import Foundation
import GliaWidgets
// The public GliaWidgets API reports when the engagement screen opens and closes,
// but not when an operator accepts. Core's Widgets SPI answers that, and is only
// read here, by the test app, to drive the harness markers.
@_spi(GliaWidgets) import GliaCoreSDK

/// Derives `HarnessEngagementState` from `Glia.onEvent` and Core's current engagement.
@MainActor
final class EngagementStateTracker: ObservableObject {
    @Published private(set) var state: HarnessEngagementState = .unconfigured

    private var inputs = HarnessEngagementState.Inputs(
        isConfigured: false,
        presentedKind: nil,
        hasOperatorEngagement: false,
        hadOperatorEngagement: false,
        hasEnded: false
    ) {
        didSet {
            let newState = HarnessEngagementState(inputs)
            if newState != state {
                state = newState
            }
            updatePolling()
        }
    }

    private let hasOperatorEngagement: () -> Bool
    private let currentEngagementKind: () -> EngagementKind
    private let pollInterval: TimeInterval
    private var pollTimer: Timer?

    init(
        hasOperatorEngagement: @escaping () -> Bool = { GliaCore.sharedInstanceForWidgets.getCurrentEngagementForWidgets() != nil },
        currentEngagementKind: @escaping () -> EngagementKind = { Glia.sharedInstance.engagement },
        pollInterval: TimeInterval = 0.5
    ) {
        self.hasOperatorEngagement = hasOperatorEngagement
        self.currentEngagementKind = currentEngagementKind
        self.pollInterval = pollInterval
    }

    func setConfigured(_ isConfigured: Bool) {
        inputs.isConfigured = isConfigured
    }

    func handle(_ event: GliaEvent) {
        switch event {
        case .started:
            let isEngaged = hasOperatorEngagement()
            inputs = .init(
                isConfigured: inputs.isConfigured,
                presentedKind: currentEngagementKind(),
                hasOperatorEngagement: isEngaged,
                hadOperatorEngagement: isEngaged,
                hasEnded: false
            )
        case .engagementChanged(.none):
            // The SDK closes the engagement screen; `.ended` follows when an engagement took place.
            inputs.presentedKind = nil
            inputs.hasEnded = inputs.hasEnded || inputs.hadOperatorEngagement
        case let .engagementChanged(kind):
            inputs.presentedKind = kind
        case .ended:
            // The SDK also sends `.ended` when the visitor leaves the queue.
            inputs.presentedKind = nil
            inputs.hasOperatorEngagement = false
            inputs.hasEnded = inputs.hasEnded || inputs.hadOperatorEngagement
        case .minimized, .maximized:
            break
        @unknown default:
            break
        }
        refreshOperatorEngagement()
    }

    /// Forgets an ended engagement, so the state falls back to `idle` or `unconfigured`.
    func reset() {
        inputs.presentedKind = nil
        inputs.hasOperatorEngagement = false
        inputs.hadOperatorEngagement = false
        inputs.hasEnded = false
    }

    func refreshOperatorEngagement() {
        guard inputs.presentedKind != nil else { return }
        let isEngaged = hasOperatorEngagement()
        guard isEngaged != inputs.hasOperatorEngagement else { return }
        inputs.hasOperatorEngagement = isEngaged
        if isEngaged {
            inputs.hadOperatorEngagement = true
        }
    }

    private func updatePolling() {
        let shouldPoll = inputs.presentedKind != nil
        guard shouldPoll != (pollTimer != nil) else { return }

        guard shouldPoll else {
            pollTimer?.invalidate()
            pollTimer = nil
            return
        }

        pollTimer = Timer.scheduledTimer(withTimeInterval: pollInterval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshOperatorEngagement()
            }
        }
    }
}
