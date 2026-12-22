@_spi(GliaWidgets) internal import GliaCoreSDK
import SwiftUI

extension Survey {
    struct InputQuestionView: SwiftUI.View {
        let props: Props
        let style: Theme.SurveyStyle.InputQuestion
        let focusedQuestionId: FocusState<String?>.Binding
        // `props` stays the same until the screen redraws. Reading the text from it would
        // give the editor old text while the visitor types fast, and characters would be lost.
        @SwiftUI.State private var text: String

        init(
            props: Props,
            style: Theme.SurveyStyle.InputQuestion,
            focusedQuestionId: FocusState<String?>.Binding
        ) {
            self.props = props
            self.style = style
            self.focusedQuestionId = focusedQuestionId
            _text = .init(initialValue: props.value)
        }

        var body: some SwiftUI.View {
            VStack(spacing: 16) {
                QuestionTitleView(
                    title: props.title,
                    isRequired: props.isRequired,
                    accessibilityValue: props.accessibility.titleValue,
                    style: style.title
                )
                textEditor
                if props.showValidationError {
                    ValidationErrorView(style: style.error)
                }
            }
        }

        private var textEditor: some SwiftUI.View {
            TextEditor(
                text: .init(
                    get: { text },
                    set: {
                        text = $0
                        props.textDidChange($0)
                    }
                )
            )
            .focused(focusedQuestionId, equals: props.id)
            .setTextStyle(style.option.text(for: state))
            .multilineTextAlignment(style.option.text(for: state).alignment.textAlignment)
            .hiddenScrollContentBackground()
            .migrationAccessibilityHint(props.accessibility.fieldHint ?? "")
            .overlay(placeholder, alignment: .topLeading)
            .height(96)
            .applyLayer(style.option.layer(for: state))
        }

        @ViewBuilder
        private var placeholder: some SwiftUI.View {
            if props.value.isEmpty {
                Text(props.placeholder)
                    .setTextStyle(style.placeholder)
                    .multilineTextAlignment(style.placeholder.alignment.textAlignment)
                    .maxWidth(alignment: style.placeholder.alignment.frameAlignment)
                    .padding(.top, 4)
                    .padding(.leading, 4)
                    .padding(.trailing, 12)
                    .allowsHitTesting(false)
                    .migrationAccessibilityHidden(true)
            }
        }

        private var state: OptionState {
            if focusedQuestionId.wrappedValue == props.id {
                return .selected
            }
            return props.showValidationError ? .highlighted : .active
        }
    }
}

private extension SwiftUI.View {
    @ViewBuilder
    func hiddenScrollContentBackground() -> some SwiftUI.View {
        if #available(iOS 16.0, *) {
            scrollContentBackground(.hidden)
        } else {
            self
        }
    }
}

extension Survey.InputQuestionView {
    struct Props: Survey.QuestionPropsProtocol {
        let id: String
        var title: String
        var value: String
        var placeholder: String
        var isRequired: Bool
        var showValidationError: Bool
        var textDidChange: (String) -> Void
        var answerContainer: CoreSdkClient.SurveyAnswerContainer?
        let accessibility: Accessibility

        var isValid: Bool {
            guard isRequired else { return true }
            return value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
        }

        init(
            id: String,
            title: String,
            value: String = "",
            placeholder: String = "",
            isRequired: Bool = false,
            showValidationError: Bool = false,
            textDidChange: @escaping (String) -> Void = { _ in },
            answerContainer: CoreSdkClient.SurveyAnswerContainer? = nil,
            accessibility: Accessibility
        ) {
            self.id = id
            self.title = title
            self.value = value
            self.placeholder = placeholder
            self.isRequired = isRequired
            self.showValidationError = showValidationError
            self.textDidChange = textDidChange
            self.answerContainer = answerContainer
            self.accessibility = accessibility
        }
    }
}
