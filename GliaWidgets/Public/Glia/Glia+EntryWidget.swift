import Foundation
import Combine

extension Glia {
    /// Retrieves an instance of `EntryWidget`.
    ///
    /// - Parameters:
    ///   - queueId: The ID of the queue to use for the entry widget. When nil, the default queues will be used.
    ///
    /// - Returns:
    ///   - `EntryWidget` instance.
    public func getEntryWidget(queueId: String? = nil) throws -> EntryWidget {
        environment.openTelemetry.logger.logMethodUse(
            sdkType: .widgetsSdk,
            className: Self.self,
            methodName: "getEntryWidget",
            methodParams: ["queueId"]
        )
        return try getEntryWidget(queueId: queueId, configuration: .default)
    }

    func getEntryWidget(queueId: String?, configuration: EntryWidget.Configuration) throws -> EntryWidget {
        EntryWidget(
            queueIds: queueId.map { [$0] } ?? [],
            configuration: configuration,
            environment: .init(
                observeSecureUnreadMessageCount: environment.coreSdk.secureConversations.unreadMessageCountStream,
                queuesMonitor: queuesMonitor,
                engagementLauncher: try getEngagementLauncher(queueId: queueId),
                theme: { [weak self] in self?.theme ?? Theme() },
                log: loggerPhase.logger,
                isAuthenticated: environment.isAuthenticated,
                hasPendingInteractionPublisher: { [weak self] in
                    guard let self, let pendingInteraction else {
                        return Just(false).eraseToAnyPublisher()
                    }
                    return pendingInteraction.$hasPendingInteraction.eraseToAnyPublisher()
                }(),
                interactorPublisher: $interactor.eraseToAnyPublisher(),
                onCallVisualizerResume: { [weak self] in
                    guard let self else { return }
                    callVisualizer.resume()
                },
                combineScheduler: environment.combineScheduler
            )
        )
    }
}
