import Foundation

public struct TreeWalkResult: Sendable {
    public var root: FileNode
    public var skipped: [(path: String, reason: SkipReason)]
    public var fileCount: Int
    public var usedGitIgnore: Bool

    public init(root: FileNode, skipped: [(path: String, reason: SkipReason)], fileCount: Int, usedGitIgnore: Bool) {
        self.root = root
        self.skipped = skipped
        self.fileCount = fileCount
        self.usedGitIgnore = usedGitIgnore
    }
}

public struct TreeWalker: Sendable {
    public var fileSystem: FileSystemClient
    public var git: GitClient
    public var limits: PackLimits

    public init(
        fileSystem: FileSystemClient = LiveFileSystem(),
        git: GitClient = GitClient(),
        limits: PackLimits = .default
    ) {
        self.fileSystem = fileSystem
        self.git = git
        self.limits = limits
    }

    public func walk(root: URL, changedPaths: Set<String> = []) throws -> TreeWalkResult {
        try Task.checkCancellation()
        let canonicalRoot = fileSystem.canonicalURL(root)
        var skipped: [(path: String, reason: SkipReason)] = []
        var fileCount = 0
        let gitIgnore = loadGitIgnore(root: canonicalRoot)
        let gitIgnored = git.isRepository(at: canonicalRoot) ? git.ignoredPaths(at: canonicalRoot) : []
        let usedGit = git.isRepository(at: canonicalRoot)

        let node = try walkDirectory(
            url: canonicalRoot,
            root: canonicalRoot,
            relativePath: "",
            gitIgnore: gitIgnore,
            gitIgnored: gitIgnored,
            changedPaths: changedPaths,
            skipped: &skipped,
            fileCount: &fileCount
        )
        return TreeWalkResult(root: node, skipped: skipped, fileCount: fileCount, usedGitIgnore: usedGit || gitIgnore != nil)
    }

    private func loadGitIgnore(root: URL) -> GitIgnoreStack? {
        var stack = GitIgnoreStack()
        let url = root.appendingPathComponent(".gitignore")
        guard fileSystem.fileExists(at: url),
              let data = try? fileSystem.readData(at: url, maxBytes: 256 * 1024),
              let text = String(data: data, encoding: .utf8)
        else { return stack }
        stack.push(base: "", contents: text)
        return stack
    }

