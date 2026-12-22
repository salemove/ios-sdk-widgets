@testable import GliaWidgets
import WebKit
import XCTest

final class WebMessageCardViewTests: XCTestCase {
    private var window: UIWindow!
    private var delegate: DelegateMock!

    /// WebKit runs out of process and its first page load on a cold simulator can take
    /// several seconds on a slow CI runner. Loading one page here keeps that cost out of
    /// every test's own timeout.
    override static func setUp() {
        super.setUp()
        let warmedUp = XCTestExpectation(description: "WebKit warmed up")
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let page = CardPage(
            html: "<html><body><script>window.onload = function () { report('warm-up'); };</script></body></html>",
            window: window
        )
        page.onReport = { _ in warmedUp.fulfill() }
        page.view.startLoading()
        _ = XCTWaiter.wait(for: [warmedUp], timeout: 60)
    }

    override func setUp() {
        super.setUp()
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        delegate = DelegateMock()
    }

    override func tearDown() {
        window = nil
        delegate = nil
        super.tearDown()
    }

    func test_scriptClickOnLinkIsCancelled() {
        assertScriptClickIsCancelled(
            body: #"<a id="link" href="https://mock.mock">link</a>"#,
            click: "document.getElementById('link').click();"
        )
    }

    func test_dispatchedClickOnLinkIsCancelled() {
        assertScriptClickIsCancelled(
            body: #"<a id="link" href="https://mock.mock">link</a>"#,
            click: "document.getElementById('link').dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true }));"
        )
    }

    func test_scriptClickOnElementInsideLinkIsCancelled() {
        assertScriptClickIsCancelled(
            body: #"<a href="https://mock.mock"><span id="inner">link</span></a>"#,
            click: "document.getElementById('inner').click();"
        )
    }

    func test_scriptClickOnBlankTargetLinkIsCancelled() {
        assertScriptClickIsCancelled(
            body: #"<a id="link" target="_blank" href="https://mock.mock">link</a>"#,
            click: "document.getElementById('link').click();"
        )
    }

    func test_scriptClickOnLinkWithPatchedPreventDefaultIsCancelled() {
        assertScriptClickIsCancelled(
            body: #"<a id="link" href="https://mock.mock">link</a>"#,
            click: """
                Event.prototype.preventDefault = function () {};
                document.getElementById('link').click();
            """
        )
    }

    func test_scriptLocationChangeDoesNotSelectURL() {
        assertNavigationDoesNotSelectURL(
            body: "",
            onLoad: "location.href = 'https://mock.mock';"
        )
    }

    func test_iframeDoesNotSelectURL() {
        // The content policy blocks the frame before it becomes a navigation.
        // `WKNavigationPolicyProviderTests` covers the navigation policy for frames.
        let frameBlocked = expectation(description: "Frame blocked by the content policy")
        delegate.onSelectURL = { url in
            XCTFail("Unexpected URL selection: \(url)")
        }

        startLoading(html: """
            <html><body>
            <script>
                document.addEventListener('securitypolicyviolation', function (event) {
                    report(event.effectiveDirective);
                });
            </script>
            <iframe src="https://mock.mock"></iframe>
            </body></html>
        """, onReport: { report in
            XCTAssertEqual(report, "frame-src")
            frameBlocked.fulfill()
        })

        wait(for: [frameBlocked], timeout: Self.webViewTimeout)
    }

    func test_cardUsesNonPersistentDataStore() {
        let page = CardPage(html: "", window: window)

        XCTAssertFalse(page.view.webView.configuration.websiteDataStore.isPersistent)
    }

    func test_cardIsReleasedWhenRemoved() {
        weak var view: WebMessageCardView?
        autoreleasepool {
            let card = WebMessageCardView(
                policyProvider: .customResponseCard,
                contentPolicy: .init(allowedHosts: []),
                message: .init(chatMessage: .mock()),
                metadata: .init(html: ""),
                environment: .mock()
            )
            window.addSubview(card)
            card.startLoading()
            view = card
            card.removeFromSuperview()
        }
        let released = expectation(
            for: NSPredicate { _, _ in view == nil },
            evaluatedWith: nil
        )
        wait(for: [released], timeout: Self.webViewTimeout)
    }
}

private extension WebMessageCardViewTests {
    /// WebKit runs out of process, so the first page load on a cold simulator can take several seconds.
    /// Every wait below ends as soon as its expectation is fulfilled, so a generous timeout costs nothing.
    static let webViewTimeout: TimeInterval = 10
    static let mockHost = "mock.mock"
    static let defaultPreventedReport = "defaultPrevented:"

