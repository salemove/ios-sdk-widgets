@_spi(GliaWidgets) internal import GliaCoreSDK
import SwiftUI

extension Survey {
    struct ScaleQuestionView: SwiftUI.View {
        let props: Props
        let style: Theme.SurveyStyle.ScaleQuestion

        var body: some SwiftUI.View {
            VStack(spacing: 16) {
                QuestionTitleView(
                    title: props.title,
                    isRequired: props.isRequired,
                    accessibilityValue: props.accessibility.value,
                    style: style.title
                )
                HStack(spacing: 16) {
                    ForEach(props.options, id: \.value) { option in
                        ButtonView(
                            props: .init(
                                title: option.name,
                                state: buttonState(for: option),
                                onSelection: { option.select(option) }
                            ),
                            style: style.option,
                            minWidth: 52,
                            minHeight: 52
                        )
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .maxWidth(alignment: .leading)
                if props.showValidationError {
                    ValidationErrorView(style: style.error)
                }
            }
        }

        private func buttonState(for option: Survey.Option<Int>) -> ButtonView.State {
            if option == props.selected {
                return .selected
            }
            return props.showValidationError ? .highlighted : .active
        }
    }
}

extension Survey.ScaleQuestionView {
    struct Props: SurveyQuestionPropsProtocol {
        let id: String
        let title: String
        let isRequired: Bool
        var showValidationError: Bool
        var options: [Survey.Option<Int>]
        var selected: Survey.Option<Int>?
        var answerContainer: CoreSdkClient.SurveyAnswerContainer?
        let accessibility: Accessibility

        var isValid: Bool {
            guard isRequired else { return true }
            return selected != nil
        }

        init(
            id: String,
            title: String,
            isRequired: Bool,
            showValidationError: Bool = false,
            options: [Survey.Option<Int>] = [],
            selected: Survey.Option<Int>? = nil,
            answerContainer: CoreSdkClient.SurveyAnswerContainer? = nil,
            accessibility: Accessibility
        ) {
            self.id = id
            self.title = title
            self.isRequired = isRequired
            self.showValidationError = showValidationError
            self.options = options
            self.selected = selected
            self.answerContainer = answerContainer
            self.accessibility = accessibility
        }
    }
}
