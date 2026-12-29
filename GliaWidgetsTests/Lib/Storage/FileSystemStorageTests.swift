@testable import GliaWidgets
import XCTest

class FileSystemStorageTests: XCTestCase {
    func test_init_createsDirectoryWithExpectedParams() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        var resultCreateDirUrl = URL(fileURLWithPath: "/")
        var shouldCreateIntermDirs = false
        var fileAttribs: [FileAttributeKey: Any]? = [:]

        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { url, createIntermediate, attribs in
            resultCreateDirUrl = url
            shouldCreateIntermDirs = createIntermediate
            fileAttribs = attribs
        }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager
        _ = FileSystemStorage(
            directory: .caches(fileManager),
            environment: env
        )

        XCTAssertEqual(resultCreateDirUrl, expectedDirUrl)
        XCTAssertTrue(shouldCreateIntermDirs)
        XCTAssertNil(fileAttribs)
    }

    func test_removeAllDataDeletesEntriesButKeepsRoot() throws {
        let caches = Foundation.FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? Foundation.FileManager.default.removeItem(at: caches) }
        var fileManager = FoundationBased.FileManager.live
        fileManager.urlsForDirectoryInDomainMask = { _, _ in [caches] }
        let directory = FileSystemStorage.Directory.caches(fileManager)
        let storage = FileSystemStorage(
            directory: directory,
            environment: .init(fileManager: fileManager, data: .live, date: Date.init)
        )
        let photo = directory.url.appendingPathComponent("photo.jpg")
        try Data("photo".utf8).write(to: photo)
        let attachmentFolder = directory.url.appendingPathComponent("file-id", isDirectory: true)
        try Foundation.FileManager.default.createDirectory(at: attachmentFolder, withIntermediateDirectories: true)
        try Data("file".utf8).write(to: attachmentFolder.appendingPathComponent("file.pdf"))
        XCTAssertTrue(storage.hasData(for: "file-id/file.pdf"))

        FileSystemStorage.removeAllData(in: directory, fileManager: fileManager)

        XCTAssertEqual(try Foundation.FileManager.default.contentsOfDirectory(atPath: directory.url.path), [])
    }

    func test_deinit_deletesFilesIfExpired() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let expectedFile = "file.mock"
        var contents = [expectedFile]
        fileManager.contentsOfDirectoryAtPath = { _ in
            return contents
        }
        let fileDate = Date(timeIntervalSince1970: .zero)
        let nowDate = Date(timeIntervalSince1970: 1)
        fileManager.attributesOfItemAtPath = { _ in
            [FileAttributeKey.creationDate: fileDate]
        }

        var itemToBeRemoved = ""

        fileManager.removeItemAtPath = { item in
            itemToBeRemoved = item
            contents.removeLast()
        }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager
        env.date = { nowDate }

        var fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .seconds(.zero),
            environment: env
        )

        fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            environment: env
        )

        _ = fileStorage
        XCTAssertEqual(itemToBeRemoved, expectedDirUrl.appendingPathComponent(expectedFile).path)
        XCTAssertTrue(contents.isEmpty)
    }

    func test_deinit_leavesFilesUntouchedIfNotExpired() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }
        let expectedFile = "file.mock"
        let contents = [expectedFile]
        fileManager.contentsOfDirectoryAtPath = { _ in
            return contents
        }
        let fileDate = Date(timeIntervalSince1970: .zero)
        let nowDate = Date(timeIntervalSince1970: .zero)
        fileManager.attributesOfItemAtPath = { _ in
            [FileAttributeKey.creationDate: fileDate]
        }
        var isRemoveCalled = false
        fileManager.removeItemAtPath = { _ in
            isRemoveCalled = true
        }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager
        env.date = { nowDate }

        var fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .seconds(.zero),
            environment: env
        )

        fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            environment: env
        )
        _ = fileStorage
        XCTAssertFalse(isRemoveCalled)
    }

    func test_storeDataForKeyRemovesExistingFileAndWriteDataToFileUrl() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager

        let fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .none,
            environment: env
        )

        let expectedKey = "mockKey"
        fileStorage.environment.fileManager = .failing
        var resultPath = ""
        fileStorage.environment.fileManager.fileExistsAtPath = { path in
            resultPath = path
            return true
        }

        var resultUrl = URL(fileURLWithPath: "/")
        fileStorage.environment.fileManager.removeItemAtUrl = { url in
            resultUrl = url
        }

        var resultWriteUrl = URL(fileURLWithPath: "/")
        fileStorage.environment.data.writeDataToUrl = { _, url in
            resultWriteUrl = url
        }

        fileStorage.store(.mock, for: expectedKey)

        XCTAssertEqual(resultPath, expectedDirUrl.appendingPathComponent(expectedKey).path)
        XCTAssertEqual(resultUrl, expectedDirUrl.appendingPathComponent(expectedKey))
        XCTAssertEqual(resultWriteUrl, expectedDirUrl.appendingPathComponent(expectedKey))
    }

    func test_storeDataForKeyCreatesDirectoryForKeyIfNeeded() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager

        let fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .none,
            environment: env
        )

        let expectedKey = "mockKey"
        fileStorage.environment.fileManager = .failing
        fileStorage.environment.fileManager.fileExistsAtPath = { _ in
            return false
        }

        var expectedCreateDirUrl = URL.attachmentsTestRoot
        var createIntermediateDirs = false
        var fileAttribs: [FileAttributeKey: Any]? = [:]

        fileStorage.environment.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { url, shouldCreate, attribs in
            expectedCreateDirUrl = url
            createIntermediateDirs = shouldCreate
            fileAttribs = attribs
        }

        fileStorage.environment.fileManager.removeItemAtUrl = { _ in }
        fileStorage.environment.data.writeDataToUrl = { _, _ in }
        fileStorage.store(.mock, for: expectedKey)
        XCTAssertEqual(expectedCreateDirUrl, expectedDirUrl.appendingPathComponent(expectedKey))
        XCTAssertTrue(createIntermediateDirs)
        XCTAssertNil(fileAttribs)
    }

    func test_storeFromUrlForKeyRemovesExistingFileAndCopiesFileToPath() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager

        let fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .none,
            environment: env
        )

        fileStorage.environment.fileManager = .failing
        fileStorage.environment.fileManager.fileExistsAtPath = { _ in true }
        let expectedKey = "mockFileKey"
        let expectedFileUrl = expectedDirUrl.appendingPathComponent(expectedKey)
        var copiedPathResult = ""
        var removedUrlResult = URL.attachmentsTestRoot
        fileStorage.environment.fileManager.removeItemAtUrl = { url in
            removedUrlResult = url
        }

        fileStorage.environment.fileManager.copyItemAtPath = { _, toPath in
            copiedPathResult = toPath
        }
        fileStorage.store(from: expectedFileUrl, for: expectedKey)

        XCTAssertEqual(copiedPathResult, expectedFileUrl.path)
        XCTAssertEqual(removedUrlResult, expectedFileUrl)
    }

    func test_storeFromUrlForKeyCreatesIntermediateDirsForFilePathIfNeeded() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager

        let fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .none,
            environment: env
        )

        fileStorage.environment.fileManager = .failing
        fileStorage.environment.fileManager.fileExistsAtPath = { _ in false }
        let expectedKey = "mockFileKey"
        let expectedFileUrl = expectedDirUrl.appendingPathComponent(expectedKey)
        var copiedPathResult = ""
        var resultCreateDirUrl = URL.attachmentsTestRoot
        var shouldCreateIntemediate = false
        var fileAttribs: [FileAttributeKey: Any]? = [:]
        fileStorage.environment.fileManager.createDirectoryAtUrlWithIntermediateDirectories = { url, shouldCreate, attribs in
            resultCreateDirUrl = url
            shouldCreateIntemediate = shouldCreate
            fileAttribs = attribs
        }

        fileStorage.environment.fileManager.copyItemAtPath = { _, toPath in
            copiedPathResult = toPath
        }
        fileStorage.store(from: expectedFileUrl, for: expectedKey)

        XCTAssertEqual(copiedPathResult, expectedFileUrl.path)
        XCTAssertEqual(resultCreateDirUrl, expectedFileUrl)
        XCTAssertTrue(shouldCreateIntemediate)
        XCTAssertNil(fileAttribs)
    }

    func test_urlForKeyReturnsExpectedUrl() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager

        let fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .none,
            environment: env
        )

        let key = "mockKey"
        XCTAssertEqual(fileStorage.url(for: key), expectedDirUrl.appendingPathComponent(key))
    }

    func test_hasDataForKeyReturnsData() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager

        let fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .none,
            environment: env
        )

        let key = "mockKey"
        let expectedData = Data.mock
        fileStorage.environment.data.dataWithContentsOfFileUrl = { _ in expectedData }
        XCTAssertEqual(fileStorage.data(for: key), expectedData)
    }

    func test_hasDataReturnsTrueIfFileExists() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager

        let fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .none,
            environment: env
        )

        let key = "mockKey"
        fileStorage.environment.fileManager.fileExistsAtPath = { _ in true }
        XCTAssertTrue(fileStorage.hasData(for: key))
    }

    func test_hasDataReturnsFalseIfFileDoesNotExist() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager

        let fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .none,
            environment: env
        )

        let key = "mockKey"
        fileStorage.environment.fileManager.fileExistsAtPath = { _ in false }
        XCTAssertFalse(fileStorage.hasData(for: key))
    }

    func test_removeDataRemovesFile() {
        var fileManager = FoundationBased.FileManager.failing
        let expectedDirUrl = URL.attachmentsTestRoot
        fileManager.urlsForDirectoryInDomainMask = { _, _ in
            [URL.cachesTestDirectory]
        }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager

        let fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .none,
            environment: env
        )

        let key = "mockKey"
        var fileToBeRemoved = ""
        fileStorage.environment.fileManager.removeItemAtPath = { path in
            fileToBeRemoved = path
        }
        fileStorage.removeData(for: key)
        XCTAssertEqual(fileToBeRemoved, expectedDirUrl.appendingPathComponent(key).path)
    }
}

