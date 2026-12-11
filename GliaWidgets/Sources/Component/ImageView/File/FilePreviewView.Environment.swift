@_spi(GliaWidgets) internal import GliaCoreSDK
import Foundation

extension FilePreviewView {
    struct Environment {
        var uiScreen: UIKitBased.UIScreen
        @Dependency(\.widgets.thumbnailGenerator) var thumbnailGenerator: QuickLookBased.ThumbnailGenerator
    }
}

extension FilePreviewView.Environment {
    static func create(with environment: ChatFileDownloadContentView.Environment) -> Self {
        .init(uiScreen: environment.uiScreen)
    }
}
