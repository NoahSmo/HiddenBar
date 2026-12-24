import XCTest
@testable import HiddenBarCore

final class CoreTests: XCTestCase {
    func testNotchedScreenFillsRoomUpToNotch() {
        // Valeurs mesurées : écran 1800 pt, encoche jusqu'à 1010, item limité à 664 pt.
        let lengths = CollapseLayout.collapsedLengths(screenWidth: 1800, separatorMaxX: 1123, notchMaxX: 1010)
        XCTAssertEqual(lengths, [313, 213, 153, 113])
        XCTAssertLessThanOrEqual(lengths[0] + CollapseLayout.itemPadding, 664)
    }

    func testSeparatorAlreadyBehindNotch() {
        let lengths = CollapseLayout.collapsedLengths(screenWidth: 1800, separatorMaxX: 900, notchMaxX: 1010)
        XCTAssertEqual(lengths, [200, 100, 40, 40])
    }

    func testScreenWithoutNotchStaysUnderHalf() {
        for width: CGFloat in [1280, 1440, 1920, 2560, 3440] {
            let lengths = CollapseLayout.collapsedLengths(screenWidth: width, separatorMaxX: width - 300, notchMaxX: nil)
            XCTAssertEqual(lengths, lengths.sorted(by: >))
            XCTAssertTrue(lengths.allSatisfy { $0 > 0 && $0 + CollapseLayout.itemPadding < width / 2 })
        }
    }

    func testAllowListKeepsEverythingExceptHiddenApps() {
        XCTAssertEqual(AllowList.bundleIDs(running: ["b", "a", "me", "a"], hidden: ["b", "me"], own: "me"), ["a", "me"])
    }

    func testOnlyAppsEntirelyLeftOfSeparatorAreHidden() {
        let positions: [String: [CGFloat]] = ["left": [10, 90], "overflowed": [100], "right": [138], "both": [50, 150], "none": []]
        XCTAssertEqual(AllowList.apps(leftOf: 100, iconPositions: positions), ["left", "overflowed"])
    }

    func testVersionComparison() {
        XCTAssertTrue(Release.isVersion("1.10.0", newerThan: "1.9.0"))
        XCTAssertTrue(Release.isVersion("2.0", newerThan: "1.9.9"))
        XCTAssertFalse(Release.isVersion("1.2.0", newerThan: "1.2"))
        XCTAssertFalse(Release.isVersion("1.1.0", newerThan: "1.1.0"))
        XCTAssertFalse(Release.isVersion("1.0.9", newerThan: "1.1.0"))
    }

    func testReleaseParsing() {
        func parse(_ s: String) -> Release? { Release(json: Data(s.utf8)) }
        let ok = parse(#"{"tag_name":"v1.2.0","html_url":"https://github.com/NoahSmo/HiddenBar/releases/tag/v1.2.0"}"#)
        XCTAssertEqual(ok?.version, "1.2.0")
        XCTAssertNil(parse(#"{"tag_name":"v1.2.0","html_url":"https://example.com/x"}"#))
        XCTAssertNil(parse(#"{"tag_name":"v1.2.0","html_url":"http://github.com/x"}"#))
        XCTAssertNil(parse(#"{"message":"API rate limit exceeded"}"#))
        XCTAssertNil(parse("not json"))
    }
}
