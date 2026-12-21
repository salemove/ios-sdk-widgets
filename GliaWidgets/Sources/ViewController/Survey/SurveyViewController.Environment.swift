import Foundation
@_spi(GliaWidgets) internal import GliaCoreSDK

extension Survey.ViewController {
    struct Environment {
        var log: CoreSdkClient.Logger
        @Dependency(\.widgets.openTelemetry) var openTelemetry: OpenTelemetry
    }
}

extension Survey.ViewController.Environment {
    static func create(with environment: EngagementCoordinator.Environment) -> Self {
        .init(log: environment.log)
    }
}

#if DEBUG
extension Survey.ViewController.Environment {
    static func mock(
        log: CoreSdkClient.Logger = .mock
    ) -> Self {
        .init(log: log)
    }
}
#endif
