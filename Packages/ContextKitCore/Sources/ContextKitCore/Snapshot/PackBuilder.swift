import Foundation

public struct PackBuilder: Sendable {
    public var fileSystem: FileSystemClient
    public var git: GitClient
    public var clock: @Sendable () -> Date

    public init(
        fileSystem: FileSystemClient = LiveFileSystem(),
        git: GitClient = GitClient(),
        clock: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.fileSystem = fileSystem
        self.git = git
        self.clock = clock
    }

    public func build(_ request: PackRequest) throws -> PackSnapshot {
        try Task.checkCancellation()
        let root = fileSystem.canonicalURL(request.root)
        guard PathGuard.isInsideRoot(candidate: root, root: root, fileSystem: fileSystem) else {
            throw PackError.rootUnavailable
        }

        var files: [(path: String, content: String)] = []
        var fingerprints: [FileFingerprint] = []
        var items: [PackItem] = []
        var skipped: [(path: String, reason: SkipReason)] = []
        var selectedChanges: [GitChange] = []
        var untracked: [(path: String, content: String)] = []

        let walker = TreeWalker(fileSystem: fileSystem, git: git, limits: request.limits)
        let walked = try walker.walk(root: root)
        skipped.append(contentsOf: walked.skipped)

        let sortedPaths = request.selectedPaths.sorted()
        if request.mode != .reviewChanges {
            for path in sortedPaths {
                try Task.checkCancellation()
                try appendFile(
                    path: path,
                    root: root,
                    limits: request.limits,
                    files: &files,
                    fingerprints: &fingerprints,
                    items: &items,
                    skipped: &skipped
                )
            }
        }

        if request.mode == .reviewChanges {
            let changes = (try? git.changedFiles(at: root)) ?? []
            let wanted = request.selectedChanges
            for change in changes where wanted.contains(change.id) || wanted.contains(change.relativePath) {
                try Task.checkCancellation()
                if change.kind == .untracked {
                    if request.includeUntracked {
                        try appendUntracked(
                            path: change.relativePath,
                            root: root,
                            limits: request.limits,
                            untracked: &untracked,
                            fingerprints: &fingerprints,
                            items: &items,
                            skipped: &skipped
                        )
                    }
                } else {
                    var copy = change
                    if copy.diffText == nil {
                        copy.diffText = try? git.diff(at: root, path: change.relativePath, staged: change.kind == .staged)
                    }
                    selectedChanges.append(copy)
                    let bytes = (copy.diffText ?? "").utf8.count
                    items.append(PackItem(relativePath: change.relativePath, role: change.kind.rawValue, byteCount: bytes))
                }
            }
            selectedChanges.sort {
                if $0.relativePath != $1.relativePath { return $0.relativePath < $1.relativePath }
                return $0.kind.rawValue < $1.kind.rawValue
            }
        }

        var rendered = PackRenderer.render(
            mode: request.mode,
            format: request.format,
            task: request.task,
            continueFields: request.continueFields,
            files: files,
            changes: selectedChanges,
            untracked: untracked
        )

        // Scan the entire final text: files, diffs (including deleted lines), task, paths, metadata.
        let scan = SecretDetector.scanAndMask(rendered, autoMask: request.autoMask)
        rendered = scan.text
        var findings = scan.findings
        if SecretDetector.containsHighRiskSecret(rendered) {
            findings = findings.map { finding in
                var copy = finding
                if copy.risk == .high { copy.masked = false }
                return copy
            }
            if findings.isEmpty {
                findings.append(SecretFinding(kind: "High risk secret", risk: .high, location: "pack", line: 1, masked: false))
            }
        }

        return PackSnapshot(
            text: rendered,
            format: request.format,
            mode: request.mode,
            items: items,
            skipped: skipped,
            findings: findings,
            fingerprints: fingerprints,
            budget: request.budget,
            limits: request.limits,
            builtAt: clock()
        )
    }

