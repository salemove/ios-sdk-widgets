import SwiftUI

extension Survey {
    struct ContentView: SwiftUI.View {
        @ObservedObject var model: Model
        @FocusState private var focusedQuestionId: String?
        @SwiftUI.State private var questionsHeight: CGFloat?
        @SwiftUI.Environment(\.sizeCategory) private var sizeCategory
        @SwiftUI.Environment(\.verticalSizeClass) private var verticalSizeClass

        var body: some SwiftUI.View {
            GeometryReader { geometry in
                sheet(safeAreaInsets: geometry.safeAreaInsets)
                    .maxSize(alignment: .bottom)
                    .ignoresSafeArea(.container, edges: [.horizontal, .bottom])
            }
            .background(
                SwiftUI.Color.black.opacity(0.8)
                    .edgesIgnoringSafeArea(.all)
            )
            .contentShape(Rectangle())
            .onTapGesture { model.props.endEditing() }
        }
    }
}

private extension Survey.ContentView {
    static let contentPadding: CGFloat = 24
    static let focusedQuestionTopPadding: CGFloat = 24
    static let focusedQuestionBottomPadding: CGFloat = 16

    var style: Theme.SurveyStyle { model.theme.survey }

    func sheet(safeAreaInsets: EdgeInsets) -> some SwiftUI.View {
        VStack(spacing: 0) {
            header
                .zIndex(1)
            questions(safeAreaInsets: safeAreaInsets)
            buttons
                .zIndex(1)
        }
        .background(
            sheetBackground
                .clipShape(Survey.TopRoundedRectangle(cornerRadius: style.layer.cornerRadius))
        )
    }

    @ViewBuilder
    var sheetBackground: some SwiftUI.View {
        if let background = style.layer.background {
            Survey.background(background)
        }
    }

    var header: some SwiftUI.View {
        Text(model.props.header)
            .setTextStyle(style.title)
            .multilineTextAlignment(style.title.alignment.textAlignment)
            .fixedSize(horizontal: false, vertical: true)
            .maxWidth(alignment: style.title.alignment.frameAlignment)
            .padding(Self.contentPadding)
            .background(
                sheetBackground
                    .cornerRadius(style.layer.cornerRadius)
                    .barShadow()
            )
            .migrationAccessibilityLabel(model.props.header)
            .migrationAccessibilityAddTrait(.isHeader)
    }

    // Only the questions keep clear of the horizontal safe area; the header and buttons span the full width.
    func questions(safeAreaInsets: EdgeInsets) -> some SwiftUI.View {
        ScrollViewReader { scrollView in
            ScrollView {
                VStack(spacing: 40) {
                    ForEach(model.props.questionsProps.indices, id: \.self) { index in
                        question(model.props.questionsProps[index])
                    }
                }
                .padding(.leading, Self.contentPadding + safeAreaInsets.leading)
                .padding(.trailing, Self.contentPadding + safeAreaInsets.trailing)
                .padding(.bottom, Self.contentPadding)
                .background(
                    GeometryReader { geometry in
                        SwiftUI.Color.clear.preference(
                            key: Survey.QuestionsHeightKey.self,
                            value: geometry.size.height
                        )
                    }
                )
            }
            .onPreferenceChange(Survey.QuestionsHeightKey.self) { questionsHeight = $0 }
            .frame(maxHeight: questionsHeight)
            .background(
                // The keyboard shrinks the visible area after the field gets focus,
                // so the focused question is revealed again once the height changes.
                GeometryReader { geometry in
                    SwiftUI.Color.clear.onChange(of: geometry.size.height) { _ in
                        revealFocusedQuestion(in: scrollView)
                    }
                }
            )
            .onChange(of: focusedQuestionId) { _ in
                revealFocusedQuestion(in: scrollView)
            }
        }
    }

    func revealFocusedQuestion(in scrollView: ScrollViewProxy) {
        guard let focusedQuestionId else { return }
        withAnimation {
            scrollView.scrollTo(focusedQuestionId)
        }
    }

