import Foundation

enum DemoProject {
    static func make() throws -> URL {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("contextkit-demo-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try write("""
        # Sample Notes

        Fictional project used only in ContextKit Demo.
        """, to: root, path: "README.md")
        try write("""
        enum Greeter {
            static func hello() -> String { "Hello from Demo" }
        }
        """, to: root, path: "Sources/Greeter.swift")
        try write("Keep this note in the pack.\n", to: root, path: "docs/handoff.md")
        try write("*.log\n", to: root, path: ".gitignore")
        try write("debug noise\n", to: root, path: "debug.log")
        try write("", to: root, path: "empty.txt")
        try write("TOKEN=demo-not-a-real-secret\n", to: root, path: ".env")
        return root
    }

    private static func write(_ text: String, to root: URL, path: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }
}