// MARK: - Path traversal

extension FileSystemStorageTests {
    func test_rootIsGliaAttachmentsFolderInCaches() {
        var fileManager = FoundationBased.FileManager.failing
        var requestedDirectory: FileManager.SearchPathDirectory?
        var requestedDomain: FileManager.SearchPathDomainMask?
        fileManager.urlsForDirectoryInDomainMask = { directory, domain in
            requestedDirectory = directory
            requestedDomain = domain
            return [URL.cachesTestDirectory]
        }
        var createdDirectoryUrl: URL?
        var createsIntermediateDirectories = false
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { url, createIntermediate, _ in
            createdDirectoryUrl = url
            createsIntermediateDirectories = createIntermediate
        }
        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager

        _ = FileSystemStorage(directory: .caches(fileManager), environment: env)

        XCTAssertEqual(requestedDirectory, .cachesDirectory)
        XCTAssertEqual(requestedDomain, .userDomainMask)
        XCTAssertEqual(createdDirectoryUrl?.path, "/mock/Caches/GliaWidgets/Attachments")
        XCTAssertTrue(createsIntermediateDirectories)
    }

    func test_unsafeKeysAreRejectedWithoutTouchingFileSystem() {
        let fileStorage = makeStorageWithFailingFileSystem()
        let unsafeKeys = [
            "",
            "/",
            "..",
            ".",
            "../evil",
            "id/../../evil",
            "id/./name",
            "id/..",
            "../../Library/Preferences/x.plist"
        ]

        for key in unsafeKeys {
            XCTAssertNil(fileStorage.url(for: key), "url(for: \"\(key)\")")
            XCTAssertFalse(fileStorage.hasData(for: key), "hasData(for: \"\(key)\")")
            XCTAssertNil(fileStorage.data(for: key), "data(for: \"\(key)\")")
            fileStorage.store(Data(), for: key)
            fileStorage.store(from: URL.attachmentsTestRoot, for: key)
            fileStorage.removeData(for: key)
        }
    }

