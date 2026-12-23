import Foundation
@testable import GliaWidgets
import XCTest

class FileDownloadTests: XCTestCase {
    typealias FetchFile = FileDownload.Environment.FetchFile

    @MainActor
    func test_downloadStoresOffMainBeforePublishingCompletionOnMain() async {
        let stored = expectation(description: "Downloaded file stored")
        let completed = expectation(description: "Download completion published")
        let expectedData = Data("attachment".utf8)
        var data = FoundationBased.Data.mock
        data.writeDataToUrl = { receivedData, _ in
            XCTAssertFalse(Thread.isMainThread)
            XCTAssertEqual(receivedData, expectedData)
            stored.fulfill()
        }
        let storage = FileSystemStorage.mock(environment: .mock(data: data))
        var environment = FileDownload.Environment.mock
        environment.fetchFile = { _, _ in .init(data: expectedData) }
        let download = FileDownload.mock(
            file: .mock(id: "file", url: URL(string: "https://example.test/file"), name: "file"),
            storage: storage,
            environment: environment
        )
        download.state.addObserver(self) { state, _ in
            guard case .downloaded = state else { return }
            XCTAssertTrue(Thread.isMainThread)
            completed.fulfill()
        }

        await download.startDownload()

        await fulfillment(of: [stored, completed], timeout: 1, enforceOrder: true)
    }

    @MainActor
    func test_repeatedStartDoesNotDownloadAnInFlightOrCompletedFileAgain() async {
        let started = expectation(description: "Download started")
        var continuation: CheckedContinuation<CoreSdkClient.EngagementFileData, Never>?
        var requests = 0
        var environment = FileDownload.Environment.mock
        environment.fetchFile = { _, _ in
            requests += 1
            if requests > 1 { return .mock() }
            return await withCheckedContinuation {
                continuation = $0
                started.fulfill()
            }
        }
        let download = FileDownload.mock(
            file: .mock(id: "file", url: URL(string: "https://example.test/file"), name: "file"),
            environment: environment
        )
        let task = Task { await download.startDownload() }
        await fulfillment(of: [started], timeout: 1)

        await download.startDownload()
        XCTAssertEqual(requests, 1)
        continuation?.resume(returning: .mock())
        await task.value
        await download.startDownload()
        XCTAssertEqual(requests, 1)
    }

    @MainActor
    func test_autoDownloadStartsAllImagesWithoutWaitingForTheFirst() async {
        let started = expectation(description: "Both images started")
        started.expectedFulfillmentCount = 2
        var continuations: [CheckedContinuation<CoreSdkClient.EngagementFileData, Never>] = []
        var environment = FileDownloader.Environment.create(with: ChatViewModel.Environment.mock)
        environment.createFileDownload = FileDownload.init(with:storage:environment:)
        environment.fetchFile = { _, _ in
            await withCheckedContinuation {
                continuations.append($0)
                started.fulfill()
            }
        }
        let downloader = FileDownloader(environment: environment)
        let files = ["first", "second"].map {
            ChatEngagementFile(
                id: $0, url: URL(string: "https://example.test/\($0).png"),
                name: "\($0).png", size: 1, contentType: "image/png", isDeleted: false
            )
        }
        _ = downloader.downloads(for: files, autoDownload: .images)

        await fulfillment(of: [started], timeout: 1)
        for continuation in continuations {
            continuation.resume(returning: .mock())
        }
    }

