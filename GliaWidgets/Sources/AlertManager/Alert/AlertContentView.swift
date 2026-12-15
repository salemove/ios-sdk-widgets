import SwiftUI

struct AlertContentView: View {
    let content: AlertContent
    let style: AlertStyle

    private static let minimumEdgeSpacing: CGFloat = 20
    private static let cornerRadius: CGFloat = 30
    private static let contentInsets = EdgeInsets(top: 28, leading: 32, bottom: 28, trailing: 32)
    private static let titleImageSize: CGFloat = 32
    private static let closeButtonSize: CGFloat = 30
    private static let closeButtonInset: CGFloat = 10
    private static let poweredByHeight: CGFloat = 20
    @ScaledMetric private var poweredByScale: CGFloat = 1

    var body: some View {
        card
            .padding(Self.minimumEdgeSpacing)
            .maxSize()
            .ignoresSafeArea(.keyboard)
    }
}

private extension AlertContentView {
    var card: some View {
        // The hidden copy sizes the card: it takes its natural height until the screen
        // runs out, from where on the visible copy scrolls instead of being cut off.
        cardContent
            .hidden()
            .frame(minHeight: 0)
            .overlay(
                ScrollView {
                    cardContent
                }
                .clipShape(RoundedRectangle(cornerRadius: Self.cornerRadius))
            )
            .background(cardBackground)
            .overlay(closeButton, alignment: .bottomTrailing)
            .accessibilityElement(children: .contain)
            .migrationAccessibilityIdentifier(content.accessibilityIdentifier ?? "")
    }

    var cardContent: some View {
        VStack(spacing: 0) {
            VStack(spacing: 16) {
                topContent
                if !content.linkButtons.isEmpty {
                    linkButtons
                }
                actions
            }
            if content.showsPoweredBy {
                poweredBy
                    .padding(.top, 23)
            }
        }
        .padding(Self.contentInsets)
        .maxWidth()
    }

    var cardBackground: some View {
        alertBackground(style.backgroundColor)
            .cornerRadius(Self.cornerRadius)
            .shadow(
                color: SwiftUI.Color.black.opacity(0.2),
                radius: 30,
                x: 0,
                y: 10
            )
    }

    var topContent: some View {
        VStack(spacing: 16) {
            if let titleImage = content.titleImage {
                SwiftUI.Image(uiImage: titleImage)
                    .resizable()
                    .fit()
                    .frame(width: Self.titleImageSize, height: Self.titleImageSize)
                    .setColor(style.titleImageColor)
                    .migrationAccessibilityHidden(true)
            }
            label(
                content.title,
                font: style.titleFont,
                textStyle: style.titleTextStyle,
                color: style.titleColor,
                alignment: style.titleAlignment
            )
            label(
                content.message,
                font: style.messageFont,
                textStyle: style.messageTextStyle,
                color: style.messageColor,
                alignment: style.messageAlignment
            )
        }
    }

    @ViewBuilder
    func label(
        _ text: String?,
        font: UIFont,
        textStyle: UIFont.TextStyle,
        color: UIColor,
        alignment: NSTextAlignment
    ) -> some View {
        if let text, !text.isEmpty {
            Text(text)
                .setFont(font, textStyle: textStyle)
                .setColor(color)
                .multilineTextAlignment(alignment.textAlignment)
                .maxWidth(alignment: alignment.frameAlignment)
        } else {
            // An empty label still takes its slot in the stack, keeping
            // the spacing around it the same as with a populated one.
            SwiftUI.Color.clear
                .height(0)
                .migrationAccessibilityHidden(true)
        }
    }

    var linkButtons: some View {
        VStack(spacing: 8) {
            ForEach(Array(content.linkButtons.enumerated()), id: \.offset) { _, props in
                AlertActionButton(props: props)
            }
        }
    }

