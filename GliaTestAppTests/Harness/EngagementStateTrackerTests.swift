@testable import GliaTestApp
import GliaWidgets
import XCTest

@MainActor
final class EngagementStateTrackerTests: XCTestCase {
    private var hasOperatorEngagement = false
    private var currentKind: EngagementKind = .none

    func test_stateBeforeConfigurationIsUnconfigured() {
        let tracker = makeTracker()

        XCTAssertEqual(tracker.state, .unconfigured)

        tracker.setConfigured(true)

        XCTAssertEqual(tracker.state, .idle)
    }

    func test_chatGoesFromQueuedToEngagedToEnded() {
        let tracker = makeTracker()
        tracker.setConfigured(true)

        currentKind = .chat
        tracker.handle(.started)
        XCTAssertEqual(tracker.state, .queued)

        hasOperatorEngagement = true
        tracker.refreshOperatorEngagement()
        XCTAssertEqual(tracker.state, .engagedChat)

        hasOperatorEngagement = false
        tracker.refreshOperatorEngagement()
        XCTAssertEqual(tracker.state, .ended)

        tracker.handle(.engagementChanged(.none))
        XCTAssertEqual(tracker.state, .ended)
        tracker.handle(.ended)
        XCTAssertEqual(tracker.state, .ended)

        tracker.reset()
        XCTAssertEqual(tracker.state, .idle)
    }

    func test_leavingTheQueueReturnsToIdle() {
        let tracker = makeTracker()
        tracker.setConfigured(true)
        currentKind = .audioCall
        tracker.handle(.started)
        XCTAssertEqual(tracker.state, .queued)

        tracker.handle(.minimized)
        tracker.handle(.engagementChanged(.none))
        tracker.handle(.ended)

        XCTAssertEqual(tracker.state, .idle)
    }

    func test_mediaUpgradeChangesEngagedKind() {
        let tracker = makeTracker()
        tracker.setConfigured(true)
        currentKind = .chat
        hasOperatorEngagement = true
        tracker.handle(.started)
        XCTAssertEqual(tracker.state, .engagedChat)

        tracker.handle(.engagementChanged(.videoCall))
        XCTAssertEqual(tracker.state, .engagedVideo)

        tracker.handle(.engagementChanged(.audioCall))
        XCTAssertEqual(tracker.state, .engagedAudio)
    }

    func test_secureMessagingWithoutOperatorIsSecureMessaging() {
        let tracker = makeTracker()
        tracker.setConfigured(true)
        currentKind = .messaging(.welcome)

        tracker.handle(.started)

        XCTAssertEqual(tracker.state, .secureMessaging)
    }

    func test_newEngagementClearsEndedState() {
        let tracker = makeTracker()
        tracker.setConfigured(true)
        currentKind = .chat
        tracker.handle(.started)
        hasOperatorEngagement = true
        tracker.refreshOperatorEngagement()
        hasOperatorEngagement = false
        tracker.handle(.ended)
        XCTAssertEqual(tracker.state, .ended)

        currentKind = .videoCall
        tracker.handle(.started)

        XCTAssertEqual(tracker.state, .queued)
    }
}

private extension EngagementStateTrackerTests {
    func makeTracker() -> EngagementStateTracker {
        EngagementStateTracker(
            hasOperatorEngagement: { [weak self] in self?.hasOperatorEngagement ?? false },
            currentEngagementKind: { [weak self] in self?.currentKind ?? .none },
            pollInterval: 60
        )
    }
}
