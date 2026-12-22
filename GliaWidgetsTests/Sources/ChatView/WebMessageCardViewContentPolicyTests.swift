@testable import GliaWidgets
import Network
import WebKit
import XCTest

final class WebMessageCardViewContentPolicyTests: XCTestCase {
    private typealias ContentPolicy = WebMessageCardView.ContentPolicy

    private static let basePolicy = "default-src 'none'; style-src 'unsafe-inline'; script-src 'unsafe-inline'; img-src data:"
    private static let webViewTimeout: TimeInterval = 30

    private var window: UIWindow!

    override func setUp() {
        super.setUp()
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
    }

    override func tearDown() {
        window = nil
        super.tearDown()
    }

    // MARK: - Policy text

    func test_policyWithoutAllowedHosts() {
        XCTAssertEqual(ContentPolicy(allowedHosts: []).value, Self.basePolicy)
    }

    func test_policyWithAllowedHosts() {
        XCTAssertEqual(
            ContentPolicy(allowedHosts: ["images.mock.mock", "API.mock.mock"]).value,
            Self.basePolicy + " https://images.mock.mock https://api.mock.mock; connect-src https://images.mock.mock https://api.mock.mock"
        )
    }

    func test_invalidHostsAreIgnored() {
        let invalidHosts = [
            "", " ", "*", "*.mock.mock", "https://mock.mock", "mock.mock/path", "mock.mock:8080", "mock.mock;",
            "mock.mock; script-src *", "mock.mock *", "mock.mock\n", "'self'", "\"><script>", ".mock", "mock.", "-mock", "mock-", "möck.mock"
        ]
        XCTAssertEqual(ContentPolicy(allowedHosts: invalidHosts).value, Self.basePolicy)
    }

    // MARK: - Position in the card HTML

    func test_policyComesFirstWithoutDoctype() {
        let meta = metaTag
        for html in ["", "<p>card</p>", "<html><head></head></html>", "<!--><script></script>--><!DOCTYPE html>", "<!DOCTYPE html"] {
            XCTAssertEqual(ContentPolicy(allowedHosts: []).applied(to: html), meta + html)
        }
    }

    func test_policyFollowsLeadingDoctype() {
        for doctype in ["<!DOCTYPE html>", " \n\t<!doctype HTML>", #"<!DOCTYPE html PUBLIC "-//W3C//DTD XHTML 1.0 Strict//EN">"#] {
            XCTAssertEqual(
                ContentPolicy(allowedHosts: []).applied(to: doctype + "<html></html>"),
                doctype + metaTag + "<html></html>"
            )
        }
    }

    func test_combiningCharacterAfterDoctypeDoesNotMovePolicy() {
        let result = ContentPolicy(allowedHosts: []).applied(to: "<!DOCTYPE html>\u{338}<script></script>")
        let expected = "<!DOCTYPE html>" + metaTag + "\u{338}<script></script>"

        XCTAssertEqual(Array(result.unicodeScalars), Array(expected.unicodeScalars))
    }

    // MARK: - In the web view

    func test_cardRequestsNothingFromNetwork() throws {
        let server = try RequestRecorder()
        let paths: Set<String> = ["/script.js", "/image.png", "/style.css", "/frame.html", "/request"]
        let html = remoteContentHTML(origin: "http://127.0.0.1:\(server.port)")

        // Without the policy every request arrives, so the server and the page do work.
        let allRequested = expectation(description: "Server received every request")
        server.onRequest = { received in
            if received.isSuperset(of: paths) { allRequested.fulfill() }
        }
        let plainWebView = WKWebView(frame: window.bounds)
        window.addSubview(plainWebView)
        plainWebView.loadHTMLString(html, baseURL: nil)
        wait(for: [allRequested], timeout: Self.webViewTimeout)
        plainWebView.removeFromSuperview()

        server.reset()
        let violations = loadAndCollectViolations(html: html, count: paths.count)
        XCTAssertEqual(violations.count, paths.count)
        XCTAssertEqual(server.received, [])
    }

    func test_allowedHostOpensOnlyImagesAndRequests() {
        let violations = loadAndCollectViolations(
            html: """
                <!DOCTYPE html><html><head>\(Self.violationReporter)</head><body>
                <img src="https://allowed.mock/image.png">
                <script>fetch('https://allowed.mock/request').catch(function () {});</script>
                <img src="http://allowed.mock/insecure.png">
                <img src="https://other.mock/image.png">
                <script>fetch('https://other.mock/request').catch(function () {});</script>
                <script src="https://allowed.mock/script.js"></script>
                <link rel="stylesheet" href="https://allowed.mock/style.css">
                <iframe src="https://allowed.mock/frame.html"></iframe>
                </body></html>
            """,
            count: 6,
            allowedHosts: ["allowed.mock"]
        )

        XCTAssertEqual(violations.filter { $0.hasPrefix("img-src") }.count, 2, "\(violations)")
        XCTAssertEqual(violations.filter { $0.hasPrefix("connect-src") }.count, 1, "\(violations)")
        XCTAssertFalse(violations.contains { $0.hasPrefix("img-src https://allowed.mock") }, "\(violations)")
        XCTAssertFalse(violations.contains { $0.hasPrefix("connect-src https://allowed.mock") }, "\(violations)")
        XCTAssertEqual(violations.count, 6, "\(violations)")
    }

