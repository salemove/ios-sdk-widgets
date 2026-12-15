@_spi(GliaWidgets) internal import GliaCoreSDK
import SwiftUI

extension Survey {
    struct SingleChoiceQuestionView: SwiftUI.View {
        let props: Props
        let style: Theme.SurveyStyle.SingleQuestion

        var body: some SwiftUI.View {
            VStack(spacing: 16) {
                QuestionTitleView(
                    title: props.title,
                    isRequired: props.isRequired,
                    accessibilityValue: props.accessibility.value,
                    style: style.title
                )
                VStack(spacing: 24) {
                    ForEach(props.options, id: \.value) { option in
                        CheckboxView(
                            props: .init(
                                title: option.name,
                                state: Self.checkboxState(with: props, option: option),
                                onSelection: { option.select(option) }
                            ),
                            style: style.option,
                            textStyle: style.option.title,
                            checkedTintColor: .init(hex: style.tintColor)
                        )
                    }
                }
                if props.showValidationError {
                    ValidationErrorView(style: style.error)
                }
            }
            .onAppear {
                props.options.forEach { Self.handleSelection(with: props, option: $0) }
            }
        }

        static func checkboxState(
            with props: Props,
            option: Survey.Option<String>
        ) -> CheckboxView.State {
            let isSelected = props.selected == option || (props.defaultOption == option && props.selected == nil)
            return isSelected ? .selected : .active
        }

        @discardableResult
        static func handleSelection(
            with props: Props,
            option opt: Survey.Option<String>
        ) -> CheckboxView.State {
            let state = checkboxState(with: props, option: opt)

            // Trigger selection manually because the option has
            // been selected by default, not because of user input.
            if state == .selected, props.selected == nil {
                opt.select(opt)
            }

            return state
        }
    }
}

extension Survey.SingleChoiceQuestionView {
    struct Props: SurveyQuestionPropsProtocol {
        let id: String
        let title: String
        let isRequired: Bool
        var showValidationError: Bool
        var options: [Survey.Option<String>]
        var selected: Survey.Option<String>?
        var defaultOption: Survey.Option<String>?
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
            options: [Survey.Option<String>] = [],
            selected: Survey.Option<String>? = nil,
            defaultOption: Survey.Option<String>? = nil,
            answerContainer: CoreSdkClient.SurveyAnswerContainer? = nil,
            accessibility: Accessibility
        ) {
            self.id = id
            self.title = title
            self.isRequired = isRequired
            self.showValidationError = showValidationError
            self.options = options
            self.selected = selected
            self.defaultOption = defaultOption
            self.answerContainer = answerContainer
            self.accessibility = accessibility
        }
    }
}
