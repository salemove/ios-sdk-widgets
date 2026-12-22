@testable import GliaWidgets
import WebKit
import XCTest

final class WebMessageCardViewInputGateTests: XCTestCase {
    private var window: UIWindow!
    private var delegate: BridgeDelegateMock!
    private var uptime: TimeInterval = 0
    private var reports: [String] = []

    override func setUp() {
        super.setUp()
        window = UIWindow(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        delegate = BridgeDelegateMock()
        uptime = 100
    }

    override func tearDown() {
        window = nil
        delegate = nil
        super.tearDown()
    }

    // MARK: - Without visitor input

    func test_callsOnLoadWithoutInputAreIgnored() {
        loadCard(script: "callMobileAction('action'); sendResponse('text', 'value');")

        XCTAssertEqual(delegate.calls, [])
    }

    func test_scriptClickOnButtonIsIgnored() {
        loadCard(
            body: #"<button id="button" onclick="callMobileAction('action')">button</button>"#,
            script: "document.getElementById('button').click();"
        )

        XCTAssertEqual(delegate.calls, [])
    }

    func test_scriptedEventsAreIgnored() {
        loadCard(
            body: #"<button id="button">button</button><select id="select"><option>1</option></select>"#,
            script: """
                var button = document.getElementById('button');
                button.click();
                button.dispatchEvent(new PointerEvent('pointerup', { bubbles: true }));
                button.dispatchEvent(new KeyboardEvent('keydown', { bubbles: true, key: 'Enter' }));
                document.getElementById('select').dispatchEvent(new Event('input', { bubbles: true }));
                callMobileAction('action');
            """
        )

        XCTAssertEqual(delegate.calls, [])
    }

    /// WebKit forwards `label.click()` to the control as a trusted click and sends trusted `input` and `change` events.
    func test_scriptClickForwardedByLabelIsIgnored() {
        loadCard(
            body: #"<label id="label"><input id="checkbox" type="checkbox">label</label>"#,
            script: """
                var checkbox = document.getElementById('checkbox');
                checkbox.addEventListener('click', function (event) {
                    if (event.isTrusted) { report('trusted-click'); }
                    callMobileAction('click');
                });
                checkbox.addEventListener('change', function () { callMobileAction('change'); });
                document.getElementById('label').click();
                report('checked:' + document.getElementById('checkbox').checked);
                callMobileAction('action');
            """
        )

        XCTAssertEqual(reports, ["trusted-click", "checked:true"])
        XCTAssertEqual(delegate.calls, [])
    }

    func test_scriptClickForwardedByLabelInPromiseIsIgnored() {
        loadCard(
            body: #"<label id="label"><input id="checkbox" type="checkbox">label</label>"#,
            script: """
                document.getElementById('checkbox').addEventListener('click', function (event) {
                    if (event.isTrusted) { report('trusted-click'); }
                    callMobileAction('click');
                });
                Promise.resolve().then(function () {
                    document.getElementById('label').click();
                    callMobileAction('action');
                }).then(function () { report('\(Self.fence)'); });
                return;
            """
        )

        XCTAssertEqual(reports, ["trusted-click"])
        XCTAssertEqual(delegate.calls, [])
    }

    /// The scripted click stays inside the shadow tree, so only the forwarded trusted click reaches the window.
    func test_scriptClickForwardedInShadowTreeIsIgnored() {
        loadCard(
            body: #"<div id="host"></div>"#,
            script: """
                var root = document.getElementById('host').attachShadow({ mode: 'open' });
                root.innerHTML = '<label><input type="checkbox">label</label>';
                root.querySelector('input').addEventListener('click', function (event) {
                    if (event.isTrusted) { report('trusted-click'); }
                    callMobileAction('click');
                });
                root.querySelector('label').dispatchEvent(new MouseEvent('click', { bubbles: true, composed: false }));
                callMobileAction('action');
            """
        )

        XCTAssertEqual(reports, ["trusted-click"])
        XCTAssertEqual(delegate.calls, [])
    }

    func test_cardScriptCannotReachInputHandler() {
        loadCard(script: """
            report(typeof window.webkit.messageHandlers.\(WebMessageCardView.InputDetector.messageName));
            report(typeof window.gliaCardInput);
            callMobileAction('action');
        """)

        XCTAssertEqual(Array(reports.prefix(2)), ["undefined", "undefined"])
        XCTAssertEqual(delegate.calls, [])
    }

    func test_ignoredResponseKeepsCardUsable() {
        let page = loadCard(script: "sendResponse('early', 'value');")
        XCTAssertTrue(page.view.isUserInteractionEnabled)

        sendInput(.pointerUp, to: page)
        call("sendResponse('text', 'value')", on: page)

        XCTAssertEqual(delegate.calls, [.response(text: "text", value: "value")])
    }

    // MARK: - After visitor input

    func test_tapAllowsResponse() {
        assertInputAllowsOneCall(.pointerUp, call: "sendResponse('text', 'value')", expected: .response(text: "text", value: "value"))
    }

    func test_tapAllowsMobileAction() {
        assertInputAllowsOneCall(.pointerUp, call: "callMobileAction('action')", expected: .mobileAction("action"))
    }

    func test_dropdownChoiceAllowsCall() {
        assertInputAllowsOneCall(.input(tagName: "SELECT"), call: "callMobileAction('action')", expected: .mobileAction("action"))
    }

    func test_returnKeyAllowsCall() {
        assertInputAllowsOneCall(.keyDown(key: "Enter"), call: "callMobileAction('action')", expected: .mobileAction("action"))
    }

    func test_otherEventsDoNotAllowCall() {
        for event in [InputEvent.keyDown(key: "a"), .input(tagName: "INPUT"), .click()] {
            let page = loadCard()
            sendInput(event, to: page)
            call("callMobileAction('action')", on: page)
        }

        XCTAssertEqual(delegate.calls, [])
    }

    func test_clickFromBrowserAllowsCall() {
        let page = loadCard()
        sendClickFromBrowser(timeStamp: 1_000, to: page)
        call("callMobileAction('action'); callMobileAction('extra')", on: page)

        XCTAssertEqual(delegate.calls, [.mobileAction("action")])
    }

    func test_clickThatEndsTapIsNotSecondInput() {
        let page = loadCard()
        sendInput(.pointerUp, to: page)
        call("callMobileAction('first')", on: page)
        sendClickFromBrowser(timeStamp: 1_100, to: page)
        call("callMobileAction('second')", on: page)

        XCTAssertEqual(delegate.calls, [.mobileAction("first")])
    }

    func test_nextInputAllowsNextCall() {
        let page = loadCard()
        for action in ["first", "second"] {
            sendInput(.pointerUp, to: page)
            call("callMobileAction('\(action)')", on: page)
        }

        XCTAssertEqual(delegate.calls, [.mobileAction("first"), .mobileAction("second")])
    }

    func test_callAtEndOfWindowIsDelivered() {
        let page = loadCard()
        sendInput(.pointerUp, to: page)
        uptime += 2
        call("callMobileAction('action')", on: page)

        XCTAssertEqual(delegate.calls, [.mobileAction("action")])
    }

    func test_callAfterWindowIsIgnored() {
        let page = loadCard()
        sendInput(.pointerUp, to: page)
        uptime += 2.01
        call("callMobileAction('action')", on: page)

        XCTAssertEqual(delegate.calls, [])
    }

    func test_inputInCardWithDisabledInteractionDoesNotAllowCall() {
        let page = loadCard()
        page.view.isUserInteractionEnabled = false
        sendInput(.keyDown(key: "Enter"), to: page)
        call("callMobileAction('action')", on: page)

        XCTAssertEqual(delegate.calls, [])
    }

    // MARK: - Frames

    func test_frameCannotCallBridgeAfterInput() {
        let frameReported = expectation(description: "Frame called the bridge")
        let page = loadCard(body: """
            <iframe id="frame" srcdoc="<script>
                window.addEventListener('message', function () {
                    window.webkit.messageHandlers.gliaSdk.postMessage('frame-action');
                    report('frame-called');
                });
            </script>"></iframe>
        """)
        sendInput(.pointerUp, to: page)
        page.onReport = { report in
            if report == "frame-called" { frameReported.fulfill() }
        }
        run("document.getElementById('frame').contentWindow.postMessage('call', '*');", on: page)
        wait(for: [frameReported], timeout: Self.webViewTimeout)
        XCTAssertEqual(delegate.calls, [])

        call("callMobileAction('main-frame-action')", on: page)
        XCTAssertEqual(delegate.calls, [.mobileAction("main-frame-action")])
    }
}

private extension WebMessageCardViewInputGateTests {
    static let webViewTimeout: TimeInterval = 30
    static let fence = "fence"

