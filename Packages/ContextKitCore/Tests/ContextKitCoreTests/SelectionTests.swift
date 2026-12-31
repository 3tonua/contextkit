import XCTest
@testable import ContextKitCore

final class SelectionTests: XCTestCase {
    func testTriStateAndToggle() {
        let tree = FileNode(
            name: "root",
            relativePath: "",
            isDirectory: true,
            children: [
                FileNode(name: "a.txt", relativePath: "a.txt", isDirectory: false),
                FileNode(name: "b.txt", relativePath: "b.txt", isDirectory: false),
            ]
        )
        XCTAssertEqual(SelectionMath.state(for: tree, selected: []), .off)
        XCTAssertEqual(SelectionMath.state(for: tree, selected: ["a.txt"]), .mixed)
        XCTAssertEqual(SelectionMath.state(for: tree, selected: ["a.txt", "b.txt"]), .on)
        let all = SelectionMath.toggling(node: tree, selected: [])
        XCTAssertEqual(all, ["a.txt", "b.txt"])
        let none = SelectionMath.toggling(node: tree, selected: all)
        XCTAssertTrue(none.isEmpty)
    }
}
