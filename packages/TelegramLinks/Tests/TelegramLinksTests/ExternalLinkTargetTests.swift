import XCTest
import TelegramLinks

final class ExternalLinkTargetTests: XCTestCase {
    func testSchemesAndEmailAddresses() throws {
        let cases = [
            ("example.org/path", "http://example.org/path"),
            ("https://example.org/path", "https://example.org/path"),
            ("ftp://example.org/file", "ftp://example.org/file"),
            ("chat://example.org/path", "chat://example.org/path"),
            ("elevenchars://example.org/path", "http://elevenchars://example.org/path"),
            ("alice@example.org", "mailto:alice@example.org"),
            ("mailto:alice@example.org", "mailto:alice@example.org"),
        ]
        for (input, expected) in cases {
            let target = try XCTUnwrap(ExternalLinkTarget(input, isEmail: { $0 == "alice@example.org" }))
            XCTAssertEqual(target.url.absoluteString, expected, input)
        }
        XCTAssertNil(ExternalLinkTarget("http://[invalid", isEmail: { _ in false }))
    }

    func testMultipleFragmentSeparatorsAreEscapedAfterTheFirst() throws {
        var checkedAddress: String?
        let target = try XCTUnwrap(ExternalLinkTarget("https://example.org/path#one#two#three", isEmail: {
            checkedAddress = $0
            return false
        }))
        XCTAssertEqual(checkedAddress, "https://example.org/path#one%23two%23three")
        XCTAssertEqual(target.url.fragment, "one%23two%23three")
        XCTAssertEqual(target.displayURL, "https://example.org/path#one#two#three")
    }

    func testConfirmationDisplaysDecodedTextWhenTheHostsMatch() throws {
        let target = try XCTUnwrap(ExternalLinkTarget("https://user%2Fname@example.org/path", isEmail: { _ in false }))
        XCTAssertEqual(target.unescapedHost, "example.org")
        XCTAssertEqual(target.url.host, "example.org")
        XCTAssertEqual(target.displayURL, "https://user/name@example.org/path")
    }

    func testInternationalizedDomainClassification() throws {
        for input in ["https://bücher.example", "https://xn--bcher-kva.example"] {
            let target = try XCTUnwrap(ExternalLinkTarget(input, isEmail: { _ in false }))
            XCTAssertEqual(target.idnASCIIHost, "xn--bcher-kva.example", input)
        }
        let target = try XCTUnwrap(ExternalLinkTarget("https://example.org", isEmail: { _ in false }))
        XCTAssertNil(target.idnASCIIHost)
    }

    func testWebPagesOpenUnchangedAndOtherSchemesAreNotWebPages() throws {
        for input in ["https://itunes.apple.com/us/app/example/id123", "HTTP://example.org", "example.org/path"] {
            let target = try XCTUnwrap(ExternalLinkTarget(input, isEmail: { _ in false }))
            XCTAssertTrue(target.isWebPage, input)
            XCTAssertEqual(target.openURL, target.url, input)
        }
        for input in ["chat://example.org/path", "ftp://example.org/file", "mailto:alice@example.org"] {
            let target = try XCTUnwrap(ExternalLinkTarget(input, isEmail: { _ in false }))
            XCTAssertFalse(target.isWebPage, input)
        }
    }
}
