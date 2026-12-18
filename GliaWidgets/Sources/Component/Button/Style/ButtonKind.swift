enum ButtonKind {
    case close
    case visitorCodeClose
}

extension ButtonKind {
    var properties: ButtonProperties {
        switch self {
        case .close:
            return CloseButtonProperties()
        case .visitorCodeClose:
            return VisitorCodeCloseButtonProperties()
        }
    }
}
