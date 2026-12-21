import Foundation

extension ChatView {
    /// Identifies a message bubble for UI automation by its author and its position among
    /// that author's messages in display order, for example `chat_message_visitor_0`.
    func messageAccessibility(at indexPath: IndexPath) -> ChatItemCell.MessageAccessibility? {
        guard let item = itemForRow?(indexPath.row, indexPath.section),
              let role = item.messageRole
        else { return nil }

        var ordinal = 0
        for section in 0...indexPath.section {
            let precedingRowCount = section == indexPath.section ? indexPath.row : (numberOfRows?(section) ?? 0)
            for row in 0..<max(precedingRowCount, 0) where itemForRow?(row, section)?.messageRole == role {
                ordinal += 1
            }
        }

        return .init(
            identifier: "chat_message_\(role.rawValue)_\(ordinal)",
            text: item.messageText ?? ""
        )
    }
}

extension ChatItem {
    enum MessageRole: String {
        case visitor
        case `operator`
    }

    var messageRole: MessageRole? {
        switch kind {
        case .outgoingMessage, .visitorMessage:
            return .visitor
        case .operatorMessage, .choiceCard, .customCard, .gvaPersistentButton, .gvaResponseText, .gvaQuickReply, .gvaGallery:
            return .operator
        case .queueOperator, .callUpgrade, .operatorConnected, .transferring, .unreadMessageDivider, .systemMessage:
            return nil
        }
    }

    var messageText: String? {
        switch kind {
        case let .outgoingMessage(message, _):
            return message.payload.content
        case let .visitorMessage(message, _),
             let .operatorMessage(message, _, _),
             let .choiceCard(message, _, _, _),
             let .customCard(message, _, _, _),
             let .gvaGallery(message, _, _, _):
            return message.content
        case let .gvaResponseText(_, responseText, _, _):
            return responseText.content.string
        case let .gvaPersistentButton(_, button, _, _),
             let .gvaQuickReply(_, button, _, _):
            return button.content.string
        case .queueOperator, .callUpgrade, .operatorConnected, .transferring, .unreadMessageDivider, .systemMessage:
            return nil
        }
    }
}