    @ViewBuilder
    func question(_ props: Survey.QuestionPropsProtocol) -> some SwiftUI.View {
        if let inputProps = props as? Survey.InputQuestionView.Props {
            // The scroll target is taller than the question so that the question
            // is revealed with some space around it.
            Survey.InputQuestionView(
                props: inputProps,
                style: style.inputQuestion,
                focusedQuestionId: $focusedQuestionId
            )
            .padding(.top, Self.focusedQuestionTopPadding)
            .padding(.bottom, Self.focusedQuestionBottomPadding)
            .id(inputProps.id)
            .padding(.top, -Self.focusedQuestionTopPadding)
            .padding(.bottom, -Self.focusedQuestionBottomPadding)
        } else if let scaleProps = props as? Survey.ScaleQuestionView.Props {
            Survey.ScaleQuestionView(props: scaleProps, style: style.scaleQuestion)
        } else if let booleanProps = props as? Survey.BooleanQuestionView.Props {
            Survey.BooleanQuestionView(props: booleanProps, style: style.booleanQuestion)
        } else if let singleProps = props as? Survey.SingleChoiceQuestionView.Props {
            Survey.SingleChoiceQuestionView(props: singleProps, style: style.singleQuestion)
        }
    }

    // Side by side the titles of the two buttons only fit whole at accessibility sizes
    // when the screen is wide, so in portrait the buttons take a row each.
    var areButtonsStacked: Bool {
        sizeCategory.isAccessibilityCategory && verticalSizeClass == .regular
    }

    @ViewBuilder
    var buttons: some SwiftUI.View {
        if areButtonsStacked {
            VStack(spacing: 16) { actionButtons }
                .buttonBar(background: sheetBackground)
        } else {
            HStack(spacing: 16) { actionButtons }
                .buttonBar(background: sheetBackground)
        }
    }

    @ViewBuilder
    var actionButtons: some SwiftUI.View {
        actionButton(
            title: Localization.General.cancel,
            style: style.cancelButton,
            accessibilityIdentifier: "survey_cancel_button",
            action: model.cancel
        )
        actionButton(
            title: Localization.General.submit,
            style: style.submitButton,
            accessibilityIdentifier: "survey_submit_button",
            action: {
                Task { await model.submit() }
            }
        )
    }

    func actionButton(
        title: String,
        style buttonStyle: Theme.Button,
        accessibilityIdentifier: String,
        action: @escaping () -> Void
    ) -> some SwiftUI.View {
        SwiftUI.Button(action: action) {
            Text(title)
                .setTextStyle(buttonStyle.title)
                .multilineTextAlignment(.center)
                .padding(ActionButtonSwiftUI.edgeInsets)
                .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
                .background(
                    Survey.background(buttonStyle.background)
                        .cornerRadius(buttonStyle.cornerRadius)
                        .shadow(
                            color: UIColor(hex: buttonStyle.shadow.color)
                                .swiftUIColor()
                                .opacity(Double(buttonStyle.shadow.opacity)),
                            radius: buttonStyle.shadow.radius,
                            x: buttonStyle.shadow.offset.width,
                            y: buttonStyle.shadow.offset.height
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: buttonStyle.cornerRadius)
                        .strokeBorder(
                            buttonStyle.borderColor.map { UIColor(hex: $0).swiftUIColor() } ?? .clear,
                            lineWidth: buttonStyle.borderWidth
                        )
                )
        }
        .buttonStyle(Survey.PlainButtonStyle())
        .migrationAccessibilityLabel(buttonStyle.accessibility.label)
        .migrationAccessibilityIdentifier(accessibilityIdentifier)
    }
}

private extension SwiftUI.View {
    func buttonBar<BarBackground: SwiftUI.View>(background: BarBackground) -> some SwiftUI.View {
        self
            .fixedSize(horizontal: false, vertical: true)
            .padding(Survey.ContentView.contentPadding)
            .background(background.barShadow())
    }

    func barShadow() -> some SwiftUI.View {
        shadow(color: SwiftUI.Color.black.opacity(0.15), radius: 8)
    }
}

extension Survey {
    struct QuestionsHeightKey: PreferenceKey {
        static let defaultValue: CGFloat? = nil

        static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) {
            value = nextValue() ?? value
        }
    }

    struct TopRoundedRectangle: Shape {
        let cornerRadius: CGFloat

        func path(in rect: CGRect) -> Path {
            Path(
                UIBezierPath(
                    roundedRect: rect,
                    byRoundingCorners: [.topLeft, .topRight],
                    cornerRadii: CGSize(width: cornerRadius, height: cornerRadius)
                ).cgPath
            )
        }
    }
}
