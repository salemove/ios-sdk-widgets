import Foundation
import UIKit
import QuickLook

extension QuickLookBased.ThumbnailGenerator {
    static func live(_ generator: QLThumbnailGenerator) -> Self {
        return .init(
            generateBestRepresentation: { request, completion in
                generator.generateBestRepresentation(for: request) { thumbnail, error in
                    completion(thumbnail.map(QuickLookBased.ThumbnailRepresentation.init(live:)), error)
                }
            }
        )
    }
}

extension QuickLookBased.ThumbnailRepresentation {
    init(live: QLThumbnailRepresentation) {
        self.uiImage = live.uiImage
    }
}
