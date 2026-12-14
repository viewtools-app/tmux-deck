import XCTest
@testable import DeckCore

final class EditorLauncherTests: XCTestCase {
    let zed = Editor.zed, preview = Editor.zedPreview, code = Editor.vscode

    func testBundleIDsAndNames() {
        XCTAssertEqual(zed.bundleID, "dev.zed.Zed")
        XCTAssertEqual(preview.bundleID, "dev.zed.Zed-Preview")
        XCTAssertEqual(code.bundleID, "com.microsoft.VSCode")
        XCTAssertEqual([zed, preview, code].map(\.name), ["Zed", "Zed Preview", "VS Code"])
        XCTAssertEqual(Editor.allCases, [.zed, .zedPreview, .vscode])
    }

    func testLocalOpensFolderForEveryEditor() {
        for e in Editor.allCases {
            let url = EditorLauncher.url(editor: e, host: LocalHost.id, path: "/srv/My Project")
            XCTAssertEqual(url?.isFileURL, true)
            XCTAssertEqual(url?.path, "/srv/My Project")
        }
    }

    func testRemoteVSCodeUsesSSHRemote() {
        XCTAssertEqual(EditorLauncher.url(editor: code, host: "wslbox", path: "/srv/work dir")?.absoluteString,
                       "vscode://vscode-remote/ssh-remote+wslbox/srv/work%20dir")
    }

    func testRemoteZedAndPreviewUseZedSSHURL() {
        for e in [zed, preview] {
            XCTAssertEqual(EditorLauncher.url(editor: e, host: "wslbox", path: "/srv/work dir")?.absoluteString,
                           "zed://ssh/wslbox/srv/work%20dir")
        }
    }

    func testRemotePathSpecialCharactersAreEncoded() {
        XCTAssertEqual(EditorLauncher.url(editor: code, host: "devbox", path: "/srv/a#b?c%d\u{e9}")?.absoluteString,
                       "vscode://vscode-remote/ssh-remote+devbox/srv/a%23b%3Fc%25d%C3%A9")
        XCTAssertEqual(EditorLauncher.url(editor: zed, host: "devbox", path: "/srv/a#b?c%d\u{e9}")?.absoluteString,
                       "zed://ssh/devbox/srv/a%23b%3Fc%25d%C3%A9")
    }

    func testRemoteHostIsEncodedStrictly() {
        XCTAssertEqual(EditorLauncher.url(editor: code, host: "a+b/c", path: "/x")?.absoluteString,
                       "vscode://vscode-remote/ssh-remote+a%2Bb%2Fc/x")
        XCTAssertEqual(EditorLauncher.url(editor: zed, host: "a+b/c", path: "/x")?.absoluteString,
                       "zed://ssh/a%2Bb%2Fc/x")
    }

    func testRelativeOrEmptyPathIsRejected() {
        for e in Editor.allCases {
            XCTAssertNil(EditorLauncher.url(editor: e, host: "wslbox", path: ""))
            XCTAssertNil(EditorLauncher.url(editor: e, host: LocalHost.id, path: "work"))
        }
    }

    func testResolvePrefersChoiceWhenInstalled() {
        XCTAssertEqual(EditorLauncher.resolve(choice: "com.microsoft.VSCode", installed: [.zed, .vscode]), .vscode)
    }

    func testResolveFallsBackToFirstInstalledInOrder() {
        XCTAssertEqual(EditorLauncher.resolve(choice: nil, installed: [.vscode, .zedPreview]), .zedPreview)
        XCTAssertEqual(EditorLauncher.resolve(choice: "dev.zed.Zed", installed: [.vscode]), .vscode)
        XCTAssertEqual(EditorLauncher.resolve(choice: "garbage", installed: [.zed]), .zed)
    }

    func testResolveNilWhenNothingInstalled() {
        XCTAssertNil(EditorLauncher.resolve(choice: "dev.zed.Zed", installed: []))
    }

    func testMenuTitleAndHelp() {
        XCTAssertEqual(EditorLauncher.menuTitle(preview), "Open in Zed Preview")
        XCTAssertEqual(EditorLauncher.menuTitle(nil), "Open in Editor")
        XCTAssertTrue(EditorLauncher.disabledHelp(editor: nil)?.contains("Settings") == true)
        XCTAssertNil(EditorLauncher.disabledHelp(editor: zed))
    }

    func testFailureNotInstalled() {
        XCTAssertEqual(EditorLauncher.failureMessage(editor: code, host: "devbox", session: "api", error: .notInstalled),
                       "Failed to open api in VS Code on devbox: Visual Studio Code is not installed\nInstall it, then try again")
        XCTAssertEqual(EditorLauncher.failureMessage(editor: preview, host: "devbox", session: "api", error: .notInstalled),
                       "Failed to open api in Zed Preview on devbox: Zed Preview is not installed\nInstall it, then try again")
    }

    func testFailureRemoteHintVSCodeNamesExtension() {
        XCTAssertEqual(EditorLauncher.failureMessage(editor: code, host: "devbox", session: "api", error: .openFailed("boom")),
                       "Failed to open api in VS Code on devbox: boom\nCheck that the Remote-SSH extension is installed and that devbox is reachable with ssh devbox")
    }

    func testFailureRemoteHintZedNamesSSH() {
        XCTAssertEqual(EditorLauncher.failureMessage(editor: zed, host: "devbox", session: "api", error: .openFailed("LSOpen -10814")),
                       "Failed to open api in Zed on devbox: LSOpen -10814\nCheck that devbox is reachable with ssh devbox")
    }

    func testFailureNoFolderHasNoHint() {
        XCTAssertEqual(EditorLauncher.failureMessage(editor: zed, host: "devbox", session: "api", error: .openFailed("no known folder")),
                       "Failed to open api in Zed on devbox: no known folder")
    }

    func testFailureLocalHintNamesPathNotRemote() {
        XCTAssertEqual(EditorLauncher.failureMessage(editor: zed, host: LocalHost.id, session: "api", path: "/srv/x", error: .openFailed("boom")),
                       "Failed to open api in Zed on \(LocalHost.displayName(LocalHost.id)): boom\nCheck that /srv/x still exists.")
    }
}

final class CurrentPathTests: XCTestCase {
    func pane(_ w: Int, _ i: Int, active: Bool, _ path: String) -> Pane {
        Pane(id: "%\(w)\(i)", sessionID: "$1", window: w, index: i, active: active, dead: false,
             command: "zsh", path: path)
    }

    func session(_ panes: [Pane], windows: [Window] = []) -> Session {
        var s = Session(id: "$1", name: "s", attached: 0, activity: Date(), created: Date(), windows: 2, panes: panes)
        s.windowList = windows
        return s
    }

    func testActivePaneOfActiveWindow() {
        let s = session([pane(0, 0, active: true, "/a"), pane(1, 0, active: false, "/b"), pane(1, 1, active: true, "/c")],
                        windows: [Window(index: 0, name: "a", layout: "", active: false),
                                  Window(index: 1, name: "b", layout: "", active: true)])
        XCTAssertEqual(s.currentPath, "/c")
    }

    func testWithoutWindowListUsesFirstWindow() {
        let s = session([pane(0, 0, active: false, "/a"), pane(0, 1, active: true, "/b"), pane(1, 0, active: true, "/c")])
        XCTAssertEqual(s.currentPath, "/b")
    }

    func testNoPanes() {
        XCTAssertEqual(session([]).currentPath, "")
    }
}