    func testFetchForEngagementFileChoosesRespectiveEndpoint() throws {
        let mockId = UUID.mock.uuidString
        let engagementFileUrl = try XCTUnwrap(
            URL(string: "https://mock.mock.mock.moc/engagements/\(mockId)/files/\(mockId)")
        )
        let secureMessagingFileUrl = try XCTUnwrap(
            URL(string: "https://mock.mock.mock.moc/messaging/files/\(mockId)")
        )

        let generalFileUrl = try XCTUnwrap(
            URL(string: "https://mock.mock.mock.moc")
        )

        enum Fetch: Equatable {
            case engagement
            case secureMessaging
        }

        let env = FetchFile.Environment(
            fetchFile: { _, _ in .mock() },
            downloadSecureFile: { _, _ in .mock() }
        )

        func evaluateFile(_ file: CoreSdkClient.EngagementFile) -> Fetch {
            switch FetchFile.fetchForEngagementFile(file, environment: env) {
            case .fromEngagement:
                return .engagement
            case .fromSecureMessaging:
                return .secureMessaging
            }
        }

        XCTAssertEqual(evaluateFile(.init(url: engagementFileUrl)), .engagement)
        XCTAssertEqual(evaluateFile(.init(url: secureMessagingFileUrl)), .secureMessaging)
        XCTAssertEqual(evaluateFile(.init(url: generalFileUrl)), .engagement)
    }

    func testAccessibilityStrings() {
        let strings = [
            "download",
            "downloading",
            "downloaded",
            "error"
        ]

        let states: [FileDownload.State] = [
            .none,
            .downloading(progress: .init(with: 0)),
            .downloaded(.mock()),
            .error(.network)
        ]

        XCTAssertEqual(states.map(\.accessibilityString), strings)
    }

    func test_storageFileNameKeepsOnlyLastPathComponent() {
        let expectations: [(name: String, storageFileName: String?)] = [
            ("../../evil.png", "evil.png"),
            ("a/b/c.pdf", "c.pdf"),
            ("report.pdf", "report.pdf"),
            ("my..file.png", "my..file.png"),
            ("dir/", "dir"),
            ("", nil),
            ("/", nil),
            (".", nil),
            ("..", nil),
            ("x/..", nil)
        ]

        for expectation in expectations {
            XCTAssertEqual(
                FileDownload.storageFileName(from: expectation.name),
                expectation.storageFileName,
                "name: \"\(expectation.name)\""
            )
        }
    }

    @MainActor
    func test_traversalNameIsStoredUnderFileIdFolder() async {
        let stored = expectation(description: "Downloaded file stored")
        var writtenUrl: URL?
        var data = FoundationBased.Data.mock
        data.writeDataToUrl = { _, url in
            writtenUrl = url
            stored.fulfill()
        }
        let storage = FileSystemStorage.mock(environment: .mock(data: data))
        var environment = FileDownload.Environment.mock
        environment.fetchFile = { _, _ in .mock() }
        let download = FileDownload.mock(
            file: .mock(id: "file", url: URL(string: "https://example.test/file"), name: "../../evil.png"),
            storage: storage,
            environment: environment
        )

        await download.startDownload()

        await fulfillment(of: [stored], timeout: 1)
        XCTAssertEqual(
            writtenUrl,
            URL.mock
                .appendingPathComponent("GliaWidgets", isDirectory: true)
                .appendingPathComponent("Attachments", isDirectory: true)
                .appendingPathComponent("file", isDirectory: true)
                .appendingPathComponent("evil.png")
        )
    }

    @MainActor
    func test_unusableNameFailsWithoutFetching() async {
        await assertDownloadFailsWithoutFetching(name: "..")
    }

    @MainActor
    func test_missingNameFailsWithoutFetching() async {
        await assertDownloadFailsWithoutFetching(name: nil)
    }
}

private extension FileDownloadTests {
    @MainActor
    func assertDownloadFailsWithoutFetching(
        name: String?,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async {
        var environment = FileDownload.Environment.mock
        environment.fetchFile = { _, _ in
            XCTFail("File must not be fetched", file: file, line: line)
            return .mock()
        }
        let download = FileDownload.mock(
            file: .mock(id: "file", url: URL(string: "https://example.test/file"), name: name),
            environment: environment
        )

        await download.startDownload()

        guard case .error(.generic) = download.state.value else {
            return XCTFail("Expected .error(.generic), got \(download.state.value)", file: file, line: line)
        }
    }
}
