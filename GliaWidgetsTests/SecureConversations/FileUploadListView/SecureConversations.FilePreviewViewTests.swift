@_spi(GliaWidgets) internal import GliaCoreSDK
@testable import GliaWidgets
import QuickLook
import XCTest

final class SecureConversationsFilePreviewViewTests: XCTestCase {
    typealias PreviewView = SecureConversations.FilePreviewView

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

    func test_fileKind_requestsThumbnailAtScreenScale() {
        let view = makeView(screenScale: 3)

        view.props = .init(style: .mock, kind: .file(.mock(name: "photo")))

        XCTAssertEqual(requests.map(\.size), [CGSize(width: 159, height: 159)])
    }

    func test_fileKind_showsGeneratedThumbnail() {
        let view = makeView(screenScale: 2)
        let file = PreviewView.Kind.LocalFile.mock(name: "photo")
        let image = UIImage()

        view.props = .init(style: .mock, kind: .file(file))
        pendingCompletions[0](.init(uiImage: image), nil)

        XCTAssertEqual(view.imageState, .generated(image: image, file: file))
    }

    func test_fileKind_fallsBackWhenThumbnailGenerationFails() {
        let view = makeView(screenScale: 2)
        let file = PreviewView.Kind.LocalFile.mock(name: "photo")

        view.props = .init(style: .mock, kind: .file(file))
        pendingCompletions[0](nil, NSError(domain: "test", code: 1))

        XCTAssertEqual(view.imageState, .failed(file))
    }

    func test_rerenderWithSameFileWhileGenerating_requestsOnce() {
        let view = makeView(screenScale: 2)
        let file = PreviewView.Kind.LocalFile.mock(name: "photo")

        view.props = .init(style: .mock, kind: .file(file))
        view.props = .init(style: .mock, kind: .file(file))

        XCTAssertEqual(requests.count, 1)
    }

    func test_fileChangeWhileGenerating_ignoresStaleThumbnail() {
        let view = makeView(screenScale: 2)
        let first = PreviewView.Kind.LocalFile.mock(name: "first")
        let second = PreviewView.Kind.LocalFile.mock(name: "second")
        let secondImage = UIImage()

        view.props = .init(style: .mock, kind: .file(first))
        view.props = .init(style: .mock, kind: .file(second))
        pendingCompletions[0](.init(uiImage: UIImage()), nil)
        pendingCompletions[1](.init(uiImage: secondImage), nil)

        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(view.imageState, .generated(image: secondImage, file: second))
    }

    private func makeView(screenScale: CGFloat) -> PreviewView {
        var screen = UIKitBased.UIScreen.mock
        screen.scale = { screenScale }
        return PreviewView(environment: .init(uiScreen: screen))
    }
}

private extension SecureConversations.FilePreviewView.Kind.LocalFile {
    static func mock(name: String) -> Self {
        .init(
            fileExtension: "jpeg",
            fileName: name,
            fileSize: nil,
            fileSizeString: nil,
            fileInfoString: nil,
            isImage: true,
            url: URL(fileURLWithPath: "/tmp/\(name).jpeg")
        )
    }
}

private extension FilePreviewStyle {
    static let mock = FileUploadStyle.initial.enabled.filePreview
}
