import SwiftUI
import UIKit

extension Survey {
    final class ViewController: UIViewController {
        struct Props {
            let header: String
            var questionsProps: [QuestionPropsProtocol]
            var submit: @MainActor (Props) async -> Void
            var cancel: () -> Void
            var endEditing: () -> Void

            init(
                header: String = "",
                props: [QuestionPropsProtocol] = [],
                submit: @escaping (Props) -> Void = { _ in },
                cancel: @escaping () -> Void = {},
                endEditing: @escaping () -> Void = {}
            ) {
                self.header = header
                self.questionsProps = props
                self.submit = submit
                self.cancel = cancel
                self.endEditing = endEditing
            }
        }

        let viewFactory: ViewFactory
        private let environment: Environment
        private let model: ContentView.Model

        var props: Props {
            get { model.props }
            set { model.props = newValue }
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { preconditionFailure() }

        init(
            viewFactory: ViewFactory,
            environment: Environment,
            props: Props = .init()
        ) {
            self.viewFactory = viewFactory
            self.environment = environment
            self.model = .init(
                props: props,
                theme: viewFactory.theme,
                environment: environment
            )
            super.init(nibName: nil, bundle: nil)
            modalPresentationStyle = .overFullScreen
            modalTransitionStyle = .crossDissolve
            // `TextEditor` can only drop its own background from iOS 16 on, so on older systems
            // the text views of this screen are made transparent to show the themed background.
            UITextView.appearance(whenContainedInInstancesOf: [Survey.ViewController.self]).backgroundColor = .clear
        }

        override func loadView() {
            super.loadView()
            let hostingController = UIHostingController(rootView: ContentView(model: model))
            hostingController.willMove(toParent: self)
            addChild(hostingController)
            view.addSubview(hostingController.view)
            hostingController.didMove(toParent: self)
            hostingController.view.backgroundColor = .clear
            hostingController.view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
                hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
            ])
        }

        override func viewDidLoad() {
            super.viewDidLoad()
            environment.openTelemetry.logger.i(.surveyScreenShown)
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            environment.openTelemetry.logger.i(.surveyScreenClosed)
        }

        deinit {
            environment.log.prefixed(Self.self).info("Destroy Survey screen")
        }
    }
}
