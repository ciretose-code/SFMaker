import XCTest
@testable import SF_Image_Maker

final class ReleaseVersionTests: XCTestCase {
    private func version(_ string: String) throws -> ReleaseVersion {
        try XCTUnwrap(ReleaseVersion(string: string), "could not parse \(string)")
    }

    func testParsing() throws {
        XCTAssertEqual(try version("v1.0.11").components, [1, 0, 11])
        XCTAssertEqual(try version("1.0.9").components, [1, 0, 9])
        XCTAssertEqual(try version("  v2.1\n").components, [2, 1])
        XCTAssertEqual(try version("v1.2.3-beta4").components, [1, 2, 3])
        XCTAssertEqual(try version("v1.0.11").displayString, "1.0.11")
    }

    func testJunkIsRejected() {
        for junk in ["", "   ", "v", "latest", "..."] {
            XCTAssertNil(ReleaseVersion(string: junk), "parsed \(junk)")
        }
    }

    func testComparisonIsNumericNotAlphabetical() throws {
        XCTAssertGreaterThan(try version("v1.0.11"), try version("1.0.9"))
        XCTAssertGreaterThan(try version("1.10"), try version("1.9.9"))
        XCTAssertGreaterThan(try version("2"), try version("1.99.99"))
        XCTAssertLessThan(try version("1.0"), try version("1.0.1"))
    }

    func testMissingComponentsCountAsZero() throws {
        XCTAssertFalse(try version("1.0") < version("1.0.0"))
        XCTAssertFalse(try version("1.0.0") < version("1.0"))
    }

    func testAppVersionAddsBuildToTwoPartVersion() {
        func components(_ short: String, _ build: String?) -> [Int]? {
            ReleaseVersion.appVersion(shortVersion: short, buildVersion: build)?.components
        }
        XCTAssertEqual(components("1.0", "13"), [1, 0, 13])
        XCTAssertEqual(components("1.2.3", "13"), [1, 2, 3])
        XCTAssertEqual(components("1.0", nil), [1, 0])
        XCTAssertEqual(components("1.0", "abc"), [1, 0])
        XCTAssertNil(components("junk", "13"))
    }
}
