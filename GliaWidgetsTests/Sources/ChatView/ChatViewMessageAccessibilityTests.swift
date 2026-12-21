@testable import GliaWidgets
import XCTest

final class ChatViewMessageAccessibilityTests: XCTestCase {
    func test_messagesAreNumberedPerAuthorInDisplayOrder() {
        let view = makeView(sections: [
            [visitorItem("v0"), operatorItem("o0")],
            [],
            [ChatItem(kind: .queueOperator)],
            [visitorItem("v1"), operatorItem("o1"), ChatItem(kind: .transferring), visitorItem("v2")]
        ])

        XCTAssertEqual(
            view.messageAccessibility(at: IndexPath(row: 0, section: 0)),
            .init(identifier: "chat_message_visitor_0", text: "v0")
        )
        XCTAssertEqual(
            view.messageAccessibility(at: IndexPath(row: 1, section: 0)),
            .init(identifier: "chat_message_operator_0", text: "o0")
        )
        XCTAssertEqual(
            view.messageAccessibility(at: IndexPath(row: 0, section: 3)),
            .init(identifier: "chat_message_visitor_1", text: "v1")
        )
        XCTAssertEqual(
            view.messageAccessibility(at: IndexPath(row: 1, section: 3)),
            .init(identifier: "chat_message_operator_1", text: "o1")
        )
        XCTAssertEqual(
            view.messageAccessibility(at: IndexPath(row: 3, section: 3)),
            .init(identifier: "chat_message_visitor_2", text: "v2")
        )
    }

    func test_itemsWithoutAuthorHaveNoMessageIdentifier() {
        let view = makeView(sections: [
            [ChatItem(kind: .queueOperator), ChatItem(kind: .transferring)]
        ])

        XCTAssertNil(view.messageAccessibility(at: IndexPath(row: 0, section: 0)))
        XCTAssertNil(view.messageAccessibility(at: IndexPath(row: 1, section: 0)))
    }
}

private extension ChatViewMessageAccessibilityTests {
    func makeView(sections: [[ChatItem]]) -> ChatView {
        let view = ChatView(
            with: .mock(),
            messageRenderer: .webRenderer,
            environment: .init(
                data: .failing,
                uuid: { .mock },
                gcd: .failing,
                imageViewCache: .failing,
                timerProviding: .failing,
                uiApplication: .failing,
                uiScreen: .failing,
                combineScheduler: .mock
            ),
            props: .init(header: .mock())
        )
        view.numberOfSections = { sections.count }
        view.numberOfRows = { sections[$0].count }
        view.itemForRow = { row, section in sections[section][row] }
        return view
    }

    func visitorItem(_ content: String) -> ChatItem {
        ChatItem(kind: .visitorMessage(.mock(sender: .visitor, content: content), status: nil))
    }

    func operatorItem(_ content: String) -> ChatItem {
        ChatItem(kind: .operatorMessage(.mock(sender: .operator, content: content), showsImage: false, imageUrl: nil))
    }
}
