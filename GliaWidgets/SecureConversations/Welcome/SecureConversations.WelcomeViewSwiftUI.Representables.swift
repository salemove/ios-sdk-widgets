import SwiftUI

extension SecureConversations.WelcomeViewSwiftUI {
    /// Hosts the UIKit list of uploads, which is shared with the chat screens.
    struct FileUploadList: UIViewRepresentable {
        let props: SecureConversations.FileUploadListView.Props
        let environment: SecureConversations.FileUploadListView.Environment
        let onTap: () -> Void

        func makeUIView(context: Context) -> FileUploadListContainerView {
            FileUploadListContainerView(environment: environment)
        }

        func updateUIView(_ uiView: FileUploadListContainerView, context: Context) {
            uiView.props = props
            uiView.onTap = onTap
        }

        @available(iOS 16.0, *)
        func sizeThatFits(
            _ proposal: ProposedViewSize,
            uiView: FileUploadListContainerView,
            context: Context
        ) -> CGSize? {
            guard let width = proposal.width, width > 0, width.isFinite else { return nil }
            return CGSize(width: width, height: uiView.height(fittingWidth: width))
        }
    }

    /// The list sizes itself with an internal height constraint, which SwiftUI does not read.
    /// This container reports that height as intrinsic content size instead.
    final class FileUploadListContainerView: UIView {
        var props: SecureConversations.FileUploadListView.Props {
            get { listView.props }
            set {
                listView.props = newValue
                invalidateIntrinsicContentSize()
            }
        }

        var onTap: () -> Void = {}

        private let listView: SecureConversations.FileUploadListView
        private var reportedHeight: CGFloat = 0

        init(environment: SecureConversations.FileUploadListView.Environment) {
            listView = .init(environment: environment)
            super.init(frame: .zero)
            listView.translatesAutoresizingMaskIntoConstraints = false
            addSubview(listView)
            NSLayoutConstraint.activate([
                listView.leadingAnchor.constraint(equalTo: leadingAnchor),
                listView.trailingAnchor.constraint(equalTo: trailingAnchor),
                listView.topAnchor.constraint(equalTo: topAnchor)
            ])
            setContentHuggingPriority(.required, for: .vertical)
            setContentCompressionResistancePriority(.required, for: .vertical)

            // Reports taps without taking them from the rows' own remove and retry buttons.
            let tapRecognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap))
            tapRecognizer.cancelsTouchesInView = false
            addGestureRecognizer(tapRecognizer)
        }

        @objc private func handleTap() {
            onTap()
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override var intrinsicContentSize: CGSize {
            reportedHeight = listHeight
            return CGSize(width: UIView.noIntrinsicMetric, height: listHeight)
        }

        // Rows wrap their text once they know their width, so the height
        // the list computed while rendering props can be out of date here.
        override func layoutSubviews() {
            super.layoutSubviews()
            listView.updateHeight()
            if listHeight != reportedHeight {
                invalidateIntrinsicContentSize()
            }
        }

        func height(fittingWidth width: CGFloat) -> CGFloat {
            if bounds.width != width {
                bounds.size.width = width
            }
            layoutIfNeeded()
            listView.updateHeight()
            return listHeight
        }

        override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
            super.traitCollectionDidChange(previousTraitCollection)
            if traitCollection.preferredContentSizeCategory != previousTraitCollection?.preferredContentSizeCategory {
                setNeedsLayout()
            }
        }

        private var listHeight: CGFloat {
            listView.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize).height
        }
    }
}

extension SecureConversations.WelcomeViewSwiftUI {
    /// Reference to the UIKit view that a popover is presented from.
    final class PopoverSource {
        weak var view: UIView?
    }

    struct PopoverSourceView: UIViewRepresentable {
        let source: PopoverSource

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            view.isUserInteractionEnabled = false
            return view
        }

        func updateUIView(_ uiView: UIView, context: Context) {
            source.view = uiView
        }
    }
}

extension SecureConversations {
    struct ActivityIndicator: UIViewRepresentable {
        let color: UIColor

        func makeUIView(context: Context) -> ActivityIndicatorView {
            WindowAnimatedActivityIndicatorView()
        }

        func updateUIView(_ uiView: ActivityIndicatorView, context: Context) {
            uiView.color = color
        }
    }

    /// Core Animation drops animations added to a layer that is not in a window yet,
    /// and SwiftUI creates the view before it is added to one.
    private final class WindowAnimatedActivityIndicatorView: ActivityIndicatorView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            stopAnimating()
            if window != nil {
                startAnimating()
            }
        }
    }
}
