import Foundation

/// One visitor step, decoded from the runner's JSON (`HARNESS_STEPS`) or built from
/// single-segment environment variables (`HARNESS_VALUE`, `HARNESS_TEXT`, ...).
struct Step: Decodable {
    /// Segment name, e.g. `expectState`, `sendChatMessage`.
    var op: String
    /// Scenario step number (for messages and the result file).
    var index: Int?
    /// Human-readable step text from the scenario file.
    var label: String?
    /// Expected marker value. `values` = any of these. A trailing `*` matches a prefix.
    var value: String?
    var values: [String]?
    /// Message text to send or expect.
    var text: String?
    /// Message author: `visitor` or `operator`.
    var role: String?
    /// Platform-neutral name: screen (`chat`), alert (`engagement_ended`), alert button (`positive`).
    var name: String?
    /// Seconds to wait for the condition.
    var timeout: Double?
    /// When true, a missing element is not a failure (best-effort steps).
    var optional: Bool?
    /// Absolute path on the Mac for this checkpoint's screenshot.
    var screenshot: String?

    var allowedValues: [String] {
        if let values, !values.isEmpty { return values }
        return [value ?? ""]
    }

    var displayName: String {
        let number = index.map { "#\($0) " } ?? ""
        return number + (label ?? op)
    }

    static func fromEnvironment(op: String, _ env: [String: String]) -> Step {
        Step(
            op: op,
            index: env["HARNESS_INDEX"].flatMap(Int.init),
            label: env["HARNESS_LABEL"],
            value: env["HARNESS_VALUE"],
            values: env["HARNESS_VALUE"]?.contains("|") == true
                ? env["HARNESS_VALUE"]?.components(separatedBy: "|")
                : nil,
            text: env["HARNESS_TEXT"],
            role: env["HARNESS_ROLE"],
            name: env["HARNESS_NAME"],
            timeout: env["HARNESS_TIMEOUT"].flatMap(Double.init),
            optional: env["HARNESS_OPTIONAL"].map { $0 == "1" || $0 == "true" },
            screenshot: env["HARNESS_SCREENSHOT"]
        )
    }
}

struct StepResult: Encodable {
    var index: Int
    var op: String
    var label: String
    /// `pass`, `fail` (assertion) or `infra` (app not running, runner problem).
    var status: String
    var seconds: Double
    var message: String
    var screenshot: String
    /// Side effects worth reporting, e.g. that the open-URL dialog was dismissed.
    var note: String
}

struct StepFailure: Error {
    var message: String
    var infra = false
}
