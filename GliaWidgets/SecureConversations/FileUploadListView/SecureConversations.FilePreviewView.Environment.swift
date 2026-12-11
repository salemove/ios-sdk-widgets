@_spi(GliaWidgets) internal import GliaCoreSDK
import Foundation

extension SecureConversations.FilePreviewView {
    struct Environment {
        var uiScreen: UIKitBased.UIScreen
        @Dependency(\.widgets.thumbnailGenerator) var thumbnailGenerator: QuickLookBased.ThumbnailGenerator
    }
}

extension SecureConversations.FilePreviewView.Environment {
    static func create(with environment: SecureConversations.FileUploadView.Environment) -> Self {
        .init(uiScreen: environment.uiScreen)
    }
}
