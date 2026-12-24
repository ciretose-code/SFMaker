import XCTest

final class AppBundleTests: XCTestCase {
    /// Without these keys Gatekeeper rejects even a notarized build: "does not seem to be an app".
    func testInfoPlistIdentifiesAnApp() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundlePackageType") as? String, "APPL")
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleExecutable") as? String, "SF Image Maker")
    }
}
