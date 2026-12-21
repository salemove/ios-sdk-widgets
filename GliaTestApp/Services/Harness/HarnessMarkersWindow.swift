import UIKit

/// Exposes harness state to UI automation as accessibility values.
///
/// The markers live in their own window above every SDK window, because views
/// behind the SDK's full screen engagement screen leave the accessibility tree.
/// The window is one point tall, transparent, never key, has no root view
/// controller (so the SDK never picks it to present on) and ignores touches.
final class HarnessMarkersWindow: UIWindow {
    enum Identifier {
        static let engagementState = "harness_engagement_state"
        static let authState = "harness_auth_state"
        static let lastError = "harness_last_error"
    }

    private let engagementStateMarker = HarnessMarkersWindow.makeMarker(identifier: Identifier.engagementState)
    private let authStateMarker = HarnessMarkersWindow.makeMarker(identifier: Identifier.authState)
    private let lastErrorMarker = HarnessMarkersWindow.makeMarker(identifier: Identifier.lastError)

    override init(windowScene: UIWindowScene) {
        super.init(windowScene: windowScene)
        // Above the SDK alert window, which uses `.alert + 1`.
        windowLevel = .alert + 2
        frame = CGRect(x: 0, y: 0, width: 3, height: 1)
        backgroundColor = .clear
        isUserInteractionEnabled = false

        [engagementStateMarker, authStateMarker, lastErrorMarker].enumerated().forEach { offset, marker in
            marker.frame = CGRect(x: CGFloat(offset), y: 0, width: 1, height: 1)
            addSubview(marker)
        }
        isHidden = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        nil
    }

    func update(engagementState: String, authState: String, lastError: String) {
        engagementStateMarker.accessibilityValue = engagementState
        authStateMarker.accessibilityValue = authState
        lastErrorMarker.accessibilityValue = lastError
    }

    private static func makeMarker(identifier: String) -> UIView {
        let marker = UIView()
        marker.backgroundColor = .clear
        marker.isAccessibilityElement = true
        marker.accessibilityIdentifier = identifier
        marker.accessibilityLabel = identifier
        marker.accessibilityValue = ""
        return marker
    }
}
