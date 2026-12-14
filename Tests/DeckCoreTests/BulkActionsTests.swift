import XCTest
@testable import DeckCore

final class BulkActionsTests: XCTestCase {
    func live(_ n: String, hidden: Bool = false) -> BulkItem { BulkItem(name: n, kind: .live(hidden: hidden)) }
    func saved(_ n: String) -> BulkItem { BulkItem(name: n, kind: .saved) }
    func en(_ items: [BulkItem], online: Bool = true, restoring: Set<String> = []) -> Set<BulkAction> {
        BulkAvailability.enabled(items: items, hostOnline: online, restoring: restoring)
    }

    // A6
    func testSingleLiveOnline() { XCTAssertEqual(en([live("a")]), [.kill, .hide]) }
    func testSingleHiddenLive() { XCTAssertEqual(en([live("a", hidden: true)]), [.kill, .hide, .unhide]) }
    func testLiveOffline() { XCTAssertEqual(en([live("a"), live("b")], online: false), [.hide]) }
    func testSavedOnline() { XCTAssertEqual(en([saved("a"), saved("b")]), [.restore, .forget]) }
    func testSavedOffline() { XCTAssertEqual(en([saved("a")], online: false), [.forget]) }
    func testMixedEnablesNothing() { XCTAssertEqual(en([live("a"), saved("b")]), []) }
    func testMixedHidden() {
        XCTAssertEqual(en([live("a", hidden: true), live("b")]), [.kill, .hide])
        XCTAssertEqual(en([live("a", hidden: true), live("b", hidden: true)]), [.kill, .hide, .unhide])
    }
    func testRestoringDisablesRestoreOnly() {
        XCTAssertEqual(en([saved("a"), saved("b")], restoring: ["b"]), [.forget])
        XCTAssertEqual(en([saved("a"), saved("b")], restoring: ["zzz"]), [.restore, .forget])
    }
    func testEmpty() { XCTAssertEqual(en([]), []) }

    func testShowsUnhideOnlyWhenAllHidden() {
        XCTAssertTrue(BulkAvailability.showsUnhide(items: [live("a", hidden: true), live("b", hidden: true)]))
        XCTAssertFalse(BulkAvailability.showsUnhide(items: [live("a", hidden: true), live("b")]))
        XCTAssertFalse(BulkAvailability.showsUnhide(items: []))
        XCTAssertFalse(BulkAvailability.showsUnhide(items: [saved("a")]))
    }

    // A7
    func testDeleteMapsToKillOnlyWhenEnabled() {
        XCTAssertEqual(BulkAvailability.deleteAction(items: [live("a"), live("b")], hostOnline: true, restoring: []), .kill)
        XCTAssertNil(BulkAvailability.deleteAction(items: [live("a")], hostOnline: false, restoring: []))
        XCTAssertNil(BulkAvailability.deleteAction(items: [saved("a")], hostOnline: true, restoring: []))
        XCTAssertNil(BulkAvailability.deleteAction(items: [live("a"), saved("b")], hostOnline: true, restoring: []))
    }

    // A12
    func testRunContinuesPastFailureKeepsOrder() async {
        var seen: [String] = []
        let r = await BulkRun.run(names: ["a", "b", "c"]) { n in
            seen.append(n)
            return n == "b" ? "boom" : nil
        }
        XCTAssertEqual(seen, ["a", "b", "c"])
        XCTAssertEqual(r.done, ["a", "c"])
        XCTAssertEqual(r.failed, [.init(name: "b", reason: "boom")])
        XCTAssertFalse(r.isClean)
    }
    func testSkippedIsNeitherDoneNorFailedNorCounted() async {
        let r = await BulkRun.run(names: ["a", "b", "c"]) { n -> BulkStep in
            n == "a" ? .skipped : (n == "b" ? .failed("boom") : .done)
        }
        XCTAssertEqual(r.done, ["c"])
        XCTAssertEqual(r.skipped, ["a"])
        XCTAssertEqual(r.message(action: .restore), "1 of 2 restored. Failed:\nb: boom")
    }
    func testRunAllOkAndEmpty() async {
        let ok = await BulkRun.run(names: ["a", "b"]) { _ in nil }
        XCTAssertTrue(ok.isClean)
        let empty = await BulkRun.run(names: []) { _ in "x" }
        XCTAssertTrue(empty.isClean)
        XCTAssertEqual(empty.done, [])
    }

