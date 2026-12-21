import SwiftUI

extension Survey.ContentView {
    final class Model: ObservableObject {
        @Published var props: Survey.ViewController.Props
        let theme: Theme
        private let environment: Survey.ViewController.Environment

        init(
            props: Survey.ViewController.Props,
            theme: Theme,
            environment: Survey.ViewController.Environment
        ) {
            self.props = props
            self.theme = theme
            self.environment = environment
        }

        @MainActor
        func submit() async {
            environment.openTelemetry.logger.i(.surveyScreenButtonClicked) {
                $0[.buttonName] = .string(OtelButtonNames.submit.rawValue)
            }
            await props.submit(props)
        }

        func cancel() {
            environment.openTelemetry.logger.i(.surveyScreenButtonClicked) {
                $0[.buttonName] = .string(OtelButtonNames.cancel.rawValue)
            }
            props.cancel()
        }
    }
}
