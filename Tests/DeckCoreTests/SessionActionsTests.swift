import XCTest
@testable import DeckCore

final class SessionActionsTests: XCTestCase {
    func av(online: Bool = true, path: String = "/work", editor: Bool = true, killing: Bool = false, hidden: Bool = false) -> Set<SessionAction> {
        SessionActions.available(online: online, path: path, hasEditor: editor, killing: killing, hidden: hidden)
    }

    func testOnlineAll() { XCTAssertEqual(av(), [.attach, .openInEditor, .rename, .hide, .kill]) }
    func testHiddenOffersUnhide() { XCTAssertEqual(av(hidden: true), [.attach, .openInEditor, .rename, .unhide, .kill]) }
    func testOffline() { XCTAssertEqual(av(online: false), [.hide]) }
    func testOfflineHidden() { XCTAssertEqual(av(online: false, hidden: true), [.unhide]) }
    func testNoPathNoEditor() {
        XCTAssertFalse(av(path: "").contains(.openInEditor))
        XCTAssertFalse(av(editor: false).contains(.openInEditor))
    }
    func testKillingDisablesKillOnly() {
        XCTAssertEqual(av(killing: true), [.attach, .openInEditor, .rename, .hide])
    }
}
