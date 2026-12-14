import XCTest
@testable import DeckCore

/// Runs the prepare command via /bin/sh with a fake `tmux`: has-session follows TD_EXISTS, every call logs its argv.
final class CreateSessionTests: XCTestCase {
    var dir: URL!

    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent("td-create-\(UUID().uuidString)")
        let bin = dir.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let tmux = bin.appendingPathComponent("tmux")
        try """
        #!/bin/sh
        printf '%s\\037' "$@" >> "$TD_LOG"; printf '\\n' >> "$TD_LOG"
        [ "$1" = has-session ] && { [ "$TD_EXISTS" = 1 ]; exit $?; }
        exit 0
        """.write(to: tmux, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: tmux.path)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: dir) }

    func run(_ command: String, exists: Bool) throws -> (exit: Int32, calls: [[String]], stderr: String) {
        let log = dir.appendingPathComponent("log")
        try? FileManager.default.removeItem(at: log)
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", command]
        p.environment = ["PATH": dir.appendingPathComponent("bin").path + ":/usr/bin:/bin", "HOME": dir.path,
                         "TD_LOG": log.path, "TD_EXISTS": exists ? "1" : "0"]
        let err = Pipe()
        p.standardError = err
        try p.run(); p.waitUntilExit()
        let text = (try? String(contentsOf: log, encoding: .utf8)) ?? ""
        let calls = text.split(separator: "\n").map { $0.split(separator: "\u{1F}", omittingEmptySubsequences: false).dropLast().map(String.init) }
        return (p.terminationStatus, calls, String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self))
    }

    func testWorkspaceNameRuleMatchesWS() {
        XCTAssertEqual(CreatePlan.workspace(base: "~/Working/acme", workspace: "acme", project: "web_frontend",
                                            instance: "fixbug", makeDir: false).sessionName,
                       "acme-web_frontend-fixbug")
        XCTAssertEqual(CreatePlan.workspace(base: "~/w", workspace: "personal", project: "p", instance: "", makeDir: false)
                        .sessionName, "personal-p")
    }

    func testDotsAndColonsBecomeUnderscoreLikeTmux() {
        XCTAssertEqual(CreatePlan.workspace(base: "~/w", workspace: "personal", project: "site.io", instance: "a:b",
                                            makeDir: false).sessionName, "personal-site_io-a_b")
    }

    func testCreatesWhenMissingWithMainWindowAndTitles() throws {
        try FileManager.default.createDirectory(at: dir.appendingPathComponent("Working/acme/my app"), withIntermediateDirectories: true)
        let plan = CreatePlan.workspace(base: "~/Working/acme", workspace: "acme", project: "my app", instance: "", makeDir: false)
        let r = try run(plan.prepareCommand!, exists: false)
        XCTAssertEqual(r.exit, 0, r.stderr)
        XCTAssertEqual(r.calls, [
            ["has-session", "-t", "=acme-my app"],
            ["new-session", "-d", "-s", "acme-my app", "-n", "main", "-c", dir.path + "/Working/acme/my app"],
            ["set-option", "-t", "=acme-my app:", "set-titles", "on"],
            ["set-option", "-t", "=acme-my app:", "set-titles-string", "#S  #{pane_current_path}"],
        ])
    }

    func testExistingSessionIsNotRecreatedButGetsTitles() throws {
        let plan = CreatePlan.workspace(base: "~/w", workspace: "personal", project: "p", instance: "", makeDir: false)
        let r = try run(plan.prepareCommand!, exists: true)
        XCTAssertEqual(r.exit, 0)
        XCTAssertEqual(r.calls.map(\.first), ["has-session", "set-option", "set-option"])
    }

    func testMissingDirectoryStopsWithoutCreating() throws {
        let plan = CreatePlan.workspace(base: "~/nope", workspace: "personal", project: "p", instance: "", makeDir: false)
        let r = try run(plan.prepareCommand!, exists: false)
        XCTAssertEqual(r.exit, 3)
        XCTAssertTrue(r.stderr.contains("No such directory"), r.stderr)
        XCTAssertEqual(r.calls.map(\.first), ["has-session"])
    }

    func testMakeDirCreatesProjectFolder() throws {
        let plan = CreatePlan.workspace(base: "~/new ws", workspace: "personal", project: "$(x)", instance: "", makeDir: true)
        let r = try run(plan.prepareCommand!, exists: false)
        XCTAssertEqual(r.exit, 0, r.stderr)
        var isDir: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.path + "/new ws/$(x)", isDirectory: &isDir) && isDir.boolValue)
    }

    func testPlainCreatesDetachedSession() throws {
        let plan = CreatePlan.plain(name: "x'y", dir: RemotePath("~")!)
        let r = try run(plan.prepareCommand!, exists: false)
        XCTAssertEqual(r.calls.map(\.first), ["has-session", "new-session"])
        XCTAssertEqual(r.calls[1], ["new-session", "-d", "-s", "x'y", "-c", dir.path])
    }

    func testValidateWorkspace() {
        XCTAssertEqual(CreatePlan.validateWorkspace(base: "~/w", project: "", instance: ""), "Choose or enter a project")
        XCTAssertEqual(CreatePlan.validateWorkspace(base: "rel", project: "p", instance: ""),
                       "Workspace directory must be an absolute path or start with ~/")
        XCTAssertEqual(CreatePlan.validateWorkspace(base: "~/w", project: "a/b", instance: ""), "Project name cannot contain /")
        XCTAssertNil(CreatePlan.validateWorkspace(base: "~/w", project: "p", instance: "x"))
    }
}

