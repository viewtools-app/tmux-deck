import XCTest
@testable import DeckCore

final class SettingsSummaryTests: XCTestCase {
    func testHostsCountsAndSingular() {
        XCTAssertEqual(SettingsSummary.hosts(listed: 4, polled: 3, online: 2), "4 hosts · 3 polled · 2 online")
        XCTAssertEqual(SettingsSummary.hosts(listed: 1, polled: 1, online: 1), "1 host · 1 polled · 1 online · No hosts in ~/.ssh/config")
    }

    func testHostsWithoutSSHEntriesNamesConfigSource() {
        XCTAssertEqual(SettingsSummary.hosts(listed: 1, polled: 0, online: 0), "1 host · 0 polled · 0 online · No hosts in ~/.ssh/config")
        XCTAssertEqual(SettingsSummary.hosts(listed: 0, polled: 0, online: 0), "0 hosts · 0 polled · 0 online · No hosts in ~/.ssh/config")
    }

    func testHostsCountsOnlyListedPolledHosts() {
        XCTAssertEqual(SettingsSummary.hosts(
            listed: [LocalHost.id, "devbox"],
            polled: [LocalHost.id, "devbox", "wslbox"],
            online: [LocalHost.id, "wslbox"]), "2 hosts · 2 polled · 1 online")
    }

    func testHostsIgnoresOnlineStateForDisabledRows() {
        XCTAssertEqual(SettingsSummary.hosts(
            listed: [LocalHost.id, "devbox"], polled: [LocalHost.id],
            online: [LocalHost.id, "devbox"]), "2 hosts · 1 polled · 1 online")
        XCTAssertEqual(SettingsSummary.hosts(
            listed: [LocalHost.id], polled: ["wslbox"], online: ["wslbox"]),
            "1 host · 0 polled · 0 online · No hosts in ~/.ssh/config")
    }

    func testGeneralUsesPickerThresholdWording() {
        let cases: [(TimeInterval, String)] = [
            (10, "10 seconds"), (30, "30 seconds"), (60, "1 min"), (120, "2 min"),
            (300, "5 min"), (600, "10 min"), (1800, "30 min"), (3600, "1 hour"),
            (45, "45 seconds"), (90, "1 min")
        ]
        for (seconds, label) in cases {
            XCTAssertEqual(BusyThreshold.label(seconds), label)
            XCTAssertEqual(SettingsSummary.general(threshold: seconds), "Busy while output arrived within the last " + label)
        }
    }

    func testWorkspaceCountsAndEmptyCase() {
        XCTAssertEqual(SettingsSummary.workspaces(count: 2, host: "devbox"), "2 workspaces on devbox")
        XCTAssertEqual(SettingsSummary.workspaces(count: 1, host: "This Mac"), "1 workspace on This Mac")
        XCTAssertEqual(SettingsSummary.workspaces(count: 0, host: "devbox"), "No workspaces for this host")
    }

    func testTerminalNamesChoice() {
        XCTAssertEqual(SettingsSummary.terminal(name: "Ghostty"), "Sessions open in Ghostty")
        XCTAssertEqual(SettingsSummary.terminal(name: "macOS Default (Terminal)"), "Sessions open in macOS Default (Terminal)")
    }

    func testTerminalChoiceNameUsesSystemOrMatchingApp() {
        let apps = ["com.example.terminal": "Example Terminal"]
        XCTAssertEqual(SettingsSummary.terminalName(choice: TerminalLauncher.systemChoice, systemName: "Terminal", apps: apps), "Terminal")
        XCTAssertEqual(SettingsSummary.terminalName(choice: "com.example.terminal", systemName: "Terminal", apps: apps), "Example Terminal")
        XCTAssertEqual(SettingsSummary.terminalName(choice: "missing", systemName: "Terminal", apps: apps), "macOS Default")
        XCTAssertEqual(SettingsSummary.terminalName(choice: TerminalLauncher.systemChoice, systemName: nil, apps: apps), "macOS Default")
    }

    func testEditorNamesChoiceOrReportsMissingEditor() {
        XCTAssertEqual(SettingsSummary.editor(name: "Zed"), "Folders open in Zed")
        XCTAssertEqual(SettingsSummary.editor(name: nil), "No supported editor found")
    }
}