    func test_nestedSafeKeyResolvesUnderRoot() {
        let root = URL.attachmentsTestRoot
        let fileStorage = makeStorageWithFailingFileSystem()

        XCTAssertEqual(
            fileStorage.url(for: "fileId/name.png"),
            root
                .appendingPathComponent("fileId", isDirectory: true)
                .appendingPathComponent("name.png")
        )
    }

    func test_namesContainingDotsAreAllowed() {
        let root = URL.attachmentsTestRoot
        let fileStorage = makeStorageWithFailingFileSystem()

        XCTAssertEqual(
            fileStorage.url(for: "id/my..file.png"),
            root
                .appendingPathComponent("id", isDirectory: true)
                .appendingPathComponent("my..file.png")
        )
        XCTAssertEqual(
            fileStorage.url(for: "id/.hidden"),
            root
                .appendingPathComponent("id", isDirectory: true)
                .appendingPathComponent(".hidden")
        )
    }
}

private extension FileSystemStorageTests {
    func makeStorageWithFailingFileSystem() -> FileSystemStorage {
        var fileManager = FoundationBased.FileManager.failing
        fileManager.urlsForDirectoryInDomainMask = { _, _ in [URL.cachesTestDirectory] }
        fileManager.createDirectoryAtUrlWithIntermediateDirectories = { _, _, _ in }

        var env = FileSystemStorage.Environment.failing
        env.fileManager = fileManager

        let fileStorage = FileSystemStorage(
            directory: .caches(fileManager),
            expiration: .none,
            environment: env
        )
        fileStorage.environment.fileManager = .failing
        fileStorage.environment.data = .failing
        return fileStorage
    }
}

private extension URL {
    // `URL.mockFilePath` is relative, and appending to it drops its base on iOS,
    // so containment checks need an absolute root.
    static let cachesTestDirectory = URL(fileURLWithPath: "/mock/Caches", isDirectory: true)
    static let attachmentsTestRoot = URL(fileURLWithPath: "/mock/Caches/GliaWidgets/Attachments", isDirectory: true)
}
