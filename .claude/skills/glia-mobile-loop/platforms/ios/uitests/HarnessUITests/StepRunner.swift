import Vision
import XCTest

/// Executes visitor steps against an already running GliaTestApp.
///
/// Rules (PLAN.md phase 3): elements are found by accessibility identifier only; every wait
/// is a bounded poll on a condition (no fixed sleeps); the app is never launched, only
/// activated, so the process started by `device-prepare` keeps its state across invocations.
final class StepRunner {
    static let appBundleID = "com.glia.GliaTestApp"
    static let springboardBundleID = "com.apple.springboard"

    let app = XCUIApplication(bundleIdentifier: StepRunner.appBundleID)
    let springboard = XCUIApplication(bundleIdentifier: StepRunner.springboardBundleID)
    let environment: [String: String]
    let defaultTimeout: Double
    let resultFile: String?
    private(set) var results: [StepResult] = []
    private var notes: [String] = []

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.environment = environment
        defaultTimeout = environment["HARNESS_DEFAULT_TIMEOUT"].flatMap(Double.init) ?? 15
        resultFile = environment["HARNESS_RESULT_FILE"].flatMap { $0.isEmpty ? nil : $0 }
    }

    // MARK: - Entry points

    /// Steps from `HARNESS_STEPS` (JSON array of `Step`).
    func stepsFromEnvironment() throws -> [Step] {
        guard let json = environment["HARNESS_STEPS"], !json.isEmpty else {
            throw StepFailure(message: "HARNESS_STEPS is empty (pass TEST_RUNNER_HARNESS_STEPS)", infra: true)
        }
        do {
            return try JSONDecoder().decode([Step].self, from: Data(json.utf8))
        } catch {
            throw StepFailure(message: "HARNESS_STEPS is not valid JSON: \(error)", infra: true)
        }
    }

    /// Runs the steps in order and stops at the first failure with an XCTest failure.
    func run(_ steps: [Step]) {
        for (position, step) in steps.enumerated() {
            let index = step.index ?? position + 1
            let started = Date()
            do {
                if position == 0 { try prepareApp() }
                try perform(step)
                let shot = saveScreenshot(to: step.screenshot)
                record(step, index: index, status: "pass", started: started, message: "", screenshot: shot)
            } catch let failure as StepFailure {
                let shot = saveScreenshot(to: step.screenshot.map(Self.failedName))
                record(step, index: index, status: failure.infra ? "infra" : "fail", started: started,
                       message: failure.message, screenshot: shot)
                XCTFail("\(step.displayName): \(failure.message)")
                return
            } catch {
                record(step, index: index, status: "infra", started: started,
                       message: "\(error)", screenshot: "")
                XCTFail("\(step.displayName): \(error)")
                return
            }
        }
    }

    func runFromEnvironment() {
        do {
            run(try stepsFromEnvironment())
        } catch let failure as StepFailure {
            record(Step(op: "decode"), index: 0, status: "infra", started: Date(), message: failure.message, screenshot: "")
            XCTFail(failure.message)
        } catch {
            XCTFail("\(error)")
        }
    }

    // MARK: - App

    /// Dismisses the one-time SpringBoard "Open in ...?" dialog if it is up, then brings the
    /// running app to the foreground. Fails as infrastructure if the app is not running:
    /// activating a stopped app would launch it without the harness configuration.
    func prepareApp() throws {
        tapOpenURLDialogIfPresent()
        allowNotificationsIfAsked()
        switch app.state {
        case .notRunning, .unknown:
            throw StepFailure(message: "GliaTestApp is not running (start it with scripts/device-prepare)", infra: true)
        case .runningForeground:
            break
        default:
            app.activate()
            guard poll(timeout: 10, { self.app.state == .runningForeground }) else {
                throw StepFailure(message: "GliaTestApp did not come to the foreground", infra: true)
            }
        }
    }

    /// Each pending URL gets its own dialog, shown one after another, so after a tap the next
    /// one is waited for briefly. Costs nothing when no dialog is up (the usual case).
    @discardableResult
    func tapOpenURLDialogIfPresent() -> Bool {
        let open = springboard.buttons["Open"]
        guard open.exists else { return false }
        var taps = 0
        repeat {
            open.tap()
            taps += 1
            _ = poll(timeout: 5) { !open.exists }
        } while taps < 5 && open.waitForExistence(timeout: 2)
        notes.append("tapped the SpringBoard open-URL dialog \(taps)x")
        return true
    }

    /// The app asks for push-notification permission on its own schedule (seen while starting a
    /// video engagement); `simctl privacy` cannot grant it and the system alert covers the app,
    /// so every wait checks for it about once a second.
    @discardableResult
    func allowNotificationsIfAsked() -> Bool {
        let allow = springboard.alerts.buttons["Allow"]
        guard allow.exists else { return false }
        allow.tap()
        _ = wait(timeout: 5) { !allow.exists }
        notes.append("allowed the notification permission alert")
        return true
    }

    // MARK: - Steps

    func perform(_ step: Step) throws {
        let timeout = step.timeout ?? defaultTimeout
        switch step.op {
        case "acceptOpenURLDialog":
            let open = springboard.buttons["Open"]
            if open.waitForExistence(timeout: timeout) {
                open.tap()
                guard poll(timeout: 5, { !open.exists }) else {
                    throw StepFailure(message: "SpringBoard 'Open' dialog did not go away")
                }
                notes.append("tapped the SpringBoard open-URL dialog")
            } else if step.optional != true {
                throw StepFailure(message: "SpringBoard 'Open' dialog did not appear within \(Int(timeout))s")
            }

        case "activate":
            try prepareApp()

        case "expectState":
            try expectMarker(Marker.engagementState, step.allowedValues, timeout: timeout)
        case "expectAuthState":
            try expectMarker(Marker.authState, step.allowedValues, timeout: timeout)
        case "expectLastError":
            try expectMarker(Marker.lastError, step.allowedValues, timeout: timeout)
        case "expectNoError":
            try expectMarker(Marker.lastError, [""], timeout: timeout)

        case "expectScreen":
            try expectScreen(try required(step.name, "name"), timeout: timeout)
        case "expectChatScreen":
            try expectScreen("chat", timeout: timeout)
        case "expectCallScreen":
            try expectScreen("call", timeout: timeout)
        case "expectVisitorVideo":
            let value = try required(step.value, "value")
            if value == "stays-on" {
                try expectVisitorVideoStaysOn(for: timeout)
            } else {
                try expectVisitorVideo(on: value == "on", timeout: timeout)
            }
        case "expectCallConnected":
            try expectCallConnected(timeout: timeout)
        case "expectVisitorPreview":
            if step.value == "stays" {
                try expectVisitorPreviewStays(for: timeout)
            } else {
                try expectVisitorPreview(timeout: timeout)
            }
        case "expectElement":
            try waitFor(try required(step.name, "name"), timeout: timeout)
        case "tapElement":
            try waitFor(try required(step.name, "name"), timeout: timeout).tap()
        case "closeSettings":
            try waitFor(Identifier.settingsDone, timeout: timeout).tap()

        case "sendChatMessage":
            let text = try required(step.text, "text")
            let textView = try waitFor(Identifier.chatTextView, timeout: timeout)
            textView.tap()
            textView.typeText(text)
            try waitFor(Identifier.chatSendButton, timeout: timeout).tap()
            try expectMessage(role: "visitor", text: text, timeout: timeout)
        case "expectMessage":
            try expectMessage(role: try required(step.role, "role"), text: try required(step.text, "text"), timeout: timeout)

        case "expectTextOnScreen":
            try expectTextOnScreen(try required(step.text, "text"), timeout: timeout)

        case "expectAlert":
            let name = try required(step.name, "name")
            try waitFor(Identifier.alert(name), timeout: timeout)
        case "tapAlertButton":
            let name = try required(step.name, "name")
            try tapIfAppears(Identifier.alertButton(name), timeout: timeout, optional: step.optional == true)

        case "closeEngagementUI":
            try tapIfAppears(Identifier.headerClose, timeout: timeout, optional: step.optional == true)
        case "endEngagementUI":
            try waitFor(Identifier.headerEnd, timeout: timeout).tap()
            try waitFor(Identifier.alertButton("positive"), timeout: timeout).tap()
        case "submitSurvey":
            try tapIfAppears(Identifier.surveySubmit, timeout: timeout, optional: step.optional == true)
        case "dismissSurvey":
            try tapIfAppears(Identifier.surveyCancel, timeout: timeout, optional: step.optional == true)
        case "tapSurveyOption":
            // Survey answers have no identifiers; they are found by their visible label. Option
            // buttons prefix it with their state ("Unselected: No"), hence the suffix match.
            let label = try required(step.text, "text")
            let option = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@ OR label ENDSWITH %@", label, " " + label)).firstMatch
            guard option.waitForExistence(timeout: timeout) else {
                throw StepFailure(message: "survey option '\(label)' not found within \(Int(timeout))s")
            }
            option.tap()

        case "sendSecureMessage":
            let text = try required(step.text, "text")
            let textView = try waitFor(Identifier.secureWelcomeTextView, timeout: timeout)
            textView.tap()
            textView.typeText(text)
            // The keyboard covers the Send button, and a tap there lands on the keyboard. Close
            // the keyboard the way a person does, by tapping the screen's title, then send.
            let send = try waitFor(Identifier.secureWelcomeSend, timeout: timeout)
            let title = element("secureConversations_welcomeTitle_label")
            if title.exists { title.tap() }
            guard poll(timeout: 5, { send.isHittable }) else {
                throw StepFailure(message: "the Send button is not tappable (still covered by the keyboard?)")
            }
            send.tap()

        case "tapCheckMessages":
            // "Check Messages" is on the welcome screen and on the "message sent" screen.
            let buttons = ["secureConversations_confirmationCheckMessages_button",
                           "secureConversations_welcomeCheckMessages_button"].map { element($0) }
            var found: XCUIElement?
            guard poll(timeout: timeout, { found = buttons.first { $0.exists && $0.isHittable }; return found != nil }),
                  let button = found else {
                throw StepFailure(message: "no 'Check Messages' button to tap within \(Int(timeout))s")
            }
            button.tap()

        case "wait":
            // The visitor does nothing for this long. For behaviour that depends on time on a
            // screen, such as unread secure messages being marked as read after 6 seconds.
            Thread.sleep(forTimeInterval: timeout)

        case "resetUI":
            resetUI()

        case "screenshot":
            break

        default:
            throw StepFailure(message: "unknown visitor segment '\(step.op)'", infra: true)
        }
    }

    /// Best effort: closes survey, alert and ended-engagement screens left by an earlier attempt.
    func resetUI() {
        tapOpenURLDialogIfPresent()
        for id in [Identifier.surveyCancel, Identifier.alertClose, Identifier.headerClose] {
            let element = element(id)
            if element.exists, element.isHittable { element.tap() }
        }
    }

    // MARK: - Helpers

    func element(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    @discardableResult
    func waitFor(_ identifier: String, timeout: Double) throws -> XCUIElement {
        let element = element(identifier)
        guard element.waitForExistence(timeout: timeout) else {
            throw StepFailure(message: "element '\(identifier)' not found within \(Int(timeout))s")
        }
        return element
    }

    func tapIfAppears(_ identifier: String, timeout: Double, optional: Bool) throws {
        let element = element(identifier)
        if element.waitForExistence(timeout: timeout) {
            element.tap()
        } else if !optional {
            throw StepFailure(message: "element '\(identifier)' not found within \(Int(timeout))s")
        }
    }

    func expectScreen(_ name: String, timeout: Double) throws {
        guard let identifier = Identifier.screen(name) else {
            throw StepFailure(message: "unknown screen '\(name)'", infra: true)
        }
        guard name == "main" else {
            try waitFor(identifier, timeout: timeout)
            return
        }
        // The app's main screen stays in the hierarchy under every SDK screen, so "main" means
        // that it is there and no SDK screen covers it.
        let covers = ["survey", "chat", "call", "secure_messaging", "secure_message_sent"].compactMap(Identifier.screen)
        var covering = ""
        let matched = poll(timeout: timeout) {
            guard element(identifier).exists else { covering = "absent"; return false }
            covering = covers.first { element($0).exists } ?? ""
            return covering.isEmpty
        }
        guard matched else {
            let why = covering == "absent" ? "'\(identifier)' is not there" : "'\(covering)' still covers it"
            throw StepFailure(message: "main screen not shown within \(Int(timeout))s: \(why)")
        }
    }

    /// The call's video button (`media_video_button`) has an accessibility label ("Selected")
    /// only while the visitor's own video is on; the label is empty when it is off.
    func expectVisitorVideo(on expected: Bool, timeout: Double) throws {
        let button = element("media_video_button")
        var seen = "absent"
        let matched = poll(timeout: timeout) {
            guard button.exists else { seen = "absent"; return false }
            let isOn = !button.label.isEmpty
            seen = isOn ? "on" : "off"
            return isOn == expected
        }
        guard matched else {
            throw StepFailure(message: "visitor video is \(seen), expected \(expected ? "on" : "off") within \(Int(timeout))s")
        }
    }

    /// Watches the video button for the whole window and fails the moment it reads off: a state
    /// that flips some seconds after an event would slip past a single check.
    func expectVisitorVideoStaysOn(for window: Double) throws {
        let button = element("media_video_button")
        let started = Date()
        var failure: String?
        _ = poll(timeout: window) {
            if !button.exists {
                failure = "the video button disappeared"
            } else if button.label.isEmpty {
                failure = "visitor video turned off"
            }
            return failure != nil
        }
        if let failure {
            throw StepFailure(message: "\(failure) \(Int(Date().timeIntervalSince(started)))s into a \(Int(window))s watch")
        }
    }

    /// The visitor's own video tile on the call screen. The SDK gives it no identifier, only the
    /// accessibility label "Your Video" (English). The tile keeps its place and size even when it
    /// shows nothing, so its existence proves nothing: the picture itself is read from a screenshot
    /// of the tile. The harness fake camera draws a known picture (blue background, a yellow bar that
    /// moves every frame), which makes "a picture is shown" and "it is not frozen" checkable.
    var visitorPreview: XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Your Video")).firstMatch
    }

    struct PreviewPicture {
        let blueShare: Double
        let barRow: Int?
    }

    func readVisitorPreview() -> PreviewPicture? {
        let preview = visitorPreview
        guard preview.exists, let image = preview.screenshot().image.cgImage else { return nil }
        let width = 24, height = 32
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        var blue = 0
        var barRow: Int?
        for row in 0..<height {
            var yellowInRow = 0
            for column in 0..<width {
                let at = (row * width + column) * 4
                let red = Int(pixels[at]), green = Int(pixels[at + 1]), blueValue = Int(pixels[at + 2])
                if red < 70, green > 50, green < 135, blueValue > 150 { blue += 1 }
                if red > 200, green > 150, blueValue < 110 { yellowInRow += 1 }
            }
            if barRow == nil, yellowInRow > width / 2 { barRow = row }
        }
        return PreviewPicture(blueShare: Double(blue) / Double(width * height), barRow: barRow)
    }

    func visitorPreviewProblem() -> String? {
        guard let picture = readVisitorPreview() else { return "the visitor preview is not on screen" }
        guard picture.blueShare >= 0.5 else {
            return "the visitor preview shows no camera picture (\(Int(picture.blueShare * 100))% of it is the fake camera's blue)"
        }
        return nil
    }

    func expectVisitorPreview(timeout: Double) throws {
        var problem: String?
        let shown = poll(timeout: timeout) {
            problem = visitorPreviewProblem()
            return problem == nil
        }
        guard shown else {
            throw StepFailure(message: "\(problem ?? "the visitor preview is not visible") within \(Int(timeout))s")
        }
    }

    /// Watches the preview for the whole window: fails the moment the picture is gone, and at the end
    /// if the moving bar never moved (a frozen picture).
    func expectVisitorPreviewStays(for window: Double) throws {
        let started = Date()
        var problem: String?
        var barRows = Set<Int>()
        _ = poll(timeout: window) {
            problem = visitorPreviewProblem()
            if let row = readVisitorPreview()?.barRow { barRows.insert(row) }
            return problem != nil
        }
        if let problem {
            throw StepFailure(message: "\(problem) \(Int(Date().timeIntervalSince(started)))s into a \(Int(window))s watch")
        }
        if barRows.count < 2 {
            throw StepFailure(message: "the visitor preview did not change during a \(Int(window))s watch: the picture is frozen")
        }
    }

    /// `call_duration_label` holds a bare seconds counter while the call is connecting and a
    /// clock ("00:07") once it is connected, so the clock format is the visible "connected" sign.
    func expectCallConnected(timeout: Double) throws {
        let label = element("call_duration_label")
        var last: String?
        let connected = poll(timeout: timeout) {
            guard label.exists else { return false }
            last = label.label
            return label.label.range(of: #"^\d{1,2}(:\d{2}){1,2}$"#, options: .regularExpression) != nil
        }
        guard connected else {
            let seen = last.map { "'\($0)'" } ?? "absent"
            throw StepFailure(message: "call did not show a running duration within \(Int(timeout))s (call_duration_label is \(seen))")
        }
    }

    func markerValue(_ identifier: String) -> String? {
        let marker = app.otherElements[identifier]
        guard marker.exists else { return nil }
        return (marker.value as? String) ?? ""
    }

    func expectMarker(_ identifier: String, _ expected: [String], timeout: Double) throws {
        var last: String?
        let matched = poll(timeout: timeout) {
            last = self.markerValue(identifier)
            guard let value = last else { return false }
            return expected.contains { Self.matches(value, $0) }
        }
        guard matched else {
            let shown = last.map { "'\($0)'" } ?? "marker not found"
            let wanted = expected.map { "'\($0)'" }.joined(separator: " or ")
            throw StepFailure(message: "\(identifier) is \(shown), expected \(wanted) within \(Int(timeout))s")
        }
    }

    /// The text is readable on the screen right now. Read from a screenshot with text
    /// recognition, never from the accessibility tree: an accessibility lookup walks the chat
    /// list's rows and was seen scrolling it, so it cannot tell what the visitor really sees.
    func expectTextOnScreen(_ text: String, timeout: Double) throws {
        let wanted = Self.recognitionKey(text)
        var seen = ""
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            seen = screenText()
            if Self.recognitionKey(seen).contains(wanted) { return }
            if Date() >= deadline { break }
            RunLoop.current.run(until: Date().addingTimeInterval(0.5))
        }
        throw StepFailure(message: "'\(text)' is not on the screen within \(Int(timeout))s; the screen reads: \(seen.suffix(300))")
    }

    /// Every line of text recognised on the screen, top to bottom.
    func screenText() -> String {
        guard let image = XCUIScreen.main.screenshot().image.cgImage else { return "" }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        try? VNImageRequestHandler(cgImage: image, options: [:]).perform([request])
        // Vision's origin is the bottom left corner.
        let lines = (request.results ?? []).sorted { $0.boundingBox.midY > $1.boundingBox.midY }
        return lines.compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
    }

    /// Letters and digits only, with the characters text recognition confuses made equal, so a
    /// text wrapped over two lines or read with "O" for "0" still matches.
    static func recognitionKey(_ text: String) -> String {
        String(text.lowercased().compactMap { character -> Character? in
            guard character.isLetter || character.isNumber else { return nil }
            switch character {
            case "o": return "0"
            case "i", "l": return "1"
            default: return character
            }
        })
    }

    func expectMessage(role: String, text: String, timeout: Double) throws {
        guard role == "visitor" || role == "operator" else {
            throw StepFailure(message: "role must be visitor or operator, got '\(role)'", infra: true)
        }
        let prefix = "chat_message_\(role)_"
        let query = app.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@ AND value == %@", prefix, text))
        guard poll(timeout: timeout, { query.firstMatch.exists }) else {
            let count = app.cells.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).count
            throw StepFailure(message: "no \(role) message with the expected text within \(Int(timeout))s (\(count) \(role) message(s) shown)")
        }
    }

    static func matches(_ value: String, _ pattern: String) -> Bool {
        if pattern.hasSuffix("*") { return value.hasPrefix(String(pattern.dropLast())) }
        return value == pattern
    }

    /// Re-evaluates `condition` until it holds or `timeout` passes. Between checks the run loop
    /// spins for a short interval; each check is itself a live accessibility query.
    func poll(timeout: Double, interval: Double = 0.2, _ condition: () -> Bool) -> Bool {
        var lastAlertCheck = Date.distantPast
        return wait(timeout: timeout, interval: interval) {
            if condition() { return true }
            if Date().timeIntervalSince(lastAlertCheck) >= 1 {
                lastAlertCheck = Date()
                self.allowNotificationsIfAsked()
            }
            return false
        }
    }

    private func wait(timeout: Double, interval: Double = 0.2, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while true {
            if condition() { return true }
            if Date() >= deadline { return false }
            RunLoop.current.run(until: Date().addingTimeInterval(interval))
        }
    }

    func required(_ value: String?, _ name: String) throws -> String {
        guard let value, !value.isEmpty else {
            throw StepFailure(message: "missing parameter '\(name)'", infra: true)
        }
        return value
    }

    // MARK: - Output

    static func failedName(_ path: String) -> String {
        let url = URL(fileURLWithPath: path)
        let base = url.deletingPathExtension().lastPathComponent
        return url.deletingLastPathComponent().appendingPathComponent(base + "-FAILED.png").path
    }

    /// Writes the screen to a path on the Mac (simulator processes can write to the host
    /// file system). Falls back to an XCTest attachment if the write fails.
    func saveScreenshot(to path: String?) -> String {
        guard let path, !path.isEmpty else { return "" }
        let png = XCUIScreen.main.screenshot().pngRepresentation
        let url = URL(fileURLWithPath: path)
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try png.write(to: url, options: .atomic)
            return path
        } catch {
            let attachment = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
            attachment.name = url.lastPathComponent
            attachment.lifetime = .keepAlways
            XCTContext.runActivity(named: "checkpoint \(url.lastPathComponent)") { $0.add(attachment) }
            return "attachment:" + url.lastPathComponent
        }
    }

    private func record(_ step: Step, index: Int, status: String, started: Date, message: String, screenshot: String) {
        let seconds = (Date().timeIntervalSince(started) * 100).rounded() / 100
        results.append(StepResult(index: index, op: step.op, label: step.label ?? step.op, status: status,
                                  seconds: seconds, message: message, screenshot: screenshot,
                                  note: notes.joined(separator: "; ")))
        notes.removeAll()
        guard let resultFile else { return }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(results) {
            try? data.write(to: URL(fileURLWithPath: resultFile), options: .atomic)
        }
    }
}

