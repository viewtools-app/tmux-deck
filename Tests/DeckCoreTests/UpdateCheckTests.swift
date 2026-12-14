import XCTest
@testable import DeckCore

final class UpdateCheckTests: XCTestCase {
    func release(tag: String, draft: Bool = false, prerelease: Bool = false) -> Data {
        Data("""
        {"id": 1, "tag_name": "\(tag)", "name": "Release", "html_url": "https://example.com/releases/\(tag)",
         "draft": \(draft), "prerelease": \(prerelease), "assets": []}
        """.utf8)
    }

    func testParsesPlainAndPrefixed() {
        XCTAssertEqual(AppVersion("1.2.3")?.components, [1, 2, 3, 0])
        XCTAssertEqual(AppVersion("v1.2.3"), AppVersion("1.2.3"))
        XCTAssertEqual(AppVersion("2")?.components, [2, 0, 0, 0])
    }

    func testMissingComponentsAreZero() {
        XCTAssertEqual(AppVersion("1.0"), AppVersion("1.0.0"))
        XCTAssertEqual(AppVersion("1.0.0.0"), AppVersion("1"))
    }

    func testComparesNumerically() {
        XCTAssertTrue(AppVersion("1.10.0")! > AppVersion("1.9.0")!)
        XCTAssertTrue(AppVersion("1.0.1")! > AppVersion("1.0")!)
        XCTAssertTrue(AppVersion("0.9.9")! < AppVersion("1.0.0")!)
    }

    func testGarbageIsNil() {
        for bad in ["", "v", "abc", "1.2.x", "1.2.3-beta", "1..2", "1.2.3.4.5", "1.-2", "۱.۲"] {
            XCTAssertNil(AppVersion(bad), bad)
        }
    }

    func testNewerStableReleaseIsReturned() {
        let r = UpdateCheck.availableUpdate(releaseJSON: release(tag: "v1.1.0"), current: "1.0.0")
        XCTAssertEqual(r?.tagName, "v1.1.0")
        XCTAssertEqual(r?.htmlURL, "https://example.com/releases/v1.1.0")
    }

    func testDraftAndPrereleaseAreIgnored() {
        XCTAssertNil(UpdateCheck.availableUpdate(releaseJSON: release(tag: "v2.0.0", draft: true), current: "1.0.0"))
        XCTAssertNil(UpdateCheck.availableUpdate(releaseJSON: release(tag: "v2.0.0", prerelease: true), current: "1.0.0"))
    }

    func testSameOrLowerVersionIsNil() {
        XCTAssertNil(UpdateCheck.availableUpdate(releaseJSON: release(tag: "v1.0.0"), current: "1.0"))
        XCTAssertNil(UpdateCheck.availableUpdate(releaseJSON: release(tag: "v0.9.0"), current: "1.0.0"))
    }

    func testBadInputIsNil() {
        XCTAssertNil(UpdateCheck.availableUpdate(releaseJSON: Data("not json".utf8), current: "1.0.0"))
        XCTAssertNil(UpdateCheck.availableUpdate(releaseJSON: Data("{}".utf8), current: "1.0.0"))
        XCTAssertNil(UpdateCheck.availableUpdate(releaseJSON: release(tag: "nightly"), current: "1.0.0"))
        XCTAssertNil(UpdateCheck.availableUpdate(releaseJSON: release(tag: "v2.0.0"), current: "dev"))
    }

    func testConstants() {
        XCTAssertEqual(UpdateCheck.apiURL, "https://api.github.com/repos/viewtools-app/tmux-deck/releases/latest")
        XCTAssertEqual(UpdateCheck.timeout, 10)
    }

    func testIsCheckDue() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertTrue(UpdateCheck.isCheckDue(lastCheck: nil, now: now))
        XCTAssertFalse(UpdateCheck.isCheckDue(lastCheck: now.addingTimeInterval(-3600), now: now))
        XCTAssertTrue(UpdateCheck.isCheckDue(lastCheck: now.addingTimeInterval(-24 * 3600), now: now))
        XCTAssertTrue(UpdateCheck.isCheckDue(lastCheck: now.addingTimeInterval(-90_000), now: now))
        XCTAssertTrue(UpdateCheck.isCheckDue(lastCheck: now.addingTimeInterval(60), now: now))
        XCTAssertTrue(UpdateCheck.isCheckDue(lastCheck: now.addingTimeInterval(-120), now: now, interval: 60))
    }
}