    public func filesChanged(since snapshot: PackSnapshot, root: URL) -> Bool {
        let canonical = fileSystem.canonicalURL(root)
        for fingerprint in snapshot.fingerprints {
            let url = canonical.appendingPathComponent(fingerprint.relativePath)
            guard PathGuard.isInsideRoot(candidate: url, root: canonical, fileSystem: fileSystem),
                  let attrs = try? fileSystem.attributes(at: url),
                  let data = try? fileSystem.readData(at: url, maxBytes: attrs.size + 1)
            else { return true }
            if data.count != fingerprint.byteCount { return true }
            if Hashing.sha256Hex(data) != fingerprint.sha256 { return true }
        }
        return false
    }

    private func appendFile(
        path: String,
        root: URL,
        limits: PackLimits,
        files: inout [(path: String, content: String)],
        fingerprints: inout [FileFingerprint],
        items: inout [PackItem],
        skipped: inout [(path: String, reason: SkipReason)]
    ) throws {
        let url = root.appendingPathComponent(path)
        if SecretPathRules.isSecretPath(name: url.lastPathComponent, relativePath: path) {
            skipped.append((path, .secretPath))
            return
        }
        guard PathGuard.isInsideRoot(candidate: url, root: root, fileSystem: fileSystem) else {
            skipped.append((path, .symlinkOutsideRoot))
            return
        }
        if fileSystem.isSymbolicLink(at: url) {
            let dest = (try? fileSystem.destinationOfSymbolicLink(at: url)) ?? url
            if !PathGuard.isInsideRoot(candidate: dest, root: root, fileSystem: fileSystem) {
                skipped.append((path, .symlinkOutsideRoot))
                return
            }
        }
        let attrs = try fileSystem.attributes(at: url)
        if attrs.size > limits.maxFileBytes {
            skipped.append((path, .oversized))
            return
        }
        let data = try fileSystem.readData(at: url, maxBytes: limits.maxFileBytes + 1)
        if data.count > limits.maxFileBytes {
            skipped.append((path, .oversized))
            return
        }
        if BinaryCheck.isBinary(data) || BinaryCheck.hasBinaryExtension(url.lastPathComponent) {
            skipped.append((path, .binary))
            return
        }
        let content = String(decoding: data, as: UTF8.self)
        files.append((path, content))
        fingerprints.append(FileFingerprint(
            relativePath: path,
            byteCount: data.count,
            modifiedAt: attrs.modifiedAt.timeIntervalSince1970,
            sha256: Hashing.sha256Hex(data)
        ))
        items.append(PackItem(relativePath: path, role: "file", byteCount: data.count))
    }

    private func appendUntracked(
        path: String,
        root: URL,
        limits: PackLimits,
        untracked: inout [(path: String, content: String)],
        fingerprints: inout [FileFingerprint],
        items: inout [PackItem],
        skipped: inout [(path: String, reason: SkipReason)]
    ) throws {
        var files: [(path: String, content: String)] = []
        try appendFile(
            path: path,
            root: root,
            limits: limits,
            files: &files,
            fingerprints: &fingerprints,
            items: &items,
            skipped: &skipped
        )
        if let file = files.first {
            untracked.append(file)
            if let index = items.lastIndex(where: { $0.relativePath == path && $0.role == "file" }) {
                items[index] = PackItem(relativePath: path, role: "untracked", byteCount: file.content.utf8.count)
            }
        }
    }
}

public enum PackError: Error, Sendable {
    case rootUnavailable
}

public enum SnapshotExport {
    /// Writes the exact reviewed snapshot bytes. The file must match the preview.
    public static func write(_ snapshot: PackSnapshot, to url: URL) throws {
        try snapshot.utf8.write(to: url, options: .atomic)
    }

    public static func bytesMatchPreview(file url: URL, snapshot: PackSnapshot) throws -> Bool {
        let data = try Data(contentsOf: url)
        return data == snapshot.utf8 && data == Data(snapshot.text.utf8)
    }
}