    /// DOM event as the input detector sees it. Script can't create trusted events,
    /// so tests hand their description to the detector in its own content world.
    enum InputEvent {
        case pointerUp
        case keyDown(key: String)
        case input(tagName: String)
        case click(timeStamp: Int = 1_000)

        var script: String {
            switch self {
            case .pointerUp:
                return "{ isTrusted: true, type: 'pointerup', timeStamp: 1000 }"
            case let .keyDown(key):
                return "{ isTrusted: true, type: 'keydown', timeStamp: 1000, key: '\(key)' }"
            case let .input(tagName):
                return "{ isTrusted: true, type: 'input', timeStamp: 1000, target: { tagName: '\(tagName)' } }"
            case let .click(timeStamp):
                return "{ isTrusted: true, type: 'click', timeStamp: \(timeStamp) }"
            }
        }
    }

    @discardableResult
    func loadCard(body: String = "", script: String = "") -> CardPage {
        let page = CardPage(
            html: """
                <!DOCTYPE html><html><body>
                \(body)
                <script>window.onload = function () { \(script); report('\(Self.fence)'); };</script>
                </body></html>
            """,
            window: window,
            environment: .mock(uptime: { [weak self] in self?.uptime ?? 0 })
        )
        page.view.delegate = delegate
        waitForFence(on: page) { page.view.startLoading() }
        return page
    }

