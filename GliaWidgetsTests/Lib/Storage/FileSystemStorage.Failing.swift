@testable import GliaWidgets

extension FileSystemStorage {
    static let failing = FileSystemStorage(
        directory: .caches(.failing),
        environment: .failing
    )
}
