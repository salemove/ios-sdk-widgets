import SwiftUI

extension SecureConversations {
    struct WelcomeViewSwiftUI: View {
        static let sideMargin: CGFloat = 16
        static let filePickerButtonSize: CGFloat = 44
        // In design space between bottom part of border
        // and bottom part of screen is 170 and screen height 812.
        // So since height is different for every other
        // device, we should rely on ratio.
        static let messageHeightToScreenHeightRatio: CGFloat = 0.209

        @ObservedObject var model: Model
        @FocusState private var isMessageFocused: Bool
        @State private var containerHeight: CGFloat = 0
        @State private var filePickerPopoverSource = PopoverSource()

        var body: some View {
            let props = model.props
            ZStack {
                SwiftUI.Color(props.style.backgroundColor)
                    .ignoresSafeArea()
                    .background(containerHeightReader)
                VStack(spacing: 0) {
                    HeaderSwiftUI(model: model.makeHeaderModel())
                        .ignoresSafeArea(.container, edges: .horizontal)
                    if props.isUiHidden {
                        Spacer(minLength: 0)
                    } else {
                        scrollView(props: props)
                    }
                }
                .edgesIgnoringSafeArea(.top)
            }
            .onPreferenceChange(ContainerHeightKey.self) { containerHeight = $0 }
        }
    }
}

// MARK: - Layout
private extension SecureConversations.WelcomeViewSwiftUI {
    typealias Style = SecureConversations.WelcomeStyle

    func scrollView(props: Props) -> some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                content(props: props)
                    .padding(.top, 42)
                    .padding(.horizontal, Self.sideMargin)
                    .background(
                        SwiftUI.Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { isMessageFocused = false }
                    )
            }
            .dismissingKeyboardOnScroll()
            .task {
                let keyboardAppearances = NotificationCenter.default.notifications(
                    named: UIResponder.keyboardDidShowNotification
                )
                for await _ in keyboardAppearances.map({ _ in () }) where isMessageFocused {
                    withAnimation {
                        scrollProxy.scrollTo(ScrollTarget.messageInput, anchor: .top)
                    }
                }
            }
        }
    }

    func content(props: Props) -> some View {
        let isWarningShown = !props.warningMessage.text.isEmpty
        return VStack(alignment: .leading, spacing: 0) {
            titleIcon(style: props.style.titleImageStyle)
                .padding(.bottom, 10)
            title(style: props.style.welcomeTitleStyle)
                .padding(.bottom, 16)
            subtitle(style: props.style.welcomeSubtitleStyle)
                .padding(.bottom, 16)
            checkMessagesButton(props: props)
                .padding(.bottom, 56)
            messageTitleRow(props: props)
                .padding(.bottom, 5)
            if let messageTextViewProps = props.messageTextViewProps {
                MessageTextView(props: messageTextViewProps, isFocused: $isMessageFocused)
                    .frame(height: containerHeight * Self.messageHeightToScreenHeightRatio)
                    .padding(.bottom, isWarningShown ? 4 : 16)
                    .id(ScrollTarget.messageInput)
            }
            if isWarningShown {
                warning(text: props.warningMessage.text, style: props.style.messageWarningStyle)
                    .padding(.bottom, 14)
            }
            FileUploadList(
                props: props.fileUploadListProps,
                environment: .create(with: model.environment),
                onTap: { isMessageFocused = false }
            )
            .padding(.bottom, props.fileUploadListProps.uploads.isEmpty ? 0 : 16)
            if let sendMessageButton = props.sendMessageButton {
                SecureConversations.SendMessageButton(
                    state: sendMessageButton,
                    style: props.style.sendButtonStyle
                )
            }
        }
        .maxWidth(alignment: .leading)
        .animation(
            props.warningMessage.animated ? .easeInOut(duration: 0.25) : nil,
            value: isWarningShown
        )
    }

    var containerHeightReader: some View {
        GeometryReader { geometry in
            SwiftUI.Color.clear.preference(
                key: ContainerHeightKey.self,
                value: geometry.size.height
            )
        }
    }
}

