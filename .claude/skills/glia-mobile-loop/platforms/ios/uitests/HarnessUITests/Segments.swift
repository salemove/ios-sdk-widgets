import XCTest

/// Visitor segments. Each test method is one segment, run on its own with
/// `xcodebuild test-without-building -only-testing:HarnessUITests/Segments/<method>`.
/// Parameters come from `TEST_RUNNER_HARNESS_*` variables (xcodebuild strips the prefix):
///
/// - `testRunSteps`: `HARNESS_STEPS` = JSON array of steps (what `scripts/scenario-run` uses,
///   so consecutive visitor steps cost one xcodebuild invocation).
/// - single segments: `HARNESS_VALUE` (`a|b` = any of), `HARNESS_TEXT`, `HARNESS_ROLE`,
///   `HARNESS_NAME`, `HARNESS_TIMEOUT`, `HARNESS_OPTIONAL`, `HARNESS_SCREENSHOT` (PNG path on the Mac).
/// - all: `HARNESS_RESULT_FILE` (JSON results on the Mac), `HARNESS_DEFAULT_TIMEOUT`.
///
/// No method calls `launch()`: segments attach to the app process `device-prepare` started.
final class Segments: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    func testRunSteps() { StepRunner().runFromEnvironment() }

    func testAcceptOpenURLDialog() { single("acceptOpenURLDialog") }
    func testActivate() { single("activate") }
    func testExpectState() { single("expectState") }
    func testExpectAuthState() { single("expectAuthState") }
    func testExpectLastError() { single("expectLastError") }
    func testExpectNoError() { single("expectNoError") }
    func testExpectScreen() { single("expectScreen") }
    func testExpectChatScreen() { single("expectChatScreen") }
    func testExpectCallScreen() { single("expectCallScreen") }
    func testExpectElement() { single("expectElement") }
    func testTapElement() { single("tapElement") }
    func testCloseSettings() { single("closeSettings") }
    func testSendChatMessage() { single("sendChatMessage") }
    func testExpectMessage() { single("expectMessage") }
    func testExpectAlert() { single("expectAlert") }
    func testTapAlertButton() { single("tapAlertButton") }
    func testCloseEngagementUI() { single("closeEngagementUI") }
    func testEndEngagementUI() { single("endEngagementUI") }
    func testSubmitSurvey() { single("submitSurvey") }
    func testDismissSurvey() { single("dismissSurvey") }
    func testTapSurveyOption() { single("tapSurveyOption") }
    func testSendSecureMessage() { single("sendSecureMessage") }
    func testResetUI() { single("resetUI") }
    func testScreenshot() { single("screenshot") }

    private func single(_ op: String) {
        let runner = StepRunner()
        runner.run([Step.fromEnvironment(op: op, runner.environment)])
    }
}
