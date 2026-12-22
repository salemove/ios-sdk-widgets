enum ButtonKind {
    case close
}

extension ButtonKind {
    var properties: ButtonProperties {
        switch self {
        case .close:
            return CloseButtonProperties()
        }
    }
}
