@_spi(GliaWidgets) internal import GliaCoreSDK
@testable import GliaWidgets
import QuickLook
import XCTest

final class FilePreviewViewTests: XCTestCase {
    private var requests: [QLThumbnailGenerator.Request] = []
    private var pendingCompletions: [(QuickLookBased.ThumbnailRepresentation?, Error?) -> Void] = []

    private var previousGenerator: QuickLookBased.ThumbnailGenerator?

    override func setUp() {
        super.setUp()
        requests = []
        pendingCompletions = []
        previousGenerator = DependencyContainer.current.widgets.thumbnailGenerator
        DependencyContainer.current.widgets.thumbnailGenerator = .init(
            generateBestRepresentation: { [weak self] request, completion in
                self?.requests.append(request)
                self?.pendingCompletions.append(completion)
            }
        )
    }

    override func tearDown() {
        if let previousGenerator {
            DependencyContainer.current.widgets.thumbnailGenerator = previousGenerator
        }
        super.tearDown()
    }

    func test_fileKind_requestsFullQualityThumbnailAtScreenScale() {
        let view = makeView(screenScale: 3)

        view.kind = .file(.mock())

        XCTAssertEqual(requests.map(\.size), [CGSize(width: 156, height: 156)])
        XCTAssertEqual(requests.map(\.representationTypes), [.thumbnail])
    }

    func test_fileKind_showsGeneratedThumbnail() {
        let view = makeView(screenScale: 2)
        let image = UIImage()

        view.kind = .file(.mock())
        pendingCompletions[0](.init(uiImage: image), nil)

        XCTAssertTrue(view.previewImage === image)
    }

    private func makeView(screenScale: CGFloat) -> FilePreviewView {
        var screen = UIKitBased.UIScreen.mock
        screen.scale = { screenScale }
        return FilePreviewView(
            with: FileUploadStyle.initial.enabled.filePreview,
            environment: .init(uiScreen: screen)
        )
    }
}

private extension FilePreviewView {
    var previewImage: UIImage? {
        subviews.compactMap { $0 as? UIImageView }.first?.image
    }
}
