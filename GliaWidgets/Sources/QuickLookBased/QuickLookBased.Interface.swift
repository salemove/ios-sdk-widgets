@_spi(GliaWidgets) internal import GliaCoreSDK
import Foundation
import QuickLook
import UIKit

enum QuickLookBased {
    struct ThumbnailGenerator {
        var generateBestRepresentation: (QLThumbnailGenerator.Request, @escaping (QuickLookBased.ThumbnailRepresentation?, Error?) -> Void) -> Void
    }
}

extension QuickLookBased {
    struct ThumbnailRepresentation {
        var uiImage: UIImage?
    }
}

extension QuickLookBased.ThumbnailGenerator {
    /// Generates a thumbnail that fills `size` points on a screen with the given `scale`,
    /// so the result stays sharp when rendered at that size. The completion is called
    /// on the generator's queue with `nil` when no thumbnail could be produced.
    func createImageThumbnail(
        fileURL: URL,
        size: CGSize,
        scale: CGFloat,
        completion: @escaping (UIImage?) -> Void
    ) {
        let pixelSize = CGSize(width: size.width * scale, height: size.height * scale)
        let request = QLThumbnailGenerator.Request(
            fileAt: fileURL.standardizedFileURL,
            size: pixelSize,
            scale: 1,
            representationTypes: .thumbnail
        )
        generateBestRepresentation(request) { thumbnail, _ in
            completion(thumbnail?.uiImage)
        }
    }
}

extension QuickLookBased.ThumbnailGenerator {
    struct Key: DependencyKey {
        static var live: QuickLookBased.ThumbnailGenerator = .live(QLThumbnailGenerator())

        static var test: QuickLookBased.ThumbnailGenerator = .mock
    }
}

extension DependencyContainer.Widgets {
    var thumbnailGenerator: QuickLookBased.ThumbnailGenerator {
        get { self[QuickLookBased.ThumbnailGenerator.Key.self] }
        set { self[QuickLookBased.ThumbnailGenerator.Key.self] = newValue }
    }
}

/// QuickLook delivers thumbnails on a background queue; view updates need the main thread.
func onMainThread(_ work: @escaping () -> Void) {
    if Thread.isMainThread {
        work()
    } else {
        DispatchQueue.main.async(execute: work)
    }
}
