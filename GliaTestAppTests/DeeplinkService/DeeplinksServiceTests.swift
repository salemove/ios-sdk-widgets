@testable import GliaTestApp
import XCTest

@MainActor
final class DeeplinksServiceTests: XCTestCase {
    func test_harnessHostsAreRoutedToTheirHandlers() throws {
        let actions = DeeplinkActionsMock()
        let service = DeeplinksService(
            context: .mock(actions: actions),
            handlers: [
                .engagement: EngagementDeeplinkHandler.self,
                .session: SessionDeeplinkHandler.self,
                .auth: AuthenticationDeeplinkHandler.self
            ]
        )

        XCTAssertTrue(service.openUrl(try XCTUnwrap(URL(string: "glia://engagement/start?kind=chat"))))
        XCTAssertTrue(service.openUrl(try XCTUnwrap(URL(string: "glia://engagement/end"))))
        XCTAssertTrue(service.openUrl(try XCTUnwrap(URL(string: "glia://session/clear"))))
        XCTAssertTrue(service.openUrl(try XCTUnwrap(URL(string: "glia://auth/authenticate?token=abc"))))
        XCTAssertTrue(service.openUrl(try XCTUnwrap(URL(string: "glia://auth/deauthenticate"))))

        XCTAssertEqual(actions.calls, [
            .startEngagement(.chat),
            .requestEndEngagement,
            .requestClearSession,
            .authenticateVisitor("abc"),
            .deauthenticateVisitor
        ])
    }

    func test_unknownHostIsNotHandled() throws {
        let actions = DeeplinkActionsMock()
        let service = DeeplinksService(
            context: .mock(actions: actions),
            handlers: [.engagement: EngagementDeeplinkHandler.self]
        )

        XCTAssertFalse(service.openUrl(try XCTUnwrap(URL(string: "glia://unknown/start?kind=chat"))))
        XCTAssertFalse(service.openUrl(try XCTUnwrap(URL(string: "glia://session/clear"))))
        XCTAssertEqual(actions.calls, [])
    }
}
