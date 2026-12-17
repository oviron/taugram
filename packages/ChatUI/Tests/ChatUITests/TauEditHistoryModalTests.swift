import AppKit
import TGUIKit
import XCTest
@testable import ChatUI

final class TauEditHistoryModalTests: XCTestCase {
    override func setUp() {
        super.setUp()
        UITestBootstrap.install()
    }

    func testLoadViewDoesNotTouchCenterBarAndShowsModalHeaderTitle() throws {
        let controller = TauEditHistoryModalController(versions: [
            (title: "ORIGINAL", text: "first"),
            (title: "CURRENT", text: "second")
        ])

        controller.loadView()

        XCTAssertNil(controller.centerBarView)
        XCTAssertEqual(controller.modalHeader?.center?.title, "Edit History")
        XCTAssertNotNil(controller.modalHeader?.left)
        XCTAssertEqual(controller.bar.height, 0)
        XCTAssertEqual(controller.view.frame.height, 420)

        let scrollView = try XCTUnwrap(controller.view.subviews.compactMap { $0 as? ScrollView }.first)
        let documentView = try XCTUnwrap(scrollView.documentView)
        let contentTop = try XCTUnwrap(documentView.subviews.map(\.frame.minY).min())
        XCTAssertGreaterThanOrEqual(contentTop, 56)
    }
}
