import GliaWidgets

/// Engagement state exposed to UI automation through the
/// `harness_engagement_state` accessibility marker.
enum HarnessEngagementState: String {
    case unconfigured
    case idle
    case queued
    case engagedChat = "engaged_chat"
    case engagedAudio = "engaged_audio"
    case engagedVideo = "engaged_video"
    case engagedUnknown = "engaged_unknown"
    case secureMessaging = "secure_messaging"
    case ended
}

extension HarnessEngagementState {
    /// Snapshot of what the test app can observe about the engagement.
    struct Inputs: Equatable {
        var isConfigured: Bool
        /// Kind of the engagement screen the SDK presents, `nil` when no engagement screen exists.
        var presentedKind: EngagementKind?
        var hasOperatorEngagement: Bool
        var hadOperatorEngagement: Bool
        var hasEnded: Bool
    }

    init(_ inputs: Inputs) {
        guard let presentedKind = inputs.presentedKind else {
            if inputs.hasEnded {
                self = .ended
            } else {
                self = inputs.isConfigured ? .idle : .unconfigured
            }
            return
        }

        guard inputs.hasOperatorEngagement else {
            if inputs.hadOperatorEngagement {
                self = .ended
            } else if case .messaging = presentedKind {
                self = .secureMessaging
            } else {
                self = .queued
            }
            return
        }

        switch presentedKind {
        case .chat:
            self = .engagedChat
        case .audioCall:
            self = .engagedAudio
        case .videoCall:
            self = .engagedVideo
        case .none, .messaging:
            self = .engagedUnknown
        @unknown default:
            self = .engagedUnknown
        }
    }
}
