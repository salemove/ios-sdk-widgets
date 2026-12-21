@testable import GliaTestApp
import XCTest

@MainActor
final class EngagementDeeplinkHandlerTests: XCTestCase {
    func test_startWithEachKindStartsThatEngagement() throws {
        let cases: [(String, DeeplinkEngagementKind)] = [
            ("chat", .chat),
            ("audio", .audio),
            ("video", .video),
            ("secure_messaging", .secureMessaging)
        ]

        for (kindValue, kind) in cases {
            let actions = DeeplinkActionsMock()
            let handler = EngagementDeeplinkHandler(context: .mock(actions: actions))

            let result = try handle("glia://engagement/start?kind=\(kindValue)", with: handler)

            XCTAssertTrue(result, kindValue)
            XCTAssertEqual(actions.calls, [.startEngagement(kind)], kindValue)
        }
    }

    func test_startWithUnknownKindFailsWithoutStarting() throws {
        let actions = DeeplinkActionsMock()
        let handler = EngagementDeeplinkHandler(context: .mock(actions: actions))

        let result = try handle("glia://engagement/start?kind=fax", with: handler)

        XCTAssertFalse(result)
        XCTAssertEqual(actions.calls, [.reportDeeplinkFailure("engagement_start_invalid_kind")])
    }

    func test_startWithoutKindFailsWithoutStarting() throws {
        let actions = DeeplinkActionsMock()
        let handler = EngagementDeeplinkHandler(context: .mock(actions: actions))

        let result = try handle("glia://engagement/start", with: handler)

        XCTAssertFalse(result)
        XCTAssertEqual(actions.calls, [.reportDeeplinkFailure("engagement_start_invalid_kind")])
    }

    func test_endRequestsEndingTheEngagement() throws {
        let actions = DeeplinkActionsMock()
        let handler = EngagementDeeplinkHandler(context: .mock(actions: actions))

        let result = try handle("glia://engagement/end", with: handler)

        XCTAssertTrue(result)
        XCTAssertEqual(actions.calls, [.requestEndEngagement])
    }

    func test_unknownPathIsNotHandled() throws {
        let actions = DeeplinkActionsMock()
        let handler = EngagementDeeplinkHandler(context: .mock(actions: actions))

        let result = try handle("glia://engagement/pause", with: handler)

        XCTAssertFalse(result)
        XCTAssertEqual(actions.calls, [])
    }
}
