@testable import GliaWidgets
import XCTest

final class SurveyInputQuestionViewTests: XCTestCase {
    @MainActor
    func test_textTypedFasterThanTheScreenRedrawsIsKeptAndSubmitted() async throws {
        let survey: CoreSdkClient.Survey = try .mock(questions: [[
            "id": "question-id",
            "name": "mock",
            "text": "mock",
            "type": "text",
            "required": true,
            "siteId": "mock",
            "createdAt": 0,
            "updatedAt": 0
        ]])
        var answers: [CoreSdkClient.Survey.Answer] = []
        let viewController = Survey.ViewController(viewFactory: .mock(), environment: .mock())
        viewController.props = .live(
            sdkSurvey: survey,
            engagementId: "engagement-id",
            submitSurveyAnswer: { submitted, _, _ in answers = submitted },
            cancel: {},
            endEditing: {},
            updateProps: { [weak viewController] in viewController?.props = $0 },
            completion: {}
        )
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        defer { window.isHidden = true }
        window.rootViewController = viewController
        window.makeKeyAndVisible()
        window.layoutIfNeeded()
        let textView = try XCTUnwrap(textView(in: viewController.view))

        // Nothing lets the screen redraw between the characters.
        "survey check 1".forEach { textView.insertText(String($0)) }
        window.layoutIfNeeded()
        await viewController.props.submit(viewController.props)

        XCTAssertEqual(textView.text, "survey check 1")
        XCTAssertEqual(textView.selectedRange, NSRange(location: 14, length: 0))
        XCTAssertEqual(answers.map(\.questionId), ["question-id"])
        guard case .string("survey check 1") = answers.first?.response else {
            return XCTFail("Unexpected answer: \(String(describing: answers.first?.response))")
        }
    }
}

private extension SurveyInputQuestionViewTests {
    func textView(in view: UIView) -> UITextView? {
        view as? UITextView ?? view.subviews.lazy.compactMap { self.textView(in: $0) }.first
    }
}
