import XCTest
@testable import ContextKitCore

final class PackRendererTests: XCTestCase {
    func testFenceGrowsForNestedBackticks() {
        let content = "before\n```\nnested\n```\nafter"
        let fenced = PackRenderer.fence(content, language: "swift")
        XCTAssertTrue(fenced.hasPrefix("````swift\n"))
        XCTAssertTrue(fenced.hasSuffix("\n````"))
        XCTAssertTrue(fenced.contains(content))
    }

    func testXMLEscapesSpecialCharacters() {
        let xml = PackRenderer.render(
            mode: .selectedFiles,
            format: .xml,
            task: "Use <tag> & \"quotes\"",
            continueFields: .empty,
            files: [("a&b.txt", "1 < 2")],
            changes: [],
            untracked: []
        )
        XCTAssertTrue(xml.contains("Use &lt;tag&gt; &amp; &quot;quotes&quot;"))
        XCTAssertTrue(xml.contains("1 &lt; 2"))
        XCTAssertTrue(xml.contains("path=\"a&amp;b.txt\""))
    }

    func testStableFileOrderInMarkdown() {
        let markdown = PackRenderer.render(
            mode: .selectedFiles,
            format: .markdown,
            task: "Review",
            continueFields: .empty,
            files: [("b.txt", "B"), ("a.txt", "A")],
            changes: [],
            untracked: []
        )
        let a = markdown.range(of: "### a.txt")!.lowerBound
        let b = markdown.range(of: "### b.txt")!.lowerBound
        XCTAssertLessThan(a, b)
    }
}
