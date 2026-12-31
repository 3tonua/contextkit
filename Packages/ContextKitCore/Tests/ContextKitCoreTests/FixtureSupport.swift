import Foundation
@testable import ContextKitCore

enum FixtureSupport {
    static func makeTempRoot() throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("contextkit-tests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func write(_ text: String, to root: URL, path: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    static func write(_ data: Data, to root: URL, path: String) throws {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: url)
    }

    static func git(_ arguments: [String], in root: URL) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/git")
        process.currentDirectoryURL = root
        process.arguments = arguments
        process.environment = [
            "PATH": "/usr/bin:/bin:/usr/sbin:/sbin",
            "HOME": NSTemporaryDirectory(),
            "GIT_TERMINAL_PROMPT": "0",
            "GIT_AUTHOR_NAME": "ContextKit Test",
            "GIT_AUTHOR_EMAIL": "test@example.invalid",
            "GIT_COMMITTER_NAME": "ContextKit Test",
            "GIT_COMMITTER_EMAIL": "test@example.invalid",
            "GIT_CONFIG_NOSYSTEM": "1",
            "LC_ALL": "C",
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        process.waitUntilExit()
        if process.terminationStatus != 0 {
            throw NSError(domain: "git", code: Int(process.terminationStatus))
        }
    }

    /// Synthetic values used only in tests. They must never appear in an export.
    enum Secrets {
        static let aws = "AKIASYNTHETICKEY0001"
        static let github = "ghp_syntheticTestToken000000000000000000"
        static let openai = "sk-syntheticTestKey0000000001"
        static let urlPassword = "https://user:s3cret-value@example.invalid/path"
        static let assigned = "api_key = \"synthetic-assigned-secret\""
        static let deletedLine = "token = \"deleted-line-secret-value\""
        static let privateKey = """
        -----BEGIN PRIVATE KEY-----
        SYNTHETICKEYMATERIAL0001
        SYNTHETICKEYMATERIAL0002
        -----END PRIVATE KEY-----
        """
        static var all: [String] {
            [aws, github, openai, "s3cret-value", "synthetic-assigned-secret", "deleted-line-secret-value", "SYNTHETICKEYMATERIAL0001", "SYNTHETICKEYMATERIAL0002"]
        }
    }
}
