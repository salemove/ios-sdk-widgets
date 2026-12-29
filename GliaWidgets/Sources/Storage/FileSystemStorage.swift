import Foundation

class FileSystemStorage: DataStorage {
    enum Directory {
        case caches(FoundationBased.FileManager)

        var url: URL {
            switch self {
            case let .caches(fileManager):
                let paths = fileManager.urlsForDirectoryInDomainMask(
                        .cachesDirectory,
                        .userDomainMask
                )
                return paths[0]
                    .appendingPathComponent("GliaWidgets", isDirectory: true)
                    .appendingPathComponent("Attachments", isDirectory: true)
            }
        }
    }

    enum Expiration {
        case none
        case seconds(Double)
    }

    private let directory: Directory
    private let expiration: Expiration
    var environment: Environment

    init(
        directory: Directory,
        expiration: Expiration = .none,
        environment: Environment
    ) {
        self.directory = directory
        self.expiration = expiration
        self.environment = environment
        createStorage()
    }

    deinit {
        sweep()
    }

    func store(_ data: Data, for key: String) {
        guard let url = storageURL(for: key) else { return }

        if !environment.fileManager.fileExistsAtPath(url.deletingPathExtension().path) {
            try? environment.fileManager.createDirectoryAtUrlWithIntermediateDirectories(
                url, // atURL
                true, // withIntermediateDirectories
                nil // attributes
            )
        }

        if environment.fileManager.fileExistsAtPath(url.path) {
            try? environment.fileManager.removeItemAtUrl(url)
        }

        try? environment.data.writeDataToUrl(data, url)
    }

    func store(from url: URL, for key: String) {
        let sourcePath = url.path
        guard let targetUrl = storageURL(for: key) else { return }

        if !environment.fileManager.fileExistsAtPath(targetUrl.deletingPathExtension().path) {
            try? environment.fileManager.createDirectoryAtUrlWithIntermediateDirectories(
                targetUrl, // atURL
                true, // withIntermediateDirectories
                nil // attributes
            )
        }

        if environment.fileManager.fileExistsAtPath(targetUrl.path) {
            try? environment.fileManager.removeItemAtUrl(targetUrl)
        }

        try? environment.fileManager.copyItemAtPath(sourcePath, targetUrl.path)
    }

    func url(for key: String) -> URL? {
        storageURL(for: key)
    }

    func data(for key: String) -> Data? {
        guard let url = storageURL(for: key) else { return nil }
        return try? environment.data.dataWithContentsOfFileUrl(url)
    }

    func hasData(for key: String) -> Bool {
        guard let url = storageURL(for: key) else { return false }
        return environment.fileManager.fileExistsAtPath(url.path)
    }

    func removeData(for key: String) {
        guard let url = storageURL(for: key) else { return }
        try? environment.fileManager.removeItemAtPath(url.path)
    }

    /// Deletes every stored attachment. The folder itself stays, because open storages expect it to exist.
    static func removeAllData(in directory: Directory, fileManager: FoundationBased.FileManager) {
        let root = directory.url
        let entries = (try? fileManager.contentsOfDirectoryAtPath(root.path)) ?? []
        for entry in entries {
            try? fileManager.removeItemAtPath(root.appendingPathComponent(entry).path)
        }
    }

    // Attachment ids and names come from remote messages, so a key must never resolve outside the root.
    private func storageURL(for key: String) -> URL? {
        let components = key.split(separator: "/").map(String.init)
        guard
            let lastComponent = components.last,
            components.allSatisfy(Self.isSafePathComponent)
        else { return nil }

        let rootUrl = directory.url
        var url = rootUrl
        for component in components.dropLast() {
            url.appendPathComponent(component, isDirectory: true)
        }
        url.appendPathComponent(lastComponent)

        let rootPath = rootUrl.standardizedFileURL.path
        guard url.standardizedFileURL.path.hasPrefix(rootPath + "/") else { return nil }
        return url
    }

    private static func isSafePathComponent(_ component: String) -> Bool {
        component != "." && component != ".."
    }

    private func createStorage() {
        try? environment.fileManager.createDirectoryAtUrlWithIntermediateDirectories(
            directory.url, // atURL
            true, // withIntermediateDirectories
            nil // attributes
        )
    }

    private func sweep() {
        guard case .seconds(let expirationSeconds) = expiration else { return }

        let now = environment.date().timeIntervalSince1970
        let files = try? environment.fileManager.contentsOfDirectoryAtPath(directory.url.path)

        files?.forEach {
            let filePath = directory.url.appendingPathComponent($0).path
            if let attributes = try? environment.fileManager.attributesOfItemAtPath(filePath),
               let created = attributes[FileAttributeKey.creationDate] as? Date,
               created.timeIntervalSince1970 + expirationSeconds < now {
                try? environment.fileManager.removeItemAtPath(filePath)
            }
        }
    }
}