    private func walkDirectory(
        url: URL,
        root: URL,
        relativePath: String,
        gitIgnore: GitIgnoreStack?,
        gitIgnored: Set<String>,
        changedPaths: Set<String>,
        skipped: inout [(path: String, reason: SkipReason)],
        fileCount: inout Int
    ) throws -> FileNode {
        try Task.checkCancellation()
        var stack = gitIgnore ?? GitIgnoreStack()
        if !relativePath.isEmpty {
            let ignoreURL = url.appendingPathComponent(".gitignore")
            if fileSystem.fileExists(at: ignoreURL),
               PathGuard.isInsideRoot(candidate: ignoreURL, root: root, fileSystem: fileSystem),
               let data = try? fileSystem.readData(at: ignoreURL, maxBytes: 256 * 1024),
               let text = String(data: data, encoding: .utf8)
            {
                stack.push(base: relativePath, contents: text)
            }
        }

        let childrenURLs = (try? fileSystem.contentsOfDirectory(at: url)) ?? []
        let sorted = childrenURLs.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        var children: [FileNode] = []

        for child in sorted {
            try Task.checkCancellation()
            let name = child.lastPathComponent
            let childRelative = relativePath.isEmpty ? name : relativePath + "/" + name
            let isLink = fileSystem.isSymbolicLink(at: child)

            if isLink {
                let destination = (try? fileSystem.destinationOfSymbolicLink(at: child)) ?? child
                if !PathGuard.isInsideRoot(candidate: destination, root: root, fileSystem: fileSystem) {
                    skipped.append((childRelative, .symlinkOutsideRoot))
                    children.append(FileNode(
                        name: name,
                        relativePath: childRelative,
                        isDirectory: false,
                        skipReason: .symlinkOutsideRoot
                    ))
                    continue
                }
            }

            if !PathGuard.isInsideRoot(candidate: child, root: root, fileSystem: fileSystem) {
                skipped.append((childRelative, .symlinkOutsideRoot))
                children.append(FileNode(
                    name: name,
                    relativePath: childRelative,
                    isDirectory: false,
                    skipReason: .symlinkOutsideRoot
                ))
                continue
            }

            let attrs: FileAttributes
            do {
                attrs = try fileSystem.attributes(at: child)
            } catch {
                skipped.append((childRelative, .unreadable))
                children.append(FileNode(name: name, relativePath: childRelative, isDirectory: false, skipReason: .unreadable))
                continue
            }

            if let reason = DefaultExclusions.skipReason(
                name: name,
                relativePath: childRelative,
                isDirectory: attrs.isDirectory && !isLink,
                customExclusions: limits.customExclusions
            ) {
                skipped.append((childRelative, reason))
                children.append(FileNode(
                    name: name,
                    relativePath: childRelative,
                    isDirectory: attrs.isDirectory,
                    skipReason: reason
                ))
                continue
            }

            let ignoredByGitList = gitIgnored.contains(childRelative) || gitIgnored.contains(childRelative + "/")
            let ignoredByParser = stack.isIgnored(relativePath: childRelative, isDirectory: attrs.isDirectory)
            if ignoredByGitList || ignoredByParser {
                skipped.append((childRelative, .ignored))
                children.append(FileNode(
                    name: name,
                    relativePath: childRelative,
                    isDirectory: attrs.isDirectory,
                    skipReason: .ignored
                ))
                continue
            }

            if attrs.isDirectory && !attrs.isRegularFile {
                let dir = try walkDirectory(
                    url: child,
                    root: root,
                    relativePath: childRelative,
                    gitIgnore: stack,
                    gitIgnored: gitIgnored,
                    changedPaths: changedPaths,
                    skipped: &skipped,
                    fileCount: &fileCount
                )
                children.append(dir)
                continue
            }

            fileCount += 1
            if BinaryCheck.hasBinaryExtension(name) {
                skipped.append((childRelative, .binary))
                children.append(FileNode(
                    name: name, relativePath: childRelative, isDirectory: false,
                    skipReason: .binary, byteCount: attrs.size, isChanged: changedPaths.contains(childRelative)
                ))
                continue
            }
            if attrs.size > limits.maxFileBytes {
                skipped.append((childRelative, .oversized))
                children.append(FileNode(
                    name: name, relativePath: childRelative, isDirectory: false,
                    skipReason: .oversized, byteCount: attrs.size, isChanged: changedPaths.contains(childRelative)
                ))
                continue
            }

            if let sample = try? fileSystem.readData(at: child, maxBytes: min(attrs.size, 8192)), BinaryCheck.isBinary(sample) {
                skipped.append((childRelative, .binary))
                children.append(FileNode(
                    name: name, relativePath: childRelative, isDirectory: false,
                    skipReason: .binary, byteCount: attrs.size, isChanged: changedPaths.contains(childRelative)
                ))
                continue
            }

            children.append(FileNode(
                name: name,
                relativePath: childRelative,
                isDirectory: false,
                byteCount: attrs.size,
                isChanged: changedPaths.contains(childRelative)
            ))
        }

        let displayName = relativePath.isEmpty ? url.lastPathComponent : url.lastPathComponent
        return FileNode(
            name: displayName,
            relativePath: relativePath,
            isDirectory: true,
            children: children,
            isChanged: children.contains(where: \.isChanged)
        )
    }
}

extension FileNode {
    public func flattenedFiles() -> [FileNode] {
        if !isDirectory { return [self] }
        return children.flatMap { $0.flattenedFiles() }
    }

    public func selectableFilePaths() -> [String] {
        flattenedFiles().filter { $0.skipReason == nil }.map(\.relativePath)
    }

    public func node(at path: String) -> FileNode? {
        if relativePath == path { return self }
        for child in children {
            if let found = child.node(at: path) { return found }
        }
        return nil
    }

    public func filtered(query: String) -> FileNode? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty { return self }
        if !isDirectory {
            return name.localizedCaseInsensitiveContains(q) || relativePath.localizedCaseInsensitiveContains(q) ? self : nil
        }
        let kids = children.compactMap { $0.filtered(query: q) }
        if kids.isEmpty && !name.localizedCaseInsensitiveContains(q) { return nil }
        var copy = self
        copy.children = kids
        return copy
    }
}

public enum SelectionMath {
    public static func state(for node: FileNode, selected: Set<String>) -> CheckState {
        if !node.isDirectory {
            return selected.contains(node.relativePath) && node.skipReason == nil ? .on : .off
        }
        let files = node.selectableFilePaths()
        if files.isEmpty { return .off }
        let onCount = files.filter { selected.contains($0) }.count
        if onCount == 0 { return .off }
        if onCount == files.count { return .on }
        return .mixed
    }

    public static func toggling(node: FileNode, selected: Set<String>) -> Set<String> {
        var next = selected
        let files = node.isDirectory ? node.selectableFilePaths() : (node.skipReason == nil ? [node.relativePath] : [])
        let current = state(for: node, selected: selected)
        if current == .on {
            files.forEach { next.remove($0) }
        } else {
            files.forEach { next.insert($0) }
        }
        return next
    }
}
