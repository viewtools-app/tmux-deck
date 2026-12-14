import XCTest
@testable import DeckCore

final class HiddenStoreTests: XCTestCase {
    var defaults: UserDefaults!
    let suite = "td-tests-\(UUID().uuidString)"

    override func setUp() { defaults = UserDefaults(suiteName: suite) }
    override func tearDown() { defaults.removePersistentDomain(forName: suite) }

    func session(_ name: String) -> Session {
        Session(id: "$" + name, name: name, attached: 0, activity: .distantPast, created: .distantPast, windows: 1, panes: [])
    }

    func testHiddenSessionsAreFilteredWhenLocked() {
        let store = HiddenStore(defaults: defaults)
        store.hide(host: "devbox", session: "secret")
        let visible = store.visible([session("a"), session("secret")], host: "devbox", unlocked: false)
        XCTAssertEqual(visible.map(\.session.name), ["a"])
    }

    func testDropHiddenKeepsOnlyVisibleNames() {
        let store = HiddenStore(defaults: defaults)
        store.hide(host: "devbox", session: "secret")
        XCTAssertEqual(store.dropHidden(["a", "secret", "b"], host: "devbox"), ["a", "b"])
        XCTAssertEqual(store.dropHidden(["secret"], host: "devbox"), [])
        XCTAssertEqual(store.dropHidden(["secret"], host: "other"), ["secret"])
    }

    func testUnlockedShowsAllWithHiddenFlag() {
        let store = HiddenStore(defaults: defaults)
        store.hide(host: "devbox", session: "secret")
        let visible = store.visible([session("a"), session("secret")], host: "devbox", unlocked: true)
        XCTAssertEqual(visible.map(\.session.name), ["a", "secret"])
        XCTAssertEqual(visible.map(\.hidden), [false, true])
    }

    func testHiddenIsPerHost() {
        let store = HiddenStore(defaults: defaults)
        store.hide(host: "devbox", session: "x")
        XCTAssertFalse(store.isHidden(host: "wslbox", session: "x"))
    }

    func testRenamingHiddenSessionKeepsItHidden() {
        let store = HiddenStore(defaults: defaults)
        store.hide(host: "h", session: "old")
        store.rename(host: "h", old: "old", new: "new")
        XCTAssertTrue(store.isHidden(host: "h", session: "new"))
        XCTAssertFalse(store.isHidden(host: "h", session: "old"))
    }

    func testRenamingVisibleSessionDoesNotHideIt() {
        let store = HiddenStore(defaults: defaults)
        store.rename(host: "h", old: "a", new: "b")
        XCTAssertFalse(store.isHidden(host: "h", session: "b"))
    }

    func testUnhide() {
        let store = HiddenStore(defaults: defaults)
        store.hide(host: "h", session: "a")
        store.unhide(host: "h", session: "a")
        XCTAssertFalse(store.isHidden(host: "h", session: "a"))
    }

    func testPersistsAcrossInstances() {
        HiddenStore(defaults: defaults).hide(host: "h/x", session: "a/b")
        XCTAssertTrue(HiddenStore(defaults: defaults).isHidden(host: "h/x", session: "a/b"))
    }
}

final class SessionNameTests: XCTestCase {
    func testValid() { XCTAssertNil(SessionName.validate("Tình 🎮 a-b_c", existing: ["x"])) }
    func testEmpty() { XCTAssertEqual(SessionName.validate("  ", existing: []), .empty) }
    func testDotAndColon() {
        XCTAssertEqual(SessionName.validate("a.b", existing: []), .forbiddenCharacter)
        XCTAssertEqual(SessionName.validate("a:b", existing: []), .forbiddenCharacter)
    }
    func testControlCharacters() {
        XCTAssertEqual(SessionName.validate("a\tb", existing: []), .controlCharacter)
        XCTAssertEqual(SessionName.validate("a\nb", existing: []), .controlCharacter)
    }
    func testDuplicate() { XCTAssertEqual(SessionName.validate("x", existing: ["x"]), .duplicate) }
    func testDuplicateMessage() { XCTAssertEqual(SessionName.Problem.duplicate.message, "A session with this name already exists") }
}
