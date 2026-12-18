import UIKit

extension CallVisualizer {
    class VisitorCodeViewModel: ObservableObject {
        enum ViewState: Equatable {
            case error
            case loading
            case success(visitorCode: String)

            var otelAttributeValue: String {
                switch self {
                case .loading: return OtelVisitorCodeStates.loading.rawValue
                case .error: return OtelVisitorCodeStates.error.rawValue
                case .success: return OtelVisitorCodeStates.codeShown.rawValue
                }
            }
        }

        let presentation: CallVisualizer.Presentation
        var environment: Environment
        var delegate: (Delegate) -> Void
        var timer: FoundationBased.Timer?
        var theme: Theme
        var visitorCodeExpiresAt: Date?
        @Published var viewState: ViewState = .loading {
            didSet {
                environment.openTelemetry.logger.i(.visitorCodeStateChanged) { builder in
                    builder[.visitorCodeState] = .string(self.viewState.otelAttributeValue)
                }
                scheduleVisitorCodeRefresh()
            }
        }

        init(
            presentation: CallVisualizer.Presentation,
            environment: Environment,
            theme: Theme,
            delegate: @escaping (Delegate) -> Void
        ) {
            self.presentation = presentation
            self.environment = environment
            self.delegate = delegate
            self.theme = theme
        }

        var isEmbedded: Bool {
            switch presentation {
            case .alert:
                return false
            case .embedded:
                return true
            }
        }

        var isPoweredByShown: Bool {
            theme.showsPoweredBy
        }

        var title: String {
            switch viewState {
            case .loading, .success:
                return Localization.CallVisualizer.VisitorCode.title
            case .error:
                return Localization.VisitorCode.failed
            }
        }

        var titleAccessibilityHint: String {
            switch viewState {
            case .success:
                return Localization.CallVisualizer.VisitorCode.Title.Accessibility.hint
            case .loading, .error:
                return ""
            }
        }

        var titleAccessibilityIdentifier: String {
            isEmbedded
                ? "visitor_code_embedded_view_title_label"
                : "visitor_code_alert_title_label"
        }

        func closeTapped() {
            environment.openTelemetry.logger.i(.visitorCodeButtonClicked) {
                $0[.buttonName] = .string(OtelButtonNames.closeVisitorCode.rawValue)
            }
            delegate(.closeButtonTap)
        }

        @MainActor
        func refreshTapped() async {
            environment.openTelemetry.logger.i(.visitorCodeButtonClicked) {
                $0[.buttonName] = .string(OtelButtonNames.refreshVisitorCode.rawValue)
            }
            viewState = .loading
            await requestVisitorCode()
        }

        @MainActor
        func requestVisitorCode() async {
            do {
                let visitorCode = try await environment.requestVisitorCode()
                visitorCodeExpiresAt = visitorCode.expiresAt
                viewState = .success(visitorCode: visitorCode.code)
            } catch {
                viewState = .error
                environment.log.prefixed(Self.self).warning("Error getting visitor code: \(error.localizedDescription)")
            }
        }

        func scheduleVisitorCodeRefresh() {
            timer?.invalidate()
            switch viewState {
            case .error, .loading:
                break
            case .success:
                guard let expirationDate = visitorCodeExpiresAt else { return }
                timer = environment.timerProviding.scheduledTimer(
                    withTimeInterval: expirationDate.timeIntervalSinceNow,
                    repeats: false
                ) { [weak self] _ in
                    Task {
                        await self?.requestVisitorCode()
                    }
                }
            }
        }
    }
}
