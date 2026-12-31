import Foundation

public protocol FileSystemClient: Sendable {
    func fileExists(at url: URL) -> Bool
    func isDirectory(at url: URL) -> Bool
    func isSymbolicLink(at url: URL) -> Bool
    func attributes(at url: URL) throws -> FileAttributes
    func contentsOfDirectory(at url: URL) throws -> [URL]
    func readData(at url: URL, maxBytes: Int) throws -> Data
    func destinationOfSymbolicLink(at url: URL) throws -> URL
    func canonicalURL(_ url: URL) -> URL
}

public struct FileAttributes: Sendable, Equatable {
    public var size: Int
    public var modifiedAt: Date
    public var isDirectory: Bool
    public var isSymbolicLink: Bool
    public var isRegularFile: Bool

    public init(size: Int, modifiedAt: Date, isDirectory: Bool, isSymbolicLink: Bool, isRegularFile: Bool) {
        self.size = size
        self.modifiedAt = modifiedAt
        self.isDirectory = isDirectory
        self.isSymbolicLink = isSymbolicLink
        self.isRegularFile = isRegularFile
    }
}

public struct LiveFileSystem: FileSystemClient {
    public init() {}

    public func fileExists(at url: URL) -> Bool {
        FileManager.default.fileExists(atPath: url.path)
    }

    public func isDirectory(at url: URL) -> Bool {
        var isDir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir) && isDir.boolValue
    }

    public func isSymbolicLink(at url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) ?? false
    }

    public func attributes(at url: URL) throws -> FileAttributes {
        let values = try url.resourceValues(forKeys: [
            .isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey, .contentModificationDateKey,
        ])
        return FileAttributes(
            size: values.fileSize ?? 0,
            modifiedAt: values.contentModificationDate ?? Date.distantPast,
            isDirectory: values.isDirectory ?? false,
            isSymbolicLink: values.isSymbolicLink ?? false,
            isRegularFile: values.isRegularFile ?? false
        )
    }

    public func contentsOfDirectory(at url: URL) throws -> [URL] {
        try FileManager.default.contentsOfDirectory(
            at: url,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey, .isRegularFileKey, .fileSizeKey],
            options: []
        )
    }

    public func readData(at url: URL, maxBytes: Int) throws -> Data {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        return try handle.read(upToCount: maxBytes) ?? Data()
    }

    public func destinationOfSymbolicLink(at url: URL) throws -> URL {
        let dest = try FileManager.default.destinationOfSymbolicLink(atPath: url.path)
        if dest.hasPrefix("/") {
            return URL(fileURLWithPath: dest)
        }
        return url.deletingLastPathComponent().appendingPathComponent(dest)
    }

    public func canonicalURL(_ url: URL) -> URL {
        url.resolvingSymlinksInPath().standardizedFileURL
    }
}
