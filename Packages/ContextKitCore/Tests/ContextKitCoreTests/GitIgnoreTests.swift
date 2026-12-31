import XCTest
@testable import ContextKitCore

final class GitIgnoreTests: XCTestCase {
    func testNestedIgnoreAndNegation() {
        var stack = GitIgnoreStack()
        stack.push(base: "", contents: """
        *.log
        !keep.log
        """)
        stack.push(base: "nested", contents: """
        secret-local.txt
        """)
        XCTAssertTrue(stack.isIgnored(relativePath: "debug.log", isDirectory: false))
        XCTAssertFalse(stack.isIgnored(relativePath: "keep.log", isDirectory: false))
        XCTAssertTrue(stack.isIgnored(relativePath: "nested/secret-local.txt", isDirectory: false))
        XCTAssertFalse(stack.isIgnored(relativePath: "nested/keep.txt", isDirectory: false))
    }

    func testDirectoryOnlyRule() {
        var stack = GitIgnoreStack()
        stack.push(base: "", contents: "tmp/\n")
        XCTAssertTrue(stack.isIgnored(relativePath: "tmp", isDirectory: true))
        XCTAssertTrue(stack.isIgnored(relativePath: "tmp/file.txt", isDirectory: false))
    }
}
