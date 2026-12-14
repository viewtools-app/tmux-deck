import XCTest
@testable import DeckCore

final class ActivityStatusTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_000_000)

    func session(activity: TimeInterval = 100_000, windowActivity: TimeInterval? = nil, panes: [Pane] = [],
                 windows: [Window] = []) -> Session {
        var s = Session(id: "$1", name: "s", attached: 0, activity: now.addingTimeInterval(-activity),
                        created: .distantPast, windows: 1, panes: panes)
        s.windowActivity = windowActivity.map { now.addingTimeInterval(-$0) }
        s.windowList = windows
        return s
    }

    func status(_ s: Session, online: Bool = true, offset: TimeInterval = 0, threshold: TimeInterval = 120) -> SessionStatus {
        ActivityStatus.status(s, online: online, now: now, offset: offset, threshold: threshold)
    }

    func testThresholdEdge() {
        XCTAssertEqual(status(session(windowActivity: 120)), .busy)
        XCTAssertEqual(status(session(windowActivity: 121)), .idle)
    }

    func testPositiveOffsetHostAhead() {
        // host clock 60 s ahead: a stamp 150 s before the Mac now is 210 s old on the host scale
        XCTAssertEqual(status(session(windowActivity: 150), offset: 60), .idle)
        XCTAssertEqual(status(session(windowActivity: 100), offset: 60), .idle)
        XCTAssertEqual(status(session(windowActivity: 50), offset: 60), .busy)
    }

    func testNegativeOffsetHostBehind() {
        XCTAssertEqual(status(session(windowActivity: 150), offset: -60), .busy)
        XCTAssertEqual(status(session(windowActivity: 200), offset: -60), .idle)
    }

    func testFutureActivityIsBusy() {
        XCTAssertEqual(status(session(windowActivity: -500)), .busy)
    }

    func testFallsBackToSessionActivity() {
        XCTAssertEqual(status(session(activity: 10, windowActivity: nil)), .busy)
        XCTAssertEqual(status(session(activity: 1000, windowActivity: nil)), .idle)
    }

    func testOfflineHost() {
        XCTAssertEqual(status(session(windowActivity: 1), online: false), .offline)
    }

    func testClamp() {
        XCTAssertEqual(BusyThreshold.clamp(5), 10)
        XCTAssertEqual(BusyThreshold.clamp(7200), 3600)
        XCTAssertEqual(BusyThreshold.clamp(300), 300)
    }

    func testThresholdStore() {
        let suite = "td-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        XCTAssertEqual(BusyThreshold.defaultSeconds, 120)
        XCTAssertEqual(BusyThreshold.load(defaults: defaults), 120)
        BusyThreshold.save(300, defaults: defaults)
        XCTAssertEqual(BusyThreshold.load(defaults: defaults), 300)
        BusyThreshold.save(5, defaults: defaults)
        XCTAssertEqual(BusyThreshold.load(defaults: defaults), 10)
    }

    // MARK: row text and active pane

    func pane(_ command: String, title: String = "", window: Int = 0, index: Int = 0, active: Bool = true) -> Pane {
        Pane(id: "%\(window)\(index)", sessionID: "$1", window: window, index: index, active: active, dead: false,
             command: command, path: "/tmp", title: title)
    }

    func testRowTextIdleShell() {
        XCTAssertEqual(RowText.subtitle(session(panes: [pane("zsh", title: "devbox")])), "idle shell")
        XCTAssertEqual(RowText.subtitle(session(panes: [pane("-zsh", title: "")])), "idle shell")
    }

    func testRowTextTitleForProgram() {
        XCTAssertEqual(RowText.subtitle(session(panes: [pane("2.1.5", title: "✳ Claude Code")])), "✳ Claude Code")
    }

    func testRowTextOtherProgramIgnoresTitle() {
        XCTAssertEqual(RowText.subtitle(session(panes: [pane("node", title: "devbox")])), "node")
    }

    func testRowTextEmptyTitleUsesCommand() {
        XCTAssertEqual(RowText.subtitle(session(panes: [pane("htop")])), "htop")
        XCTAssertEqual(RowText.subtitle(session(panes: [pane("claude")])), "claude")
    }

    func testRowTextNoPanes() {
        XCTAssertEqual(RowText.subtitle(session()), "")
    }

    func testActivePaneUsesActiveWindow() {
        let panes = [pane("a", window: 0, index: 0, active: true), pane("b", window: 1, index: 0, active: false),
                     pane("c", window: 1, index: 1, active: true)]
        let windows = [Window(index: 0, name: "w0", layout: "", active: false), Window(index: 1, name: "w1", layout: "", active: true)]
        XCTAssertEqual(session(panes: panes, windows: windows).activePane?.command, "c")
        // no active pane flag in the active window: first pane of that window
        let p2 = [pane("a", window: 0, active: true), pane("b", window: 1, index: 0, active: false)]
        XCTAssertEqual(session(panes: p2, windows: windows).activePane?.command, "b")
        // no window list: first pane's window
        XCTAssertEqual(session(panes: panes).activePane?.command, "a")
        XCTAssertNil(session().activePane)
    }
}
