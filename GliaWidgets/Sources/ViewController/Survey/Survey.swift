@_spi(GliaWidgets) internal import GliaCoreSDK
import Foundation

enum Survey {
    typealias QuestionPropsProtocol = SurveyQuestionPropsProtocol

    struct Option<Value: Equatable>: Equatable {
        let name: String
        let value: Value
        var select: (Self) -> Void = { _ in }

        static func == (lhs: Self, rhs: Self) -> Bool {
            lhs.name == rhs.name && lhs.value == rhs.value
        }
    }
}

extension Survey {
    enum OptionState {
        case active, highlighted, selected

        func accessibilityLabel(title: String) -> String {
            switch self {
            case .selected:
                return Localization.Survey.Question.OptionButton.Selected.Accessibility.label
                    .withButtonTitle(title)
            case .active, .highlighted:
                return Localization.Survey.Question.OptionButton.Unselected.Accessibility.label
                    .withButtonTitle(title)
            }
        }
    }
}

protocol SurveyQuestionPropsProtocol {
    var id: String { get }
    var isValid: Bool { get }
    var showValidationError: Bool { get set }
    var answerContainer: CoreSdkClient.SurveyAnswerContainer? { get set }
}
