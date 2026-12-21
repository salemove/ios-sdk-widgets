@testable import GliaTestApp
import XCTest

@MainActor
final class SessionDeeplinkHandlerTests: XCTestCase {
    func test_clearRequestsClearingTheSession() throws {
        let actions = DeeplinkActionsMock()
        let handler = SessionDeeplinkHandler(context: .mock(actions: actions))

        let result = try handle("glia://session/clear", with: handler)

        XCTAssertTrue(result)
        XCTAssertEqual(actions.calls, [.requestClearSession])
    }

    func test_unknownPathIsNotHandled() throws {
        let actions = DeeplinkActionsMock()
        let handler = SessionDeeplinkHandler(context: .mock(actions: actions))

        let result = try handle("glia://session/reset", with: handler)

        XCTAssertFalse(result)
        XCTAssertEqual(actions.calls, [])
    }
}
