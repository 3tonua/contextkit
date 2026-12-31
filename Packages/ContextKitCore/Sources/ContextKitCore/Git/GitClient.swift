import Foundation

public struct GitClient: Sendable {
    public var gitExecutable: URL
    public var timeout: TimeInterval

    public init(gitExecutable: URL = URL(fileURLWithPath: "/usr/bin/git"), timeout: TimeInterval = 20) {
        self.gitExecutable = gitExecutable
        self.timeout = timeout
    }

    public var isAvailable: Bool {
        FileManager.default.isExecutableFile(atPath: gitExecutable.path)
    }

    public func isRepository(at root: URL) -> Bool {
        guard isAvailable else { return false }
        let result = try? run(["rev-parse", "--is-inside-work-tree"], in: root)
        return result?.trimmingCharacters(in: .whitespacesAndNewlines) == "true"
    }

    public func ignoredPaths(at root: URL) -> Set<String> {
        guard isRepository(at: root) else { return [] }
        // Files Git would skip. Combined with a filesystem walk this stays inside `root`.
        guard let listed = try? run(
            ["ls-files", "-z", "-o", "-i", "--exclude-standard", "--directory"],
            in: root
        ) else { return [] }
        return Set(listed.split(separator: "\0").map(String.init).filter { !$0.isEmpty })
    }

    public func changedFiles(at root: URL) throws -> [GitChange] {
        guard isRepository(at: root) else { return [] }
        let porcelain = try run(["status", "--porcelain=v1", "-z", "-uall"], in: root)
        var changes: [GitChange] = []
        let records = porcelain.split(separator: "\0", omittingEmptySubsequences: true).map(String.init)
        var index = 0
        while index < records.count {
            let record = records[index]
            guard record.count >= 3 else { index += 1; continue }
            let x = record[record.startIndex]
            let y = record[record.index(after: record.startIndex)]
            var path = String(record.dropFirst(3))
            if x == "R" || x == "C" || y == "R" || y == "C" {
                index += 1
                if index < records.count { path = records[index] }
            }
            if x == "?" && y == "?" {
                changes.append(GitChange(relativePath: path, kind: .untracked, diffText: nil))
            } else {
                if x != " " && x != "?" {
                    let diff = try? diff(at: root, path: path, staged: true)
                    changes.append(GitChange(relativePath: path, kind: .staged, diffText: diff))
                }
                if y != " " && y != "?" {
                    let diff = try? diff(at: root, path: path, staged: false)
                    changes.append(GitChange(relativePath: path, kind: .unstaged, diffText: diff))
                }
            }
            index += 1
        }
        return changes.sorted {
            if $0.relativePath != $1.relativePath { return $0.relativePath < $1.relativePath }
            return $0.kind.rawValue < $1.kind.rawValue
        }
    }

    public func diff(at root: URL, path: String, staged: Bool) throws -> String {
        var args = ["diff", "--no-ext-diff", "--no-textconv", "--no-color"]
        if staged { args.append("--cached") }
        args.append(contentsOf: ["--", path])
        return try run(args, in: root)
    }

    public func untrackedPreview(at root: URL, path: String, maxBytes: Int) throws -> String {
        let url = root.appendingPathComponent(path)
        let data = try Data(contentsOf: url, options: [.mappedIfSafe])
        if data.count > maxBytes {
            return "(untracked file exceeds the file size limit)"
        }
        if BinaryCheck.isBinary(data) {
            return "(untracked binary file)"
        }
        return String(decoding: data, as: UTF8.self)
    }

    @discardableResult
    public func run(_ arguments: [String], in root: URL) throws -> String {
        let process = Process()
        process.executableURL = gitExecutable
        process.currentDirectoryURL = root
        process.arguments = [
            "-c", "core.hooksPath=/dev/null",
            "-c", "core.fsmonitor=false",
            "-c", "diff.external=",
            "--no-optional-locks",
        ] + arguments
        var environment = ProcessInfo.processInfo.environment
        environment["GIT_TERMINAL_PROMPT"] = "0"
        environment["GIT_OPTIONAL_LOCKS"] = "0"
        environment["GIT_CONFIG_NOSYSTEM"] = "1"
        environment["LC_ALL"] = "C"
        process.environment = environment

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        process.standardInput = FileHandle.nullDevice

        try process.run()
        let deadline = Date().addingTimeInterval(timeout)
        while process.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if process.isRunning {
            process.terminate()
            throw GitError.timedOut
        }
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        if process.terminationStatus != 0 {
            throw GitError.failed(status: process.terminationStatus)
        }
        return String(decoding: data, as: UTF8.self)
    }
}

public enum GitError: Error, Sendable {
    case timedOut
    case failed(status: Int32)
}

public enum BinaryCheck {
    public static func isBinary(_ data: Data) -> Bool {
        if data.isEmpty { return false }
        let sample = data.prefix(8192)
        if sample.contains(0) { return true }
        return false
    }

    public static let binaryExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "webp", "icns", "ico", "pdf", "zip", "gz", "tgz",
        "bz2", "xz", "7z", "rar", "dmg", "pkg", "woff", "woff2", "ttf", "otf",
        "mp3", "mp4", "mov", "wav", "aiff", "exe", "dll", "so", "dylib", "o",
        "a", "class", "jar", "wasm", "bin", "sqlite", "db",
    ]

    public static func hasBinaryExtension(_ name: String) -> Bool {
        let ext = (name as NSString).pathExtension.lowercased()
        return binaryExtensions.contains(ext)
    }
}
