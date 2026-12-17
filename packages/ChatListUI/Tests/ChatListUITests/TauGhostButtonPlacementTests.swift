import XCTest
@testable import ChatListUI

final class TauGhostButtonPlacementTests: XCTestCase {
    func testFreeLeadingEdgeKeepsDefaultPosition() {
        let result = TauGhostButtonPlacement(windowButtonsInset: 0, openAppsTitleReserve: 0, isVisible: true)
        XCTAssertEqual(result.x, 14)
        XCTAssertEqual(result.titleLeadingReserve, 0)
    }

    func testWindowButtonsOverHeaderMoveButtonPastThem() {
        let result = TauGhostButtonPlacement(windowButtonsInset: 70, openAppsTitleReserve: 0, isVisible: true)
        XCTAssertEqual(result.x, 78)
        XCTAssertEqual(result.titleLeadingReserve, 112)
    }

    func testOpenAppsButtonInTitleRowMovesButtonPastIt() {
        let openApps = ChatListOpenAppsPlacement(containerWidth: 320, windowButtonsInset: 0, titleRowHeight: 50, searchRowY: 50, searchHeight: 30)
        let result = TauGhostButtonPlacement(windowButtonsInset: 0, openAppsTitleReserve: openApps.titleLeadingReserve, isVisible: true)
        XCTAssertGreaterThanOrEqual(result.x, openApps.frame.maxX + 8)
        XCTAssertEqual(result.titleLeadingReserve, result.x + 34)
    }

    func testHiddenButtonReservesNoTitleSpace() {
        let result = TauGhostButtonPlacement(windowButtonsInset: 70, openAppsTitleReserve: 0, isVisible: false)
        XCTAssertEqual(result.x, 78)
        XCTAssertEqual(result.titleLeadingReserve, 0)
    }

    func testTitleWidthLimitKeepsTitleAndStoriesBetweenButtonAndTrailingControls() {
        let result = TauGhostButtonPlacement(windowButtonsInset: 70, openAppsTitleReserve: 0, isVisible: true)
        let trailingX: CGFloat = 300 - 14 - 60 - 4
        let limit = result.titleWidthLimit(titleRowTrailingX: trailingX, storiesWidth: 59)
        XCTAssertEqual(limit, 51)
        XCTAssertLessThanOrEqual(result.titleLeadingReserve + 59 + (limit ?? 0), trailingX)
    }

    func testTitleWidthLimitIsNotAppliedAtDefaultPosition() {
        let result = TauGhostButtonPlacement(windowButtonsInset: 0, openAppsTitleReserve: 0, isVisible: true)
        XCTAssertNil(result.titleWidthLimit(titleRowTrailingX: 222, storiesWidth: 59))
    }
}
