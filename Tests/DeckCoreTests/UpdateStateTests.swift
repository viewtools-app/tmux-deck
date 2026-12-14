import XCTest
@testable import DeckCore

final class UpdateStateTests: XCTestCase {
    func body(_ tag: String) -> Data {
        Data(#"{"tag_name": "\#(tag)", "html_url": "https://github.com/o/r/releases/tag/\#(tag)", "draft": false, "prerelease": false}"#.utf8)
    }

    func testEvaluate() {
        if case .available(let r) = UpdateCheck.evaluate(status: 200, body: body("v1.1.0"), current: "1.0.0") {
            XCTAssertEqual(r.tagName, "v1.1.0")
        } else { XCTFail("expected available") }
        XCTAssertEqual(UpdateCheck.evaluate(status: 200, body: body("v1.0.0"), current: "1.0.0"), .upToDate)
        XCTAssertEqual(UpdateCheck.evaluate(status: 200, body: body("v0.9.9"), current: "1.0.0"), .upToDate)
        XCTAssertEqual(UpdateCheck.evaluate(status: 403, body: body("v1.1.0"), current: "1.0.0"), .failed)
        XCTAssertEqual(UpdateCheck.evaluate(status: 200, body: Data("nope".utf8), current: "1.0.0"), .failed)
    }

    func testStatusLine() {
        let r = UpdateCheck.evaluate(status: 200, body: body("v1.1.0"), current: "1.0.0")
        XCTAssertNil(UpdateCheck.statusLine(.idle, current: "1.0.0"))
        XCTAssertEqual(UpdateCheck.statusLine(.upToDate, current: "1.0.0"), "Up to date, version 1.0.0")
        XCTAssertEqual(UpdateCheck.statusLine(r, current: "1.0.0"), "Version 1.1.0 is available")
        XCTAssertEqual(UpdateCheck.statusLine(.failed, current: "1.0.0"), "Could not check")
    }

    func testDismissalIsPerVersion() {
        let r = UpdateCheck.evaluate(status: 200, body: body("v1.1.0"), current: "1.0.0")
        XCTAssertNotNil(UpdateCheck.indicatorRelease(r, dismissed: nil))
        XCTAssertNil(UpdateCheck.indicatorRelease(r, dismissed: "v1.1.0"))
        XCTAssertNil(UpdateCheck.indicatorRelease(r, dismissed: "1.1"))
        XCTAssertNotNil(UpdateCheck.indicatorRelease(r, dismissed: "v1.0.5"))
        XCTAssertNil(UpdateCheck.indicatorRelease(.upToDate, dismissed: nil))
        XCTAssertNil(UpdateCheck.indicatorRelease(.failed, dismissed: nil))
    }

    func testShouldRecordCheck() {
        for code in [200, 403, 404, 500, 503] { XCTAssertTrue(UpdateCheck.shouldRecordCheck(statusCode: code), "\(code)") }
        XCTAssertFalse(UpdateCheck.shouldRecordCheck(statusCode: nil))
    }

    func testSafeReleaseURL() {
        XCTAssertNotNil(UpdateCheck.safeReleaseURL("https://github.com/o/r/releases/tag/v1"))
        for bad in ["http://github.com/o/r", "https://evil.example/github.com", "https://github.com.evil.example/x",
                    "file:///etc/passwd", "javascript:alert(1)", "", "https://api.github.com/x"] {
            XCTAssertNil(UpdateCheck.safeReleaseURL(bad), bad)
        }
    }
}
