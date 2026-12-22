import UIKit
import WebKit

private extension String {
    static let readyState = "document.readyState"
    static let bodyHeight = "document.body.scrollHeight"
    static let bodyWidth = "document.body.scrollWidth"

    static let separator = "@@"
    static let gliaDomain = "gliaSdk"
    static let responseOptionScript = """
        function sendResponse(selectedText, selectedValue) {
            window.webkit.messageHandlers.\(gliaDomain).postMessage(`${selectedText}\(separator)${selectedValue}`);
        }
    """
    static let mobileOptionScript = """
        function callMobileAction(action) {
            window.webkit.messageHandlers.\(gliaDomain).postMessage(`${action}`);
        }
    """
    static let disableZooming = """
        var meta = document.createElement('meta');
        meta.name = 'viewport';
        meta.content = 'width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no';
        var head = document.getElementsByTagName('head')[0];
        head.appendChild(meta);
    """
    static let linkClickGuardWorld = "gliaCustomCardLinkGuard"
    // Runs in an isolated content world before any card script.
    // A script-generated click (`a.click()`, `dispatchEvent`) has isTrusted == false.
    // Real taps do not, so cancelling the default action keeps card script from following links.
    static let linkClickGuardScript = """
        window.addEventListener('click', function (event) {
            if (event.isTrusted) { return; }
            var target = event.target;
            var link = target && target.closest ? target.closest('a[href], area[href]') : null;
            if (link) { event.preventDefault(); }
        }, true);
    """
}

extension WebMessageCardView {
    /// Reports visitor input to the native side from an isolated content world,
    /// where card script can neither see the message handler nor patch the detection.
    ///
    /// `isTrusted` alone is not enough for clicks: `label.click()` makes WebKit send a trusted click
    /// to the labelled control. Clicks still have to count, because assistive technologies can activate
    /// an element with nothing but a click. A click caused by script is dispatched while that script runs,
    /// and microtasks wait until no script is running. So a microtask queued by one listener
    /// is done before the next listener only when the click came from the browser.
    enum InputDetector {
        static let world = "gliaCustomCardInputDetector"
        static let messageName = "gliaCardInput"
        /// One tap or key press ends with a click, which must not count as a second input.
        static let followUpClickInterval = 500
        static let script = """
            window.gliaCardInput = (function () {
                var lastInputTime = null;
                var isScriptRunning = true;
                function isFollowUpClick(event) {
                    return lastInputTime !== null && event.timeStamp - lastInputTime < \(followUpClickInterval);
                }
                function isInput(event) {
                    switch (event.type) {
                    case 'pointerup': return true;
                    case 'keydown': return event.key === 'Enter' && !event.repeat;
                    // Dropdown choice. A `change` event would come after the card's own `input` handlers.
                    case 'input': return !!event.target && event.target.tagName === 'SELECT';
                    case 'click': return !isScriptRunning && !isFollowUpClick(event);
                    default: return false;
                    }
                }
                return {
                    detectRunningScript: function () {
                        isScriptRunning = true;
                        Promise.resolve().then(function () { isScriptRunning = false; });
                    },
                    handle: function (event) {
                        if (!event.isTrusted || !isInput(event)) { return; }
                        lastInputTime = event.timeStamp;
                        window.webkit.messageHandlers.\(messageName).postMessage(event.type);
                    }
                };
            })();
            window.addEventListener('click', window.gliaCardInput.detectRunningScript, true);
            ['pointerup', 'keydown', 'input', 'click'].forEach(function (type) {
                window.addEventListener(type, window.gliaCardInput.handle, true);
            });
        """
    }
}

protocol WebMessageCardViewDelegate: AnyObject {
    func viewDidUpdateHeight(
        _ view: WebMessageCardView,
        height: CGFloat,
        for messageId: MessageRenderer.Message.Identifier
    )

    func didSelectCustomCardOption(
        _ view: WebMessageCardView,
        selectedOption: HtmlMetadata.Option,
        for messageId: MessageRenderer.Message.Identifier
    )

    func didCallMobileAction(
        _ view: WebMessageCardView,
        action: String
    )

    func didSelectURL(
        _ view: WebMessageCardView,
        url: URL
    )
}

final class WebMessageCardView: UIView {
    private enum ActionType: Int {
        case mobileAction = 1
        case cardOption
    }

