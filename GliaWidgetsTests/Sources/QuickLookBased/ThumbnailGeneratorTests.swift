@testable import GliaWidgets
import QuickLook
import XCTest

final class ThumbnailGeneratorTests: XCTestCase {
    private let fileURL = URL(fileURLWithPath: "/tmp/photo.jpeg")

    func test_createImageThumbnail_requestsPixelSizeForScreenScale() {
        var capturedRequest: QLThumbnailGenerator.Request?
        let generator = QuickLookBased.ThumbnailGenerator(
            generateBestRepresentation: { request, _ in capturedRequest = request }
        )

        generator.createImageThumbnail(
            fileURL: fileURL,
            size: CGSize(width: 53, height: 53),
            scale: 3
        ) { _ in }

        XCTAssertEqual(capturedRequest?.size, CGSize(width: 159, height: 159))
        XCTAssertEqual(capturedRequest?.scale, 1)
        XCTAssertEqual(capturedRequest?.representationTypes, .thumbnail)
    }

    func test_createImageThumbnail_completesWithGeneratedImage() {
        let image = UIImage()
        let generator = QuickLookBased.ThumbnailGenerator(
            generateBestRepresentation: { _, completion in
                completion(.init(uiImage: image), nil)
            }
        )
        var receivedImage: UIImage?

        generator.createImageThumbnail(
            fileURL: fileURL,
            size: CGSize(width: 53, height: 53),
            scale: 2
        ) { receivedImage = $0 }

        XCTAssertTrue(receivedImage === image)
    }

    func test_createImageThumbnail_completesWithNilWhenGenerationFails() {
        let generator = QuickLookBased.ThumbnailGenerator(
            generateBestRepresentation: { _, completion in
                completion(nil, NSError(domain: "test", code: 1))
            }
        )
        var completionCalls = 0
        var receivedImage: UIImage? = UIImage()

        generator.createImageThumbnail(
            fileURL: fileURL,
            size: CGSize(width: 53, height: 53),
            scale: 2
        ) {
            completionCalls += 1
            receivedImage = $0
        }

        XCTAssertEqual(completionCalls, 1)
        XCTAssertNil(receivedImage)
    }
}
