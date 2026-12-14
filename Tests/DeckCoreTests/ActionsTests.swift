import XCTest
@testable import DeckCore

final class KillWarningTests: XCTestCase {
    func pane(_ target: (Int, Int), _ cmd: String) -> Pane {
        Pane(id: "%\(target.0)\(target.1)", sessionID: "$1", window: target.0, index: target.1, active: false, dead: false,
             command: cmd, path: "/")
    }

    func session(attached: Int, panes: [Pane]) -> Session {
        Session(id: "$1", name: "s", attached: attached, activity: .distantPast, created: .distantPast, windows: 1, panes: panes)
    }

    func testIdleUnattachedHasNoWarning() {
        XCTAssertEqual(KillWarning.lines(session(attached: 0, panes: [pane((0, 0), "zsh")])), [])
    }

    func testAttachedAndRunningProgramsAreListed() {
        let s = session(attached: 2, panes: [pane((0, 0), "2.1.296"), pane((0, 1), "zsh"), pane((1, 0), "vim")])
        XCTAssertEqual(KillWarning.lines(s), ["2 clients attached", "pane 0.0 running claude 2.1.296",
                                              "pane 1.0 running vim"])
    }
}

final class CreatePlanTests: XCTestCase {
    func testValidatePlain() {
        XCTAssertEqual(CreatePlan.validatePlain(name: "", dir: "~/a", existing: []), SessionName.Problem.empty.message)
        XCTAssertEqual(CreatePlan.validatePlain(name: "x", dir: "a/b", existing: []),
                       "Directory must be an absolute path or start with ~/")
        XCTAssertEqual(CreatePlan.validatePlain(name: "x", dir: "~/a", existing: ["x"]), SessionName.Problem.duplicate.message)
        XCTAssertNil(CreatePlan.validatePlain(name: "x", dir: "~/a", existing: []))
    }
}
