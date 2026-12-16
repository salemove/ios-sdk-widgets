import SwiftUI

extension CallVisualizer {
    struct VisitorCodeView: View {
        @ObservedObject var model: VisitorCodeViewModel
        @ScaledMetric private var poweredByHeight: CGFloat = 18

        var body: some View {
            cardView()
                .padding(8)
                .maxSize()
                // The card is centered in the whole container and only
                // the horizontal safe area is respected, as with UIKit layout.
                .ignoresSafeArea(edges: .vertical)
        }
    }
}

private extension CallVisualizer.VisitorCodeView {
    var style: VisitorCodeStyle { model.theme.visitorCode }

    @ViewBuilder
    func cardView() -> some View {
        // The hidden copy sizes the card: it takes its natural height until the container
        // runs out, from where on the visible copy scrolls instead of being cut off.
        let shape = RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous)

        cardContent()
            .hidden()
            .frame(minHeight: 0)
            .overlay(
                ScrollView {
                    cardContent()
                }
                .clipShape(shape)
            )
            .background(
                // UIKit draws `ColorType` gradients from left to right.
                Background(style.backgroundColor, startPoint: .leading, endPoint: .trailing)
                    .clipShape(shape)
                    .shadow(
                        color: .black.opacity(model.isEmbedded ? 0 : 0.16),
                        radius: 24,
                        x: 0,
                        y: 8
                    )
            )
            .overlay(shape.strokeBorder(style.borderColor.swiftUIColor(), lineWidth: style.borderWidth))
            .overlay(alignment: .bottomTrailing) {
                if !model.isEmbedded {
                    closeButton()
                }
            }
    }

    @ViewBuilder
    func cardContent() -> some View {
        VStack(spacing: 24) {
            titleView()
            stateView()
            poweredByView()
        }
        .padding(.init(top: 24, leading: 24, bottom: 21, trailing: 24))
        .maxWidth()
    }

    @ViewBuilder
    func titleView() -> some View {
        Text(model.title)
            .setFont(style.titleFont, textStyle: style.titleTextStyle)
            .setColor(style.titleColor)
            .multilineTextAlignment(.center)
            .maxWidth()
            .migrationAccessibilityIdentifier(model.titleAccessibilityIdentifier)
            .migrationAccessibilityHint(model.titleAccessibilityHint)
    }

    @ViewBuilder
    func stateView() -> some View {
        switch model.viewState {
        case .loading:
            SpinnerView(color: style.loadingProgressColor)
        case let .success(visitorCode):
            visitorCodeView(visitorCode)
        case .error:
            refreshButton()
        }
    }

    @ViewBuilder
    func visitorCodeView(_ visitorCode: String) -> some View {
        HStack(spacing: 8) {
            ForEach(Array(visitorCode.enumerated()), id: \.offset) { index, character in
                NumberView(character: character, style: style.numberSlot)
                    .migrationAccessibilityIdentifier("visitor_code_number_slot_at_index_\(index)")
            }
        }
    }

    @ViewBuilder
    func refreshButton() -> some View {
        let buttonStyle = style.actionButton
        let cornerRadius = buttonStyle.cornerRaidus ?? 9

        SwiftUI.Button {
            Task { await model.refreshTapped() }
        } label: {
            Text(buttonStyle.title)
                .setFont(buttonStyle.titleFont, textStyle: buttonStyle.textStyle)
                .setColor(buttonStyle.titleColor)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(Background(buttonStyle.backgroundColor, startPoint: .leading, endPoint: .trailing))
                .cornerRadius(cornerRadius)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .strokeBorder(
                            buttonStyle.borderColor?.swiftUIColor() ?? .clear,
                            lineWidth: buttonStyle.borderWidth ?? 0
                        )
                )
                .shadow(
                    color: (buttonStyle.shadowColor?.swiftUIColor() ?? .clear)
                        .opacity(Double(buttonStyle.shadowOpacity ?? 0)),
                    radius: buttonStyle.shadowRadius ?? 0,
                    x: buttonStyle.shadowOffset?.width ?? 0,
                    y: buttonStyle.shadowOffset?.height ?? 0
                )
        }
        .migrationAccessibilityIdentifier("visitor_code_refresh_button")
        .migrationAccessibilityLabel(Localization.CallVisualizer.VisitorCode.Refresh.Accessibility.label)
        .migrationAccessibilityHint(Localization.CallVisualizer.VisitorCode.Refresh.Accessibility.hint)
    }

    @ViewBuilder
    func closeButton() -> some View {
        SwiftUI.Button(action: model.closeTapped) {
            Asset.close.image.asSwiftUIImage()
                .resizable()
                .renderingMode(.template)
                .fit()
                .width(12)
                .height(12)
                .applyColorTypeForeground(style.closeButtonColor)
                .padding(10)
                .contentShape(Rectangle())
        }
        .padding(.trailing, 20)
        .padding(.bottom, 16)
        .migrationAccessibilityIdentifier("visitor_code_alert_close_button")
        .migrationAccessibilityLabel(Localization.General.Close.accessibility)
        .migrationAccessibilityHint(Localization.CallVisualizer.VisitorCode.Close.Accessibility.hint)
    }

    @ViewBuilder
    func poweredByView() -> some View {
        PoweredByView(
            style: style.poweredBy,
            // The row grows with larger text but, as in UIKit, never gets smaller than the logo.
            containerHeight: max(18, poweredByHeight)
        )
        // Shrinks the text at large Dynamic Type sizes instead of truncating it.
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .combine)
        .opacity(model.isPoweredByShown ? 1 : 0)
        .migrationAccessibilityHidden(!model.isPoweredByShown)
    }
}

private extension CallVisualizer.VisitorCodeView {
    struct SpinnerView: View {
        let color: UIColor
        @State private var isSpinning = false

        var body: some View {
            Asset.spinner.image.asSwiftUIImage()
                .renderingMode(.template)
                .setColor(color)
                .rotationEffect(.degrees(isSpinning ? 360 : 0))
                .animation(
                    .linear(duration: 1).repeatForever(autoreverses: false),
                    value: isSpinning
                )
                .migrationAccessibilityHidden(true)
                .onAppear { isSpinning = true }
        }
    }
}