    func test_inlineContentWorksAndKeepsHeight() {
        for doctype in ["", "<!DOCTYPE html>"] {
            let html = """
                \(doctype)<html><head><style>#box { height: 123px; }</style></head><body>
                <div id="box" style="width: 45px">text</div><p>paragraph</p>
                <img id="image" src="data:image/gif;base64,R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7">
                <script>
                    function measure() {
                        var box = document.getElementById('box');
                        return [document.compatMode, box.offsetWidth, box.offsetHeight,
                            document.getElementById('image').naturalWidth, document.body.scrollHeight].join();
                    }
                </script>
                </body></html>
            """
            let card = CardPage(html: html, window: window)
            let withPolicy = measure(card.view.webView) { card.view.startLoading() }

            let unprotected = CardPage(html: "", window: window)
            let withoutPolicy = measure(unprotected.view.webView) {
                unprotected.view.webView.loadHTMLString(html, baseURL: nil)
            }

            XCTAssertEqual(withPolicy, withoutPolicy)
            XCTAssertTrue(withPolicy.hasPrefix(doctype.isEmpty ? "BackCompat,45,123,1," : "CSS1Compat,45,123,1,"), withPolicy)
        }
    }
}

private extension WebMessageCardViewContentPolicyTests {
    static let violationReporter = """
        <script>
            document.addEventListener('securitypolicyviolation', function (event) {
                report(event.effectiveDirective + ' ' + event.blockedURI);
            });
        </script>
    """

    var metaTag: String {
        "<meta http-equiv=\"Content-Security-Policy\" content=\"\(Self.basePolicy)\">"
    }

    func remoteContentHTML(origin: String) -> String {
        """
        <!DOCTYPE html><html><head>\(Self.violationReporter)</head><body>
        <script src="\(origin)/script.js"></script>
        <img src="\(origin)/image.png">
        <link rel="stylesheet" href="\(origin)/style.css">
        <iframe src="\(origin)/frame.html"></iframe>
        <script>fetch('\(origin)/request').catch(function () {});</script>
        </body></html>
        """
    }

    func loadAndCollectViolations(html: String, count: Int, allowedHosts: [String] = []) -> [String] {
        let page = CardPage(html: html, window: window, allowedHosts: allowedHosts)
        let allReported = expectation(description: "Page reported \(count) violations")
        var violations: [String] = []
        page.onReport = { report in
            violations.append(report)
            if violations.count == count { allReported.fulfill() }
        }
        page.view.startLoading()
        wait(for: [allReported], timeout: Self.webViewTimeout)
        return violations
    }

    func measure(_ webView: WKWebView, load: () -> Void) -> String {
        load()
        let loaded = expectation(
            for: NSPredicate { _, _ in !webView.isLoading },
            evaluatedWith: nil
        )
        wait(for: [loaded], timeout: Self.webViewTimeout)
        let measured = expectation(description: "Page measured")
        var measurement = ""
        webView.evaluateJavaScript("measure()") { result, _ in
            measurement = result as? String ?? ""
            measured.fulfill()
        }
        wait(for: [measured], timeout: Self.webViewTimeout)
        return measurement
    }
}

/// Loopback HTTP server that records the requested paths. Runs on the main queue.
private final class RequestRecorder {
    private let listener: NWListener
    private(set) var received: Set<String> = []
    var onRequest: (Set<String>) -> Void = { _ in }

    var port: UInt16 { listener.port?.rawValue ?? 0 }

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] in self?.handle($0) }
        let ready = XCTestExpectation(description: "Server is listening")
        listener.stateUpdateHandler = { state in
            if case .ready = state { ready.fulfill() }
        }
        listener.start(queue: .main)
        guard XCTWaiter.wait(for: [ready], timeout: 10) == .completed else {
            throw NWError.posix(.ETIMEDOUT)
        }
    }

    deinit {
        listener.cancel()
    }

    func reset() {
        onRequest = { _ in }
        received = []
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: .main)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, _, _ in
            let request = data.flatMap { String(bytes: $0, encoding: .utf8) } ?? ""
            let path = request.split(separator: " ").dropFirst().first.map(String.init) ?? ""
            let response = "HTTP/1.1 200 OK\r\nContent-Length: 0\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"
            connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
            guard let self else { return }
            received.insert(path)
            onRequest(received)
        }
    }
}
