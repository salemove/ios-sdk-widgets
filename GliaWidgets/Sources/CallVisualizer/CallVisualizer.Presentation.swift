import UIKit

extension CallVisualizer {
    enum Presentation {
        case alert(WeakReference<UIViewController>)
        case embedded(
            WeakReference<UIView>,
            onEngagementAccepted: (() -> Void)
        )
    }
}