    /// Script messages arrive in order, so everything the page sent before the fence has been handled.
    func waitForFence(on page: CardPage, after action: () -> Void) {
        let fenceReached = expectation(description: "Page reached the fence")
        page.onReport = { [weak self] report in
            if report == Self.fence {
                fenceReached.fulfill()
            } else {
                self?.reports.append(report)
            }
        }
        action()
        wait(for: [fenceReached], timeout: Self.webViewTimeout)
    }

    func sendInput(_ event: InputEvent, to page: CardPage) {
        let world = WKContentWorld.world(name: WebMessageCardView.InputDetector.world)
        run("window.gliaCardInput.handle(\(event.script));", on: page, in: world)
    }

    /// Tests can't make the browser click, but they can make it send `resize`.
    /// The detector handles that event as a click, dispatched by the browser and not by script.
    func sendClickFromBrowser(timeStamp: Int, to page: CardPage) {
        let world = WKContentWorld.world(name: WebMessageCardView.InputDetector.world)
        run("""
            window.addEventListener('resize', window.gliaCardInput.detectRunningScript, { once: true });
            window.addEventListener('resize', function () {
                window.gliaCardInput.handle(\(InputEvent.click(timeStamp: timeStamp).script));
            }, { once: true });
        """, on: page, in: world)
        run("window.addEventListener('resize', function () { report('\(Self.fence)'); }, { once: true });", on: page)
        waitForFence(on: page) { page.view.webView.frame.size.width -= 10 }
    }

    func call(_ script: String, on page: CardPage) {
        waitForFence(on: page) {
            page.view.webView.evaluateJavaScript("\(script); report('\(Self.fence)');")
        }
    }

    func run(_ script: String, on page: CardPage, in world: WKContentWorld = .page) {
        let finished = expectation(description: "Script finished")
        page.view.webView.evaluateJavaScript("\(script) true;", in: nil, in: world) { result in
            if case let .failure(error) = result { XCTFail("Script failed: \(error)") }
            finished.fulfill()
        }
        wait(for: [finished], timeout: Self.webViewTimeout)
    }

    func assertInputAllowsOneCall(
        _ event: InputEvent,
        call script: String,
        expected: BridgeDelegateMock.Call,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let page = loadCard()
        sendInput(event, to: page)
        call("\(script); callMobileAction('extra')", on: page)

        XCTAssertEqual(delegate.calls, [expected], file: file, line: line)
    }
}

private final class BridgeDelegateMock: WebMessageCardViewDelegate {
    enum Call: Equatable {
        case response(text: String, value: String)
        case mobileAction(String)
    }

    private(set) var calls: [Call] = []

    func viewDidUpdateHeight(
        _ view: WebMessageCardView,
        height: CGFloat,
        for messageId: MessageRenderer.Message.Identifier
    ) {}

    func didSelectCustomCardOption(
        _ view: WebMessageCardView,
        selectedOption: HtmlMetadata.Option,
        for messageId: MessageRenderer.Message.Identifier
    ) {
        calls.append(.response(text: selectedOption.text, value: selectedOption.value))
    }

    func didCallMobileAction(_ view: WebMessageCardView, action: String) {
        calls.append(.mobileAction(action))
    }

    func didSelectURL(_ view: WebMessageCardView, url: URL) {}
}
