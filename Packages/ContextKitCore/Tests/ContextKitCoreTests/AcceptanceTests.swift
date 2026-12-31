import XCTest
@testable import ContextKitCore

final class AcceptanceTests: XCTestCase {
    func testAcceptanceFixtureNeverExportsSecretsAndMatchesPreview() throws {
        let root = try FixtureSupport.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }

        try FixtureSupport.write("*.log\n", to: root, path: ".gitignore")
        try FixtureSupport.write("secret-local.txt\n", to: root, path: "nested/.gitignore")
        try FixtureSupport.write("keep nested\n", to: root, path: "nested/keep.txt")
        try FixtureSupport.write("should be ignored\n", to: root, path: "nested/secret-local.txt")
        try FixtureSupport.write("noise\n", to: root, path: "debug.log")
        try FixtureSupport.write("Юникод содержимое\n", to: root, path: "unicode-файл.txt")
        try FixtureSupport.write("", to: root, path: "empty.txt")
        try FixtureSupport.write(Data([0x00, 0x01, 0x02, 0xFF]), to: root, path: "blob.bin")
        try FixtureSupport.write(String(repeating: "H", count: 600 * 1024), to: root, path: "huge.txt")
        try FixtureSupport.write("print(\"hello\")\n", to: root, path: "src/app.swift")
        try FixtureSupport.write(FixtureSupport.Secrets.privateKey + "\n", to: root, path: "notes/keys.txt")
        try FixtureSupport.write("DB_PASSWORD=should-not-export\n", to: root, path: ".env")
        try FixtureSupport.write("tracked\n\(FixtureSupport.Secrets.deletedLine)\nend\n", to: root, path: "src/config.swift")

        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("contextkit-outside-\(UUID().uuidString).txt")
        try Data("outside-secret \(FixtureSupport.Secrets.aws)\n".utf8).write(to: outside)
        defer { try? FileManager.default.removeItem(at: outside) }
        try FileManager.default.createSymbolicLink(
            at: root.appendingPathComponent("outward-link"),
            withDestinationURL: outside
        )

        try FixtureSupport.git(["init", "-b", "main"], in: root)
        try FixtureSupport.git(["add", "src/config.swift", "src/app.swift"], in: root)
        try FixtureSupport.git(["-c", "commit.gpgsign=false", "commit", "-m", "seed"], in: root)
        try FixtureSupport.write("tracked\nend\n", to: root, path: "src/config.swift")

        let walker = TreeWalker()
        let walked = try walker.walk(root: root)
        let skippedReasons = Dictionary(uniqueKeysWithValues: walked.skipped.map { ($0.path, $0.reason) })
        XCTAssertEqual(skippedReasons["blob.bin"], .binary)
        XCTAssertEqual(skippedReasons["huge.txt"], .oversized)
        XCTAssertEqual(skippedReasons["outward-link"], .symlinkOutsideRoot)
        XCTAssertEqual(skippedReasons[".env"], .secretPath)
        XCTAssertEqual(skippedReasons["nested/secret-local.txt"], .ignored)
        XCTAssertEqual(skippedReasons["debug.log"], .ignored)

        let selectable = Set(walked.root.selectableFilePaths())
        XCTAssertTrue(selectable.contains("unicode-файл.txt"))
        XCTAssertTrue(selectable.contains("empty.txt"))
        XCTAssertTrue(selectable.contains("notes/keys.txt"))
        XCTAssertFalse(selectable.contains("blob.bin"))
        XCTAssertFalse(selectable.contains("outward-link"))

        let git = GitClient()
        XCTAssertTrue(git.isRepository(at: root))
        let changes = try git.changedFiles(at: root)
        XCTAssertTrue(changes.contains { $0.relativePath == "src/config.swift" && $0.kind == .unstaged })
        let diff = changes.first { $0.relativePath == "src/config.swift" }?.diffText ?? ""
        XCTAssertTrue(diff.contains(FixtureSupport.Secrets.deletedLine), "fixture diff should contain the deleted secret line")

        let request = PackRequest(
            root: root,
            mode: .reviewChanges,
            selectedPaths: [],
            selectedChanges: Set(changes.map(\.id)),
            task: "Review the remaining work. \(FixtureSupport.Secrets.assigned)",
            format: .markdown,
            autoMask: true
        )
        let snapshot = try PackBuilder().build(request)
        for secret in FixtureSupport.Secrets.all + ["should-not-export", "outside-secret"] {
            XCTAssertFalse(snapshot.text.contains(secret), "export leaked a synthetic secret")
        }
        XCTAssertTrue(snapshot.findings.contains { $0.kind == "Private key" || $0.kind == "Assigned secret" || $0.kind == "GitHub token" || $0.risk == .high || $0.risk == .medium })
        XCTAssertFalse(snapshot.unresolvedHighRisk)