// MARK: - Components
private extension SecureConversations.WelcomeViewSwiftUI {
    func titleIcon(style: Style.TitleImageStyle) -> some View {
        SwiftUI.Image(uiImage: Asset.mcEnvelope.image.withRenderingMode(.alwaysTemplate))
            .resizable()
            .frame(width: 24, height: 24)
            .setColor(style.color)
            .migrationAccessibilityHidden(true)
    }

    func title(style: Style.TitleStyle) -> some View {
        Text(style.text)
            .setFont(style.font, textStyle: style.textStyle)
            .setColor(style.color)
            .fixedSize(horizontal: false, vertical: true)
            .migrationAccessibilityIdentifier("secureConversations_welcomeTitle_label")
    }

    func subtitle(style: Style.SubtitleStyle) -> some View {
        Text(style.text)
            .setFont(style.font, textStyle: style.textStyle)
            .setColor(style.color)
            .fixedSize(horizontal: false, vertical: true)
    }

    func checkMessagesButton(props: Props) -> some View {
        let style = props.style.checkMessagesButtonStyle
        return SwiftUI.Button {
            props.checkMessageButtonTap()
        } label: {
            Text(style.title)
                .setFont(style.font, textStyle: style.textStyle)
                .setColor(style.color)
                .multilineTextAlignment(.leading)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(SecureConversations.StaticButtonStyle())
        .migrationAccessibilityLabel(style.accessibility.label)
        .migrationAccessibilityHint(style.accessibility.hint)
        .migrationAccessibilityIdentifier("secureConversations_welcomeCheckMessages_button")
    }

    func messageTitleRow(props: Props) -> some View {
        HStack(spacing: 0) {
            if let style = props.style.messageTitleStyle {
                Text(style.title)
                    .setFont(style.font, textStyle: style.textStyle)
                    .setColor(style.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let filePickerButton = props.filePickerButton {
                self.filePickerButton(filePickerButton, style: props.style.filePickerButtonStyle)
            }
        }
    }

    func filePickerButton(
        _ button: Props.FilePickerButton,
        style: Style.FilePickerButtonStyle
    ) -> some View {
        SwiftUI.Button {
            guard let sourceView = filePickerPopoverSource.view else { return }
            button.tap(sourceView)
        } label: {
            SwiftUI.Image(uiImage: Asset.mcPickMedia.image.withRenderingMode(.alwaysTemplate))
                .setColor(button.isEnabled ? style.color : style.disabledColor)
                .frame(width: Self.filePickerButtonSize, height: Self.filePickerButtonSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(SecureConversations.StaticButtonStyle())
        .disabled(!button.isEnabled)
        .background(PopoverSourceView(source: filePickerPopoverSource))
        .migrationAccessibilityLabel(style.accessibility.label)
        .migrationAccessibilityHint(style.accessibility.hint)
        .migrationAccessibilityIdentifier("secureConversations_welcomeFilePicker_button")
    }

    func warning(text: String, style: Style.MessageWarningStyle) -> some View {
        HStack(alignment: .center, spacing: 5) {
            SwiftUI.Image(uiImage: Asset.mcWarningIcon.image.withRenderingMode(.alwaysTemplate))
                .setColor(style.iconColor)
                .migrationAccessibilityHidden(true)
            Text(text)
                .setFont(style.textFont, textStyle: style.textStyle)
                .setColor(style.textColor)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private extension SecureConversations.WelcomeViewSwiftUI {
    enum ScrollTarget {
        case messageInput
    }

    struct ContainerHeightKey: PreferenceKey {
        static let defaultValue: CGFloat = 0

        static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
            value = max(value, nextValue())
        }
    }
}

private extension View {
    @ViewBuilder
    func dismissingKeyboardOnScroll() -> some View {
        if #available(iOS 16.0, *) {
            scrollDismissesKeyboard(.immediately)
        } else {
            self
        }
    }
}
