@_spi(GliaWidgets) internal import GliaCoreSDK
import SwiftUI

extension Survey {
    struct BooleanQuestionView: SwiftUI.View {
        let props: Props
        let style: Theme.SurveyStyle.BooleanQuestion

        var body: some SwiftUI.View {
            VStack(spacing: 16) {
                QuestionTitleView(
                    title: props.title,
                    isRequired: props.isRequired,
                    accessibilityValue: props.accessibility.value,
                    style: style.title
                )
                OptionButtonsRow(
                    options: props.options,
                    selected: props.selected,
                    showValidationError: props.showValidationError,
                    style: style.option,
                    minWidth: 65,
                    minHeight: 48
                )
                if props.showValidationError {
                    ValidationErrorView(style: style.error)
                }
            }
        }
    }
}

extension Survey.BooleanQuestionView {
    struct Props: SurveyQuestionPropsProtocol {
        let id: String
        let title: String
        let isRequired: Bool
        var showValidationError: Bool
        var options: [Survey.Option<Bool>]
        var selected: Survey.Option<Bool>?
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
            options: [Survey.Option<Bool>] = [],
            selected: Survey.Option<Bool>? = nil,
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