    /// The link click guard runs on `window` in the capture phase, so a page listener
    /// on `document` observes `defaultPrevented` after the guard has made its decision.
    func assertScriptClickIsCancelled(
        body: String,
        click: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let clickObserved = expectation(description: "Click observed by page script")
        delegate.onSelectURL = { url in
            XCTFail("Unexpected URL selection: \(url)", file: file, line: line)
        }

        startLoading(html: """
            <html><body>
            \(body)
            <script>
                window.onload = function () {
                    document.addEventListener('click', function (event) {
                        report('\(Self.defaultPreventedReport)' + event.defaultPrevented);
                    }, true);
                    \(click)
                };
            </script>
            </body></html>
        """, onReport: { report in
            XCTAssertEqual(report, Self.defaultPreventedReport + "true", file: file, line: line)
            clickObserved.fulfill()
        })

        wait(for: [clickObserved], timeout: Self.webViewTimeout)
    }

    /// Navigations that are not clicks bypass the guard and reach the navigation policy,
    /// so the policy decision for the mock host is the signal that the card handled them.
    func assertNavigationDoesNotSelectURL(
        body: String,
        onLoad: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let policyDecided = expectation(description: "Navigation policy decided for mock host")
        let policyProvider = WKNavigationPolicyProvider { request in
            let result = WKNavigationPolicyProvider.customResponseCard.policy(request)
            guard request.url.host == Self.mockHost else { return result }
            XCTAssertEqual(result.policy, .cancel, file: file, line: line)
            XCTAssertFalse(result.shouldHandleUrlSelection, file: file, line: line)
            policyDecided.fulfill()
            return result
        }
        delegate.onSelectURL = { url in
            XCTFail("Unexpected URL selection: \(url)", file: file, line: line)
        }

        startLoading(
            html: """
                <html><body>
                \(body)
                <script>window.onload = function () { \(onLoad) };</script>
                </body></html>
            """,
            policyProvider: policyProvider
        )

        wait(for: [policyDecided], timeout: Self.webViewTimeout)
    }

    func startLoading(
        html: String,
        policyProvider: WKNavigationPolicyProvider = .customResponseCard,
        onReport: @escaping (String) -> Void = { _ in }
    ) {
        let page = CardPage(html: html, window: window, policyProvider: policyProvider)
        page.view.delegate = delegate
        page.onReport = onReport
        page.view.startLoading()
    }
}

private final class DelegateMock: WebMessageCardViewDelegate {
    var onMobileAction: (String) -> Void = { _ in }
    var onSelectURL: (URL) -> Void = { _ in }

    func viewDidUpdateHeight(
        _ view: WebMessageCardView,
        height: CGFloat,
        for messageId: MessageRenderer.Message.Identifier
    ) {}

    func didSelectCustomCardOption(
        _ view: WebMessageCardView,
        selectedOption: HtmlMetadata.Option,
        for messageId: MessageRenderer.Message.Identifier
    ) {}

    func didCallMobileAction(_ view: WebMessageCardView, action: String) {
        onMobileAction(action)
    }

    func didSelectURL(_ view: WebMessageCardView, url: URL) {
        onSelectURL(url)
    }
}

/// Card in a window whose page scripts can call `report(text)`.
///
/// The bridge ignores calls without visitor input, so page scripts report test results here instead.
final class CardPage: NSObject, WKScriptMessageHandler {
    private static let reportHandlerName = "testReport"

    let view: WebMessageCardView
    var onReport: (String) -> Void = { _ in }

    init(
        html: String,
        window: UIWindow,
        policyProvider: WKNavigationPolicyProvider = .customResponseCard,
        allowedHosts: [String] = [],
        environment: WebMessageCardView.Environment = .mock()
    ) {
        view = WebMessageCardView(
            policyProvider: policyProvider,
            contentPolicy: .init(allowedHosts: allowedHosts),
            message: .init(chatMessage: .mock()),
            metadata: .init(html: html),
            environment: environment
        )
        super.init()
        let userContentController = view.webView.configuration.userContentController
        userContentController.add(self, name: Self.reportHandlerName)
        userContentController.addUserScript(WKUserScript(
            source: """
                function report(text) {
                    window.webkit.messageHandlers.\(Self.reportHandlerName).postMessage(String(text));
                }
            """,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        ))
        view.frame = window.bounds
        window.addSubview(view)
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard let text = message.body as? String else { return }
        onReport(text)
    }
}
