import SwiftUI

extension CallVisualizer {
    struct VisitorCodeView: View {
        @ObservedObject var model: VisitorCodeViewModel
        @ScaledMetric private var poweredByHeight: CGFloat = 20

        var body: some View {
            cardView()
                .padding(8)
                .maxSize()
                // The card is centered in the whole container and only
                // the horizontal safe area is respected, as with UIKit layout.
                .ignoresSafeArea(.all, edges: .vertical)
        }
    }
}

private extension CallVisualizer.VisitorCodeView {
    var style: VisitorCodeStyle { model.theme.visitorCode }

    @ViewBuilder
    func cardView() -> some View {
        // The hidden copy sizes the card: it takes its natural height until the container
        // runs out, from where on the visible copy scrolls instead of being cut off.
        cardContent()
            .hidden()
            .frame(minHeight: 0)
            .overlay(
                ScrollView {
                    cardContent()
                }
            )
            .background(gradientBackground(style.backgroundColor))
            .cornerRadius(style.cornerRadius)
            .overlay(
                RoundedRectangle(cornerRadius: style.cornerRadius)
                    .stroke(style.borderColor.swiftUIColor(), lineWidth: style.borderWidth)
            )
        .overlay(alignment: .bottomTrailing) {
            if !model.isEmbedded {
                closeButton()
            }
        }
        .shadow(
            color: .black.opacity(model.isEmbedded ? 0 : 0.16),
            radius: 24,
            x: 0,
            y: 8
        )
        .accessibilityElement(children: .contain)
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

    // UIKit draws `ColorType` gradients from left to right.
    func gradientBackground(_ colorType: ColorType) -> Background {
        Background(colorType, startPoint: .leading, endPoint: .trailing)
    }

    @ViewBuilder
    func titleView() -> some View {
        Text(model.title)
            .setFont(style.titleFont, textStyle: style.titleTextStyle)
            .setColor(style.titleColor)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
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
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    func refreshButton() -> some View {
        let buttonStyle = style.actionButton

        SwiftUI.Button {
            Task { await model.refreshTapped() }
        } label: {
            Text(buttonStyle.title)
                .setFont(buttonStyle.titleFont, textStyle: buttonStyle.textStyle)
                .setColor(buttonStyle.titleColor)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(gradientBackground(buttonStyle.backgroundColor))
                .cornerRadius(buttonStyle.cornerRaidus ?? 0)
                .overlay(
                    RoundedRectangle(cornerRadius: buttonStyle.cornerRaidus ?? 0)
                        .stroke(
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
            containerHeight: poweredByHeight
        )
        // Shrinks the text at large Dynamic Type sizes instead of truncating it.
        .minimumScaleFactor(0.5)
        .maxWidth()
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
                .maxWidth()
                .migrationAccessibilityHidden(true)
                .onAppear { isSpinning = true }
        }
    }
}