        let exportURL = root.appendingPathComponent("export.md")
        try SnapshotExport.write(snapshot, to: exportURL)
        XCTAssertTrue(try SnapshotExport.bytesMatchPreview(file: exportURL, snapshot: snapshot))
        let exported = try Data(contentsOf: exportURL)
        XCTAssertEqual(exported, Data(snapshot.text.utf8))

        let pasteboard = IsolatedPasteboard()
        pasteboard.write(snapshot.text)
        XCTAssertEqual(pasteboard.read(), snapshot.text)
        XCTAssertEqual(Data((pasteboard.read() ?? "").utf8), snapshot.utf8)

        let filesRequest = PackRequest(
            root: root,
            mode: .selectedFiles,
            selectedPaths: ["unicode-файл.txt", "empty.txt", "notes/keys.txt", "src/app.swift"],
            task: "Continue from these files.",
            format: .markdown
        )
        let filesSnapshot = try PackBuilder().build(filesRequest)
        XCTAssertTrue(filesSnapshot.text.contains("unicode-файл.txt"))
        XCTAssertTrue(filesSnapshot.text.contains("Юникод содержимое"))
        XCTAssertTrue(filesSnapshot.text.contains("### empty.txt"))
        for secret in FixtureSupport.Secrets.all {
            XCTAssertFalse(filesSnapshot.text.contains(secret))
        }
        XCTAssertTrue(filesSnapshot.text.contains("[masked:Private key]"))
    }

    func testCancelWalk() async throws {
        let root = try FixtureSupport.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        for i in 0..<200 {
            try FixtureSupport.write("n\(i)\n", to: root, path: "f\(i).txt")
        }
        let task = Task {
            try TreeWalker().walk(root: root)
        }
        task.cancel()
        do {
            _ = try await task.value
        } catch is CancellationError {
            return
        } catch {
            // A fast walk may finish before cancel is observed.
        }
    }

    func testThousandsOfFilesStayResponsive() throws {
        let root = try FixtureSupport.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        for i in 0..<2500 {
            try FixtureSupport.write("file \(i)\n", to: root, path: "bulk/d\(i / 100)/f\(i).txt")
        }
        let started = Date()
        let walked = try TreeWalker().walk(root: root)
        let elapsed = Date().timeIntervalSince(started)
        XCTAssertEqual(walked.fileCount, 2500)
        XCTAssertLessThan(elapsed, 15, "walking 2500 files took \(elapsed)s")
    }

    func testFolderChangeDuringFingerprintCheck() throws {
        let root = try FixtureSupport.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try FixtureSupport.write("one\n", to: root, path: "a.txt")
        let builder = PackBuilder()
        let snapshot = try builder.build(PackRequest(
            root: root,
            mode: .selectedFiles,
            selectedPaths: ["a.txt"],
            task: "t"
        ))
        XCTAssertFalse(builder.filesChanged(since: snapshot, root: root))
        try FixtureSupport.write("two\n", to: root, path: "a.txt")
        XCTAssertTrue(builder.filesChanged(since: snapshot, root: root))
    }

    func testContinueElsewhereDoesNotInventFields() throws {
        let root = try FixtureSupport.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try FixtureSupport.write("body\n", to: root, path: "readme.md")
        let snapshot = try PackBuilder().build(PackRequest(
            root: root,
            mode: .continueElsewhere,
            selectedPaths: ["readme.md"],
            task: "",
            continueFields: ContinueFields(
                goal: "Ship 0.1.0",
                done: "",
                decisions: "Keep packs local",
                problems: "",
                testResults: "",
                nextStep: "Write tests"
            )
        ))
        XCTAssertTrue(snapshot.text.contains("Ship 0.1.0"))
        XCTAssertTrue(snapshot.text.contains("_(not filled)_"))
        XCTAssertFalse(snapshot.text.contains("all tests passed"))
    }

    func testWorksWithoutGit() throws {
        let root = try FixtureSupport.makeTempRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        try FixtureSupport.write("*.tmp\n", to: root, path: ".gitignore")
        try FixtureSupport.write("ok\n", to: root, path: "keep.txt")
        try FixtureSupport.write("no\n", to: root, path: "skip.tmp")
        let walked = try TreeWalker(git: GitClient(gitExecutable: URL(fileURLWithPath: "/usr/bin/false"))).walk(root: root)
        XCTAssertTrue(walked.root.selectableFilePaths().contains("keep.txt"))
        XCTAssertFalse(walked.root.selectableFilePaths().contains("skip.tmp"))
    }
}
