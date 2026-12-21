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
    /// The UIKit row was as tall as its 18 pt logo.
    private static let poweredByLogoHeight: CGFloat = 18
    @ScaledMetric private var poweredByScale: CGFloat = 1

    var body: some View {
        card
            .padding(Self.minimumEdgeSpacing)
            .maxSize()
    }
}

private extension AlertContentView {
    var card: some View {
        // The hidden copy sizes the card: it takes its natural height until the screen
        // runs out, from where on the visible copy scrolls instead of being cut off.
        cardContent
            .hidden()
            // Lets the hidden copy shrink to the proposed height.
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
                titleImage.asSwiftUIImage()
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
                .alertFont(
                    font,
                    textStyle: textStyle,
                    isScalingEnabled: style.accessibility.isFontScalingEnabled
                )
                .setColor(color)
                .multilineTextAlignment(alignment.swiftUIAlignment.text)
                .maxWidth(alignment: alignment.swiftUIAlignment.frame)
        } else {
            emptySlot
        }
    }

    /// An empty label or action row still takes its slot in the stack, keeping
    /// the spacing around it the same as with a populated one.
    var emptySlot: some View {
        SwiftUI.Color.clear
            .height(0)
            .migrationAccessibilityHidden(true)
    }

    var linkButtons: some View {
        VStack(spacing: 8) {
            ForEach(Array(content.linkButtons.enumerated()), id: \.offset) { _, props in
                AlertActionButton(props: props)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    var actions: some View {
        if content.actions.isEmpty {
            emptySlot
        } else if style.actionAxis == .vertical {
            VStack(spacing: 11) {
                ForEach(Array(content.actions.reversed().enumerated()), id: \.offset) { _, props in
                    AlertActionButton(props: props)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        } else {
            HStack(spacing: 11) {
                ForEach(Array(content.actions.enumerated()), id: \.offset) { _, props in
                    AlertActionButton(props: props)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    var poweredBy: some View {
        PoweredByView(
            style: style.poweredBy,
            containerHeight: Self.poweredByLogoHeight * poweredByScale
        )
        // At the largest text sizes the label shrinks to fit instead of being cut off.
        .minimumScaleFactor(0.5)
    }

    @ViewBuilder
    var closeButton: some View {
        if content.showsCloseButton {
            // A real button keeps VoiceOver reading the close button after the title
            // and message; with a tap gesture on the image it is read first.
            SwiftUI.Button {
                Task { await content.closeTapped?() }
            } label: {
                Asset.alertClose.image.asSwiftUIImage()
                    .applyColorTypeForeground(style.closeButtonColor)
                    .frame(width: Self.closeButtonSize, height: Self.closeButtonSize)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(Self.closeButtonInset)
            .migrationAccessibilityLabel(Localization.General.close)
            .migrationAccessibilityIdentifier("alert_close_button")
        }
    }
}

private struct AlertActionButton: View {
    let props: ActionButton.Props

    var body: some View {
        Text(props.style.title)
            .alertFont(
                props.style.titleFont,
                textStyle: props.style.textStyle,
                isScalingEnabled: props.style.accessibility.isFontScalingEnabled
            )
            .setColor(props.style.titleColor)
            .lineLimit(1)
            .minimumScaleFactor(0.1)
            .padding(ActionButtonSwiftUI.edgeInsets)
            .frame(
                maxWidth: .infinity,
                minHeight: props.height,
                maxHeight: .infinity
            )
            .background(background)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius)
                    .strokeBorder(
                        (props.style.borderColor ?? .clear).swiftUIColor(),
                        lineWidth: props.style.borderWidth ?? 0
                    )
            )
            .contentShape(Rectangle())
            .migrationAccessibilityHint(props.style.accessibility.hint)
            .migrationAccessibilityIdentifier(props.accessibilityIdentifier)
            .migrationAccessibilityAddTrait(.isButton)
            .onTapGesture(perform: tap)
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

/// Alert gradients run from the leading to the trailing edge.
private func alertBackground(_ colorType: ColorType) -> Background {
    Background(colorType, startPoint: .leading, endPoint: .trailing)
}

private extension View {
    /// With font scaling turned off in the style, the font keeps its own size
    /// instead of following the text size setting.
    @ViewBuilder
    func alertFont(
        _ font: UIFont,
        textStyle: UIFont.TextStyle,
        isScalingEnabled: Bool
    ) -> some View {
        if isScalingEnabled {
            setFont(font, textStyle: textStyle)
        } else {
            self.font(Font(font as CTFont))
        }
    }
}

private extension NSTextAlignment {
    var swiftUIAlignment: (text: TextAlignment, frame: Alignment) {
        switch self {
        case .center: return (.center, .center)
        case .right: return (.trailing, .trailing)
        default: return (.leading, .leading)
        }
    }
}