    @ViewBuilder
    var actions: some View {
        if content.actions.isEmpty {
            SwiftUI.Color.clear
                .height(0)
                .migrationAccessibilityHidden(true)
        } else if style.actionAxis == .vertical {
            VStack(spacing: 11) {
                ForEach(Array(content.actions.reversed().enumerated()), id: \.offset) { _, props in
                    AlertActionButton(props: props)
                }
            }
        } else {
            HStack(spacing: 11) {
                ForEach(Array(content.actions.enumerated()), id: \.offset) { _, props in
                    AlertActionButton(props: props, fillsAvailableHeight: true)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    var poweredBy: some View {
        PoweredByView(
            style: style.poweredBy,
            containerHeight: Self.poweredByHeight * poweredByScale
        )
    }

    @ViewBuilder
    var closeButton: some View {
        if content.showsCloseButton {
            SwiftUI.Button {
                Task { await content.closeTapped?() }
            } label: {
                closeButtonImage
                    .frame(width: Self.closeButtonSize, height: Self.closeButtonSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(AlertButtonStyle())
            .padding(Self.closeButtonInset)
            .migrationAccessibilityLabel(Localization.General.close)
            .migrationAccessibilityIdentifier("alert_close_button")
        }
    }

    @ViewBuilder
    var closeButtonImage: some View {
        let image = Asset.alertClose.image.asSwiftUIImage()
        switch style.closeButtonColor {
        case let .fill(color):
            image.setColor(color)
        case .gradient:
            image.background(alertBackground(style.closeButtonColor))
        }
    }
}

private struct AlertActionButton: View {
    let props: ActionButton.Props
    var fillsAvailableHeight = false

    private static let contentInsets = EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16)

    var body: some View {
        SwiftUI.Button(action: tap) {
            Text(props.style.title)
                .setFont(props.style.titleFont, textStyle: props.style.textStyle)
                .setColor(props.style.titleColor)
                .lineLimit(1)
                .minimumScaleFactor(0.1)
                .padding(Self.contentInsets)
                .frame(
                    maxWidth: .infinity,
                    minHeight: props.height,
                    maxHeight: fillsAvailableHeight ? .infinity : nil
                )
                .background(background)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .stroke(
                            (props.style.borderColor ?? .clear).swiftUIColor(),
                            lineWidth: props.style.borderWidth ?? 0
                        )
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(AlertButtonStyle())
        .migrationAccessibilityLabel(props.style.title)
        .migrationAccessibilityHint(props.style.accessibility.hint)
        .migrationAccessibilityIdentifier(props.accessibilityIdentifier)
    }

    private var cornerRadius: CGFloat {
        props.style.cornerRaidus ?? 0
    }

    private var shadowOpacity: Double {
        if let shadowOpacity = props.style.shadowOpacity {
            return Double(shadowOpacity)
        }
        return props.style.backgroundColor == .fill(color: .clear) ? 0 : 0.2
    }

    private var background: some View {
        alertBackground(props.style.backgroundColor)
            .cornerRadius(cornerRadius)
            .shadow(
                color: (props.style.shadowColor ?? .clear).swiftUIColor().opacity(shadowOpacity),
                radius: props.style.shadowRadius ?? 0,
                x: props.style.shadowOffset?.width ?? 0,
                y: props.style.shadowOffset?.height ?? 0
            )
    }

    private func tap() {
        switch props.tap {
        case let .sync(command):
            command()
        case let .async(command):
            Task { await command() }
        }
    }
}

/// Keeps the label unchanged while pressed, as the alert buttons have no highlighted state.
private struct AlertButtonStyle: ButtonStyle {
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        configuration.label
    }
}

/// Alert gradients run from the leading to the trailing edge.
private func alertBackground(_ colorType: ColorType) -> Background {
    Background(colorType, startPoint: .leading, endPoint: .trailing)
}

private extension NSTextAlignment {
    var textAlignment: TextAlignment {
        switch self {
        case .center: return .center
        case .right: return .trailing
        default: return .leading
        }
    }

    var frameAlignment: Alignment {
        switch self {
        case .center: return .center
        case .right: return .trailing
        default: return .leading
        }
    }
}
