@testable import GliaTestApp
import XCTest

@MainActor
final class AuthenticationDeeplinkHandlerTests: XCTestCase {
    func test_authenticatePassesTheToken() throws {
        let actions = DeeplinkActionsMock()
        let handler = AuthenticationDeeplinkHandler(context: .mock(actions: actions))

        let result = try handle("glia://auth/authenticate?token=header.payload.signature", with: handler)

        XCTAssertTrue(result)
        XCTAssertEqual(actions.calls, [.authenticateVisitor("header.payload.signature")])
    }

    func test_authenticateWithoutTokenFails() throws {
        for urlString in ["glia://auth/authenticate", "glia://auth/authenticate?token="] {
            let actions = DeeplinkActionsMock()
            let handler = AuthenticationDeeplinkHandler(context: .mock(actions: actions))

            let result = try handle(urlString, with: handler)

            XCTAssertFalse(result, urlString)
            XCTAssertEqual(actions.calls, [.reportDeeplinkFailure("authenticate_missing_token")], urlString)
        }
    }

    func test_deauthenticateRequestsDeauthentication() throws {
        let actions = DeeplinkActionsMock()
        let handler = AuthenticationDeeplinkHandler(context: .mock(actions: actions))

        let result = try handle("glia://auth/deauthenticate", with: handler)

        XCTAssertTrue(result)
        XCTAssertEqual(actions.calls, [.deauthenticateVisitor])
    }

    func test_unknownPathIsNotHandled() throws {
        let actions = DeeplinkActionsMock()
        let handler = AuthenticationDeeplinkHandler(context: .mock(actions: actions))

        let result = try handle("glia://auth/refresh?token=abc", with: handler)

        XCTAssertFalse(result)
        XCTAssertEqual(actions.calls, [])
    }
}
