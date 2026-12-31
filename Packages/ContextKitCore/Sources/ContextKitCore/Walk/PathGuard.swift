import Foundation

public enum PathGuard {
    /// True when `candidate` is the root or a descendant after resolving symlinks.
    public static func isInsideRoot(candidate: URL, root: URL, fileSystem: FileSystemClient) -> Bool {
        let resolvedRoot = fileSystem.canonicalURL(root)
        let resolvedCandidate = fileSystem.canonicalURL(candidate)
        let rootPath = resolvedRoot.path
        let candidatePath = resolvedCandidate.path
        if candidatePath == rootPath { return true }
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        return candidatePath.hasPrefix(prefix)
    }

    public static func relativePath(of url: URL, root: URL) -> String {
        let rootPath = root.standardizedFileURL.path
        let path = url.standardizedFileURL.path
        if path == rootPath { return "" }
        let prefix = rootPath.hasSuffix("/") ? rootPath : rootPath + "/"
        if path.hasPrefix(prefix) {
            return String(path.dropFirst(prefix.count))
        }
        return url.lastPathComponent
    }
}
