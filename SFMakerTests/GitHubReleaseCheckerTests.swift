import XCTest
@testable import SF_Image_Maker

final class GitHubReleaseCheckerTests: XCTestCase {
    private static let page = "https://github.com/ciretose-code/SFMaker/releases/tag/v1.0.13"

    private struct StubFetcher: ReleaseFetching {
        var status = 200
        var tag = "v1.0.13"
        var page = GitHubReleaseCheckerTests.page

        func data(for request: URLRequest) async throws -> (Data, URLResponse) {
            let body = try JSONSerialization.data(withJSONObject: ["tag_name": tag, "html_url": page])
            let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            return (body, response)
        }
    }

    private func check(build: String = "12", _ fetcher: StubFetcher) async throws -> ReleaseCheckOutcome {
        let current = try XCTUnwrap(AppReleaseVersion(shortVersion: "1.0", buildVersion: build))
        return try await GitHubReleaseChecker(currentVersion: current, fetcher: fetcher).checkForUpdates()
    }

    private func assertCheck(
        _ fetcher: StubFetcher, throws expected: ReleaseCheckError,
        file: StaticString = #filePath, line: UInt = #line
    ) async {
        do {
            let outcome = try await check(fetcher)
            XCTFail("expected \(expected), got \(outcome)", file: file, line: line)
        } catch {
            XCTAssertEqual(error as? ReleaseCheckError, expected, file: file, line: line)
        }
    }

    func testNewerReleaseIsOffered() async throws {
        let outcome = try await check(StubFetcher())
        XCTAssertEqual(outcome, .updateAvailable(
            currentVersion: "1.0.12", latestVersion: "1.0.13", releasePage: URL(string: Self.page)!))
    }

    func testSameOrOlderReleaseIsUpToDate() async throws {
        for build in ["13", "14"] {
            let outcome = try await check(build: build, StubFetcher())
            XCTAssertEqual(outcome, .upToDate(currentVersion: "1.0.\(build)"))
        }
    }

    func testErrors() async {
        await assertCheck(StubFetcher(status: 404), throws: .noPublishedRelease)
        await assertCheck(StubFetcher(status: 500), throws: .httpStatus(500))
        await assertCheck(StubFetcher(tag: "latest"), throws: .invalidReleaseVersion("latest"))
        await assertCheck(StubFetcher(page: "file:///Applications/Calculator.app"), throws: .untrustedReleaseURL)
    }

    func testAllowedReleaseURLs() throws {
        for allowed in [Self.page, "HTTPS://GitHub.com/x"] {
            XCTAssertTrue(GitHubReleaseChecker.isAllowedReleaseURL(try XCTUnwrap(URL(string: allowed))), allowed)
        }
        for rejected in [
            "http://github.com/x",
            "file:///Applications/Calculator.app",
            "https://github.com.evil.example/x",
            "https://evil.example/github.com",
            "https://user@github.com/x",
            "https://user:pass@github.com/x",
            "https://github.com@evil.example/x",
        ] {
            XCTAssertFalse(GitHubReleaseChecker.isAllowedReleaseURL(try XCTUnwrap(URL(string: rejected))), rejected)
        }
    }
}