final class WorkspaceStoreTests: XCTestCase {
    func testDefaultsThenPerHostOverride() {
        let suite = "td-ws-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: suite)!
        defer { d.removePersistentDomain(forName: suite) }
        let store = WorkspaceStore(defaults: d)
        XCTAssertEqual(store.workspaces(host: "devbox"), Workspaces.defaults)
        store.set([Workspace(name: "lab", dir: "~/lab")], host: "wslbox")
        XCTAssertEqual(WorkspaceStore(defaults: d).workspaces(host: "wslbox"), [Workspace(name: "lab", dir: "~/lab")])
        XCTAssertEqual(store.workspaces(host: "devbox"), Workspaces.defaults)
    }
}

final class WorkspaceValidationTests: XCTestCase {
    func testProblemsAndSavable() {
        let ok = Workspace(name: "work", dir: "~/p")
        let noName = Workspace(name: "", dir: "/srv")
        let badDir = Workspace(name: "x", dir: "rel")
        XCTAssertEqual(noName.nameProblem, "Name is required")
        XCTAssertNil(noName.dirProblem)
        XCTAssertEqual(badDir.dirProblem, "Use an absolute path or ~/")
        XCTAssertNil(badDir.nameProblem)
        XCTAssertEqual(Workspaces.savable([ok, noName, badDir]), [ok])
    }

    func testDuplicateWorkspaceNamesFlagEveryRowSharingTheName() {
        let list = [Workspace(name: "a", dir: "~/x"), Workspace(name: "b", dir: "~/x"), Workspace(name: "a", dir: "~/y")]
        XCTAssertEqual(Workspaces.nameProblem(at: 0, in: list), "Name is already used")
        XCTAssertNil(Workspaces.nameProblem(at: 1, in: list))
        XCTAssertEqual(Workspaces.nameProblem(at: 2, in: list), "Name is already used")
        XCTAssertEqual(Workspaces.nameProblem(at: 0, in: [Workspace(name: "", dir: "~/x")]), "Name is required")
    }

    func testDuplicatesBlockSavingSoNoRowIsDropped() {
        let dup = [Workspace(name: "a", dir: "~/x"), Workspace(name: "b", dir: "~/x"), Workspace(name: "a", dir: "~/y")]
        XCTAssertNil(Workspaces.toSave(dup))   // keep the last saved list until the user fixes the names
        let fixed = [Workspace(name: "ab", dir: "~/x"), Workspace(name: "b", dir: "~/x"), Workspace(name: "", dir: "~/y")]
        XCTAssertEqual(Workspaces.toSave(fixed), [fixed[0], fixed[1]])   // invalid rows are still skipped
    }

    func testNewWorkspaceNameIsUnique() {
        XCTAssertEqual(Workspaces.newName(existing: []), "new")
        XCTAssertEqual(Workspaces.newName(existing: [Workspace(name: "new", dir: "~/")]), "new-2")
        XCTAssertEqual(Workspaces.newName(existing: [Workspace(name: "new", dir: "~/"), Workspace(name: "new-2", dir: "~/")]), "new-3")
    }
}
