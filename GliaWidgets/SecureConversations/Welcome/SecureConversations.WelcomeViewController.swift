import Foundation
import SwiftUI
import UIKit

extension SecureConversations {
    final class WelcomeViewController: UIViewController {
        var props: Props {
            didSet {
                renderProps()
            }
        }

        let viewFactory: ViewFactory
        let environment: Environment
        let viewModel: WelcomeViewModel
        private let model: WelcomeViewSwiftUI.Model

        init(
            viewFactory: ViewFactory,
            viewModel: WelcomeViewModel,
            props: Props,
            environment: Environment
        ) {
            self.viewFactory = viewFactory
            self.props = props
            self.environment = environment
            self.viewModel = viewModel
            self.model = .init(
                props: props.welcomeProps,
                environment: .create(with: environment)
            )
            super.init(nibName: nil, bundle: nil)
            Self.configureLegacyTextEditorAppearance()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func loadView() {
            super.loadView()
            let hostingController = UIHostingController(rootView: WelcomeViewSwiftUI(model: model))
            hostingController.willMove(toParent: self)
            addChild(hostingController)
            view.addSubview(hostingController.view)
            hostingController.didMove(toParent: self)
            hostingController.view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                hostingController.view.topAnchor.constraint(equalTo: view.topAnchor),
                hostingController.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
                hostingController.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
                hostingController.view.trailingAnchor.constraint(equalTo: view.trailingAnchor)
            ])
        }

        /// The view model start triggered by `viewDidLoad`, so tests can wait for it.
        private(set) var viewDidLoadTask: Task<Void, Never>?

        override func viewDidLoad() {
            super.viewDidLoad()
            viewDidLoadTask = Task { @MainActor [viewModel] in
                await viewModel.start()
            }
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            viewModel.event(.viewDidAppear)
        }

        override func viewDidDisappear(_ animated: Bool) {
            super.viewDidDisappear(animated)
            viewModel.event(.viewDidDisappear)
        }

        func renderProps() {
            model.props = props.welcomeProps
        }

        deinit {
            environment.log.prefixed(Self.self).info("Destroy Message Center screen")
        }
    }
}

private extension SecureConversations.WelcomeViewController {
    /// Before iOS 16 SwiftUI can neither hide the background of `TextEditor` nor make a
    /// `ScrollView` dismiss the keyboard, so both are set on the underlying UIKit views,
    /// limited to the ones inside this view controller.
    static func configureLegacyTextEditorAppearance() {
        if #available(iOS 16.0, *) { return }
        let container = [SecureConversations.WelcomeViewController.self]
        UIScrollView.appearance(whenContainedInInstancesOf: container).keyboardDismissMode = .onDrag
        let textView = UITextView.appearance(whenContainedInInstancesOf: container)
        textView.keyboardDismissMode = .none
        textView.backgroundColor = .clear
    }
}

extension SecureConversations.WelcomeViewController {
    enum Props: Equatable {
        case welcome(SecureConversations.WelcomeViewSwiftUI.Props)

        var welcomeProps: SecureConversations.WelcomeViewSwiftUI.Props {
            switch self {
            case let .welcome(props):
                return props
            }
        }
    }
}

extension SecureConversations.WelcomeViewController: PopoverPresenter {}
