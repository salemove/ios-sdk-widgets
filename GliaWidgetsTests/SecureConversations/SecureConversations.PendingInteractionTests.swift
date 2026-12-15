@_spi(GliaWidgets) internal import GliaCoreSDK
@testable import GliaWidgets
import Combine
import XCTest

final class SecureConversationsPendingInteractionTests: XCTestCase {
    func test_initThrowsWhenPendingStatusObservationCannotStart() {
        var environment = SecureConversations.PendingInteraction.Environment.mock
        environment.pendingSecureConversationStatusStream = {
            throw TestError.subscriptionUnavailable
        }

        XCTAssertThrowsError(
            try SecureConversations.PendingInteraction(environment: environment)
        ) { error in
            guard let error = error as? SecureConversations.PendingInteraction.Error else {
                return XCTFail("Unexpected error: \(error)")
            }
            guard case .subscriptionFailure(.pendingStatus) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func test_initThrowsWhenUnreadCountObservationCannotStart() {
        var environment = SecureConversations.PendingInteraction.Environment.mock
        environment.unreadMessageCountStream = {
            throw TestError.subscriptionUnavailable
        }

        XCTAssertThrowsError(
            try SecureConversations.PendingInteraction(environment: environment)
        ) { error in
            guard let error = error as? SecureConversations.PendingInteraction.Error else {
                return XCTFail("Unexpected error: \(error)")
            }
            guard case .subscriptionFailure(.unreadMessageCount) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func test_pendingStatusMakesInteractionPending() async throws {
        let pending = try await makePendingInteraction(pendingStatuses: [true])
        XCTAssertTrue(pending.hasPendingInteraction)

        let notPendingAnymore = try await makePendingInteraction(pendingStatuses: [true, false])
        XCTAssertFalse(notPendingAnymore.hasPendingInteraction)
    }

    func test_unreadMessagesMakeInteractionPending() async throws {
        let unread = try await makePendingInteraction(unreadCounts: [1])
        XCTAssertTrue(unread.hasPendingInteraction)

        let readAgain = try await makePendingInteraction(unreadCounts: [1, 0])
        XCTAssertFalse(readAgain.hasPendingInteraction)

        let unknownCount = try await makePendingInteraction(unreadCounts: [1, nil])
        XCTAssertFalse(unknownCount.hasPendingInteraction)
    }

    func test_transferredSecureConversationMakesInteractionPending() async throws {
        let interactor = Interactor.mock()
        interactor.state = .none
        let pendingInteraction = try await makePendingInteraction(interactor: interactor)
        XCTAssertFalse(pendingInteraction.hasPendingInteraction)

        interactor.setCurrentEngagement(.mock(status: .transferring, capabilities: .init(text: true)))
        XCTAssertTrue(pendingInteraction.hasPendingInteraction)
        interactor.setCurrentEngagement(nil)
        XCTAssertFalse(pendingInteraction.hasPendingInteraction)
    }

    func test_ongoingOrEnqueueingEngagementHidesPendingInteraction() async throws {
        let interactor = Interactor.mock()
        interactor.state = .none
        let pendingInteraction = try await makePendingInteraction(pendingStatuses: [true], interactor: interactor)
        XCTAssertTrue(pendingInteraction.hasPendingInteraction)

        interactor.setCurrentEngagement(.mock(engagedOperator: .mock(), status: .engaged))
        XCTAssertFalse(pendingInteraction.hasPendingInteraction)
        interactor.setCurrentEngagement(nil)
        XCTAssertTrue(pendingInteraction.hasPendingInteraction)

        interactor.state = .enqueueing(.audioCall)
        XCTAssertFalse(pendingInteraction.hasPendingInteraction)
        interactor.state = .none
        XCTAssertTrue(pendingInteraction.hasPendingInteraction)
    }

    // Stream values are applied on the main actor, so none can arrive
    // before this test starts waiting for the stream to end.
    @MainActor
    func test_pendingStatusIsResolvedByFirstValue() async throws {
        var environment = SecureConversations.PendingInteraction.Environment.failing
        environment.pendingSecureConversationStatusStream = { Self.stream(yielding: [false]) }
        environment.unreadMessageCountStream = { Self.stream(yielding: []) }
        environment.interactorPublisher = .mock(.mock())

        let pendingInteraction = try SecureConversations.PendingInteraction(environment: environment)
        XCTAssertFalse(pendingInteraction.isPendingStatusResolved)
        var resolvedUpdates: [Bool] = []
        let cancellable = pendingInteraction.$isPendingStatusResolved.sink { resolvedUpdates.append($0) }
        await pendingInteraction.pendingStatusTask?.value

        // `false` from Core is an answer too, unlike the initial `false`:
        // the status is resolved by the value, and once more by the end of the stream.
        XCTAssertEqual(resolvedUpdates, [false, true, true])
        XCTAssertFalse(pendingInteraction.pendingStatus)
        cancellable.cancel()
    }

    func test_pendingStatusIsResolvedWhenStreamEndsWithoutValue() async throws {
        let pendingInteraction = try await makePendingInteraction()

        XCTAssertTrue(pendingInteraction.isPendingStatusResolved)
        XCTAssertFalse(pendingInteraction.pendingStatus)
    }

    func test_pendingStatusIsResolvedAsNotPendingWhenStreamFails() async throws {
        var environment = SecureConversations.PendingInteraction.Environment.failing
        environment.pendingSecureConversationStatusStream = {
            AsyncThrowingStream { continuation in
                continuation.yield(true)
                continuation.finish(throwing: TestError.subscriptionUnavailable)
            }
        }
        environment.unreadMessageCountStream = { Self.stream(yielding: []) }
        environment.interactorPublisher = .mock(.mock())

        let pendingInteraction = try SecureConversations.PendingInteraction(environment: environment)
        await pendingInteraction.pendingStatusTask?.value

        XCTAssertTrue(pendingInteraction.isPendingStatusResolved)
        XCTAssertFalse(pendingInteraction.pendingStatus)
        XCTAssertFalse(pendingInteraction.hasPendingInteraction)
    }

    func test_unreadCountIsResetWhenStreamFails() async throws {
        var environment = SecureConversations.PendingInteraction.Environment.failing
        environment.pendingSecureConversationStatusStream = { Self.stream(yielding: []) }
        environment.unreadMessageCountStream = {
            AsyncThrowingStream { continuation in
                continuation.yield(3)
                continuation.finish(throwing: TestError.subscriptionUnavailable)
            }
        }
        environment.interactorPublisher = .mock(.mock())

        let pendingInteraction = try SecureConversations.PendingInteraction(environment: environment)
        await pendingInteraction.unreadMessageCountTask?.value

        XCTAssertEqual(pendingInteraction.unreadMessageCount, 0)
        XCTAssertFalse(pendingInteraction.hasPendingInteraction)
    }

    func test_observationsAreCancelledOnDeinit() async throws {
        let pendingObservationStarted = expectation(description: "Pending status observation started")
        let unreadCountObservationStarted = expectation(description: "Unread count observation started")
        let pendingObservationCancelled = expectation(description: "Pending status observation cancelled")
        let unreadCountObservationCancelled = expectation(description: "Unread count observation cancelled")
        let pendingStream = AsyncThrowingStream<Bool, Swift.Error> { continuation in
            continuation.onTermination = { termination in
                guard case .cancelled = termination else { return }
                pendingObservationCancelled.fulfill()
            }
        }
        let unreadCountStream = AsyncThrowingStream<Int?, Swift.Error> { continuation in
            continuation.onTermination = { termination in
                guard case .cancelled = termination else { return }
                unreadCountObservationCancelled.fulfill()
            }
        }
        var environment = SecureConversations.PendingInteraction.Environment.failing
        environment.pendingSecureConversationStatusStream = {
            pendingObservationStarted.fulfill()
            return pendingStream
        }
        environment.unreadMessageCountStream = {
            unreadCountObservationStarted.fulfill()
            return unreadCountStream
        }
        environment.interactorPublisher = .mock(.mock())
        var pendingInteraction: SecureConversations.PendingInteraction? = try .init(environment: environment)
        weak var weakPendingInteraction = pendingInteraction

        await fulfillment(
            of: [pendingObservationStarted, unreadCountObservationStarted],
            timeout: 1
        )
        pendingInteraction = nil

        await fulfillment(
            of: [pendingObservationCancelled, unreadCountObservationCancelled],
            timeout: 1
        )
        XCTAssertNil(weakPendingInteraction)
    }
}

private extension SecureConversationsPendingInteractionTests {
    enum TestError: Error {
        case subscriptionUnavailable
    }

    static func stream<Value>(yielding values: [Value]) -> AsyncThrowingStream<Value, Swift.Error> {
        AsyncThrowingStream { continuation in
            values.forEach { continuation.yield($0) }
            continuation.finish()
        }
    }

    /// Creates a pending interaction whose streams deliver the given values and end,
    /// and returns it once both streams have been read to the end.
    func makePendingInteraction(
        pendingStatuses: [Bool] = [],
        unreadCounts: [Int?] = [],
        interactor: Interactor = .mock()
    ) async throws -> SecureConversations.PendingInteraction {
        var environment = SecureConversations.PendingInteraction.Environment.failing
        environment.pendingSecureConversationStatusStream = { Self.stream(yielding: pendingStatuses) }
        environment.unreadMessageCountStream = { Self.stream(yielding: unreadCounts) }
        environment.interactorPublisher = Just(interactor).eraseToAnyPublisher()
        let pendingInteraction = try SecureConversations.PendingInteraction(environment: environment)
        await pendingInteraction.pendingStatusTask?.value
        await pendingInteraction.unreadMessageCountTask?.value
        return pendingInteraction
    }
}