    private(set) lazy var webView: WKWebView = {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        // Matches the iOS default; keeps `window.open` inert if a `uiDelegate` is ever added.
        config.preferences.javaScriptCanOpenWindowsAutomatically = false
        // Isolated world keeps card script from removing or patching the guard.
        let linkClickGuard = WKUserScript(
            source: .linkClickGuardScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false,
            in: WKContentWorld.world(name: .linkClickGuardWorld)
        )
        config.userContentController.addUserScript(linkClickGuard)
        let inputDetectorWorld = WKContentWorld.world(name: InputDetector.world)
        let inputDetector = WKUserScript(
            source: InputDetector.script,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true,
            in: inputDetectorWorld
        )
        config.userContentController.addUserScript(inputDetector)
        // Script used to disable zooming HTML content
        let zoomingScript = WKUserScript(
            source: .disableZooming,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(zoomingScript)
        // Script is used to handle JS response card actions
        let responseOptionScript = WKUserScript(
            source: .responseOptionScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        // Script is used to handle JS mobile actions (string-based url-schemes)
        let mobileOptionScript = WKUserScript(
            source: .mobileOptionScript,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )

        config.userContentController.addUserScript(responseOptionScript)
        config.userContentController.addUserScript(mobileOptionScript)
        // `WKUserContentController` retains its handlers.
        let messageHandler = WeakScriptMessageHandler(self)
        config.userContentController.add(messageHandler, name: .gliaDomain)
        config.userContentController.add(
            messageHandler,
            contentWorld: inputDetectorWorld,
            name: InputDetector.messageName
        )
        return WKWebView(
            frame: .zero,
            configuration: config
        )
    }()

    private let policyProvider: WKNavigationPolicyProvider
    private let contentPolicy: ContentPolicy
    private let message: MessageRenderer.Message
    private let metadata: HtmlMetadata
    private let environment: Environment
    private var inputGate = InputGate()
    private var heightConstraint: NSLayoutConstraint?

    weak var delegate: WebMessageCardViewDelegate?

    init(
        policyProvider: WKNavigationPolicyProvider,
        contentPolicy: ContentPolicy,
        message: MessageRenderer.Message,
        metadata: HtmlMetadata,
        environment: Environment
    ) {
        self.policyProvider = policyProvider
        self.contentPolicy = contentPolicy
        self.message = message
        self.metadata = metadata
        self.environment = environment
        super.init(frame: .zero)
        setup()
        layout()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updateHeight(_ height: CGFloat) {
        heightConstraint?.constant = height
    }

    func startLoading() {
        loadWebView()
    }
}

// MARK: - Private

private extension WebMessageCardView {
    func setup() {
        webView.navigationDelegate = self
    }

    func layout() {
        var constraints = [NSLayoutConstraint](); defer { constraints.activate() }
        heightConstraint = webView.match(.height, value: 0).first
        heightConstraint.map { constraints += $0 }
        addSubview(webView)
        constraints += webView.layoutInSuperview()
    }

    func loadWebView() {
        webView.loadHTMLString(contentPolicy.applied(to: metadata.html), baseURL: nil)
    }

    func handleBridgeCall(_ body: String) {
        let components = body.components(separatedBy: String.separator)

        guard
            let actionType = ActionType(rawValue: components.count),
            inputGate.allowsCall(at: environment.uptime())
        else { return }

        switch actionType {
        case .mobileAction:
            handleMobileAction(components)
        case .cardOption:
            handleResponseOption(components)
        }
    }

    func handleMobileAction(_ components: [String]) {
        guard let action = components.first else { return }
        delegate?.didCallMobileAction(
            self,
            action: action
        )
    }

    func handleResponseOption(_ components: [String]) {
        guard
            let text = components.first,
            let value = components.last
        else { return }

        isUserInteractionEnabled = false
        delegate?.didSelectCustomCardOption(
            self,
            selectedOption: .init(
                text: text,
                value: value
            ),
            for: self.message.id
        )
    }
}

// MARK: - WKScriptMessageHandler

extension WebMessageCardView: WKScriptMessageHandler {
    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        // Frames can reach the handler directly, even though the bridge functions are not injected into them.
        // A card with disabled interaction can still hold keyboard focus.
        guard
            message.frameInfo.isMainFrame,
            isUserInteractionEnabled,
            let body = message.body as? String
        else { return }

        switch message.name {
        case .gliaDomain:
            handleBridgeCall(body)
        case InputDetector.messageName:
            inputGate.registerInput(at: environment.uptime())
        default:
            break
        }
    }
}

private final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    private weak var handler: WKScriptMessageHandler?

    init(_ handler: WKScriptMessageHandler) {
        self.handler = handler
    }

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        handler?.userContentController(userContentController, didReceive: message)
    }
}

// MARK: - WKNavigationDelegate

extension WebMessageCardView: WKNavigationDelegate {
    func webView(
        _ webView: WKWebView,
        didFinish navigation: WKNavigation!
    ) {
        self.webView.evaluateJavaScript(.readyState) { [weak self] complete, _ in
            guard complete != nil else { return }
            self?.webView.evaluateJavaScript(.bodyHeight) { height, _ in
                guard
                    let self = self,
                    let value = height as? CGFloat
                else { return }
                self.updateHeight(value)
                self.delegate?.viewDidUpdateHeight(
                    self,
                    height: value,
                    for: self.message.id
                )
            }
        }
    }

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        guard let request = WKNavigationPolicyProvider.Request(navigationAction) else {
            decisionHandler(.cancel)
            return
        }

        let result = policyProvider.policy(request)
        if result.shouldHandleUrlSelection {
            delegate?.didSelectURL(self, url: request.url)
        }
        decisionHandler(result.policy)
    }
}