    // A13
    func testMessageMulti() {
        let r = BulkResult(done: ["a"], failed: [.init(name: "b", reason: "no server"), .init(name: "c", reason: "exit 1")])
        XCTAssertEqual(r.message(action: .kill), "1 of 3 killed. Failed:\nb: no server\nc: exit 1")
        XCTAssertEqual(r.message(action: .restore), "1 of 3 restored. Failed:\nb: no server\nc: exit 1")
    }
    func testMessageAllFail() {
        let r = BulkResult(done: [], failed: [.init(name: "a", reason: "x"), .init(name: "b", reason: "y")])
        XCTAssertEqual(r.message(action: .kill), "0 of 2 killed. Failed:\na: x\nb: y")
    }
    func testMessageSingleKeepsTodaysText() {
        let k = BulkResult(done: [], failed: [.init(name: "a", reason: "can't find session: a")])
        XCTAssertEqual(k.message(action: .kill), "Failed to kill session: can't find session: a")
        let r = BulkResult(done: [], failed: [.init(name: "a", reason: "exit 1")])
        XCTAssertEqual(r.message(action: .restore), "Failed to restore session:\na: exit 1")
    }

    func testMessageNamesTheHostWhenGiven() {
        let k = BulkResult(done: [], failed: [.init(name: "a", reason: "exit 1")])
        XCTAssertEqual(k.message(action: .kill, host: "devbox"), "Failed to kill session a on devbox: exit 1")
        XCTAssertEqual(k.message(action: .restore, host: "devbox"), "Failed to restore session on devbox:\na: exit 1")
        let many = BulkResult(done: ["a"], failed: [.init(name: "b", reason: "x")])
        XCTAssertEqual(many.message(action: .kill, host: LocalHost.id), "1 of 2 killed on This Mac. Failed:\nb: x")
    }

    // A9, A10, A11
    func testSingleKillTextUnchanged() {
        let plain = BulkConfirm.kill(names: ["a"], host: "devbox", warnings: [[]])
        XCTAssertEqual(plain.title, "Kill session a?")
        XCTAssertEqual(plain.message, "The session on devbox will be terminated.")
        let warn = BulkConfirm.kill(names: ["a"], host: "devbox", warnings: [["1 client attached", "pane %1 running vim"]])
        XCTAssertEqual(warn.message, "This will stop:\n• 1 client attached\n• pane %1 running vim")
    }
    func testMultiKillListsEveryName() {
        let c = BulkConfirm.kill(names: ["a", "b", "c"], host: "devbox", warnings: [[], ["1 client attached"], []])
        XCTAssertEqual(c.title, "Kill 3 sessions?")
        XCTAssertEqual(c.message, "The sessions on devbox will be terminated:\n• a\n• b\n   - 1 client attached\n• c")
    }
    func testForgetListsEveryName() {
        let c = BulkConfirm.forget(names: ["a", "b"])
        XCTAssertEqual(c.title, "Forget 2 saved sessions?")
        XCTAssertEqual(c.message, "These saved sessions will be removed and can't be restored:\n• a\n• b")
    }
    func testForgetSingleNamesTheSession() {
        let c = BulkConfirm.forget(names: ["a"])
        XCTAssertEqual(c.title, "Forget a?")
        XCTAssertEqual(c.message, "Its saved layout will be deleted.")
    }
}

final class InFlightTests: XCTestCase {
    func testClaimReturnsOnlyNewNamesAndReleaseFreesThem() {
        var f = InFlight()
        XCTAssertEqual(f.claim(host: "h", names: ["a", "b"]), ["a", "b"])
        XCTAssertTrue(f.contains(host: "h", name: "a"))
        XCTAssertEqual(f.claim(host: "h", names: ["b", "c"]), ["c"])
        f.release(host: "h", name: "a")
        XCTAssertFalse(f.contains(host: "h", name: "a"))
        XCTAssertEqual(f.claim(host: "h", names: ["a"]), ["a"])
    }

    func testSameNameOnAnotherHostIsIndependent() {
        var f = InFlight()
        _ = f.claim(host: "h1", names: ["a"])
        XCTAssertEqual(f.claim(host: "h2", names: ["a"]), ["a"])
    }

    func testDuplicateNamesInOneClaimCountOnce() {
        var f = InFlight()
        XCTAssertEqual(f.claim(host: "h", names: ["a", "a"]), ["a"])
    }

    func testKillDisabledWhileAnyItemIsKilling() {
        let items = [BulkItem(name: "a", kind: .live(hidden: false)), BulkItem(name: "b", kind: .live(hidden: false))]
        XCTAssertEqual(BulkAvailability.enabled(items: items, hostOnline: true, restoring: [], killing: ["b"]), [.hide])
        XCTAssertNil(BulkAvailability.deleteAction(items: items, hostOnline: true, restoring: [], killing: ["a"]))
    }
}
