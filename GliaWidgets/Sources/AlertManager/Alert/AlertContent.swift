import UIKit

struct AlertContent {
    var accessibilityIdentifier: String?
    var titleImage: UIImage?
    var title: String?
    var message: String?
    var linkButtons: [ActionButton.Props] = []
    /// Listed from the declining to the confirming action. Rendered leading to trailing
    /// when actions are laid out horizontally, and bottom to top when vertically.
    var actions: [ActionButton.Props] = []
    var showsCloseButton = false
    var closeTapped: (@MainActor () async -> Void)?
    var showsPoweredBy = false
}
