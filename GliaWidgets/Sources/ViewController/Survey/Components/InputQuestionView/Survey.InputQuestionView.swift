@_spi(GliaWidgets) internal import GliaCoreSDK
import SwiftUI

extension Survey {
    struct InputQuestionView: SwiftUI.View {
        let props: Props
        let style: Theme.SurveyStyle.InputQuestion
        let focusedQuestionId: FocusState<String?>.Binding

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
                    get: { props.value },
                    set: { props.textDidChange($0) }
                )
            )
            .focused(focusedQuestionId, equals: props.id)
            .setTextStyle(textStyle)
            .multilineTextAlignment(textStyle.alignment.textAlignment)
            .hiddenScrollContentBackground()
            .migrationAccessibilityHint(props.accessibility.fieldHint ?? "")
            .overlay(placeholder, alignment: .topLeading)
            .height(96)
            .applyLayer(layerStyle)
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

        private var isFocused: Bool {
            focusedQuestionId.wrappedValue == props.id
        }

        private var layerStyle: Theme.Layer {
            if isFocused {
                return style.option.selectedLayer
            } else if props.showValidationError {
                return style.option.highlightedLayer
            } else {
                return style.option.normalLayer
            }
        }

        private var textStyle: Theme.Text {
            if isFocused {
                return style.option.selectedText
            } else if props.showValidationError {
                return style.option.highlightedText
            } else {
                return style.option.normalText
            }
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