/// State markers published by GliaTestApp (APP-HOOKS.md section 2).
enum Marker {
    static let engagementState = "harness_engagement_state"
    static let authState = "harness_auth_state"
    static let lastError = "harness_last_error"
}

/// iOS mapping of the platform-neutral names used in scenarios (APP-HOOKS.md section 3).
enum Identifier {
    static let chatTextView = "chat_textView"
    static let chatSendButton = "chat_sendButton"
    static let headerClose = "header_close_button"
    static let headerEnd = "header_end_button"
    static let surveySubmit = "survey_submit_button"
    static let surveyCancel = "survey_cancel_button"
    static let alertClose = "alert_close_button"
    static let settingsDone = "screen_settings_barButtonItem_done"
    static let secureWelcomeTextView = "secureConversations_welcome_textView"
    static let secureWelcomeSend = "secureConversations_welcomeSend_button"

    static func screen(_ name: String) -> String? {
        [
            "main": "screen_main",
            "chat": "chat_root_view",
            "call": "call_root_view",
            "survey": "survey_submit_button",
            "secure_messaging": "secureConversations_welcome_textView",
            "secure_message_sent": "secureConversations_confirmationCheckMessages_button",
            // The secure transcript is the chat screen; pair it with `expect: state secure_messaging`.
            "secure_transcript": "chat_root_view",
            "settings": "screen_settings_barButtonItem_done",
            "bubble": "bubble_view",
        ][name]
    }

    /// Neutral alert names; any other value is used as the identifier itself.
    static func alert(_ name: String) -> String {
        [
            "any": "alert_root",
            "engagement_ended": "alert_close_engagementEnded",
            "queue_closed": "alert_queue_closed",
            "queue_full": "alert_queue_full",
            "leave_queue": "alert_confirmation_leaveQueue",
            "end_engagement": "alert_confirmation_endEngagement",
            "leave_conversation": "alert_confirmation_leaveCurrentConversation",
            "expired_access_token": "alert_expired_access_token",
            "unexpected_error": "alert_unexpected_error",
            "media_source_not_available": "alert_media_source_not_available",
        ][name] ?? name
    }

    static func alertButton(_ name: String) -> String {
        ["positive": "alert_positive_button", "negative": "alert_negative_button", "close": "alert_close_button"][name] ?? name
    }
}
