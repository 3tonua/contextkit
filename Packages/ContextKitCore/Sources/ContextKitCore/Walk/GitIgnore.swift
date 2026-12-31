import Foundation

/// Local `.gitignore` matcher used when Git is unavailable, and as a fallback.
public struct GitIgnoreStack: Sendable {
    private struct Layer: Sendable {
        var base: String
        var rules: [GitIgnoreRule]
    }

    private var layers: [Layer] = []

    public init() {}

    public mutating func push(base: String, contents: String) {
        layers.append(Layer(base: base, rules: GitIgnoreParser.parse(contents)))
    }

    public func isIgnored(relativePath: String, isDirectory: Bool) -> Bool {
        var ignored = false
        for layer in layers {
            let pathInLayer: String
            if layer.base.isEmpty {
                pathInLayer = relativePath
            } else if relativePath == layer.base {
                pathInLayer = ""
            } else if relativePath.hasPrefix(layer.base + "/") {
                pathInLayer = String(relativePath.dropFirst(layer.base.count + 1))
            } else {
                continue
            }
            if pathInLayer.isEmpty { continue }
            for rule in layer.rules where rule.matches(path: pathInLayer, isDirectory: isDirectory) {
                ignored = !rule.negated
            }
        }
        return ignored
    }
}

struct GitIgnoreRule: Sendable {
    var pattern: String
    var negated: Bool
    var directoryOnly: Bool
    var anchored: Bool

    func matches(path: String, isDirectory: Bool) -> Bool {
        if directoryOnly && !isDirectory {
            // A directory-only rule still ignores files inside that directory via parent checks.
            let parts = path.split(separator: "/")
            if parts.count > 1 {
                var prefix = ""
                for part in parts.dropLast() {
                    prefix = prefix.isEmpty ? String(part) : prefix + "/" + part
                    if matchesSingle(path: prefix, isDirectory: true) { return true }
                }
            }
            return false
        }
        return matchesSingle(path: path, isDirectory: isDirectory)
    }

    private func matchesSingle(path: String, isDirectory: Bool) -> Bool {
        if anchored || pattern.contains("/") {
            return Glob.fnmatchLike(pattern: pattern, value: path)
                || Glob.fnmatchLike(pattern: pattern + "/**", value: path)
        }
        let name = path.split(separator: "/").last.map(String.init) ?? path
        if Glob.fnmatchLike(pattern: pattern, value: name) { return true }
        // Unanchored patterns also match in subdirectories.
        return path.split(separator: "/").contains { Glob.fnmatchLike(pattern: pattern, value: String($0)) }
    }
}

enum GitIgnoreParser {
    static func parse(_ contents: String) -> [GitIgnoreRule] {
        var rules: [GitIgnoreRule] = []
        for raw in contents.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = String(raw)
            if line.hasSuffix("\r") { line.removeLast() }
            if line.isEmpty || line.hasPrefix("#") { continue }
            var negated = false
            if line.hasPrefix("!") {
                negated = true
                line.removeFirst()
            }
            if line.hasPrefix("\\") { line.removeFirst() }
            var directoryOnly = false
            if line.hasSuffix("/") {
                directoryOnly = true
                line.removeLast()
            }
            var anchored = false
            if line.hasPrefix("/") {
                anchored = true
                line.removeFirst()
            }
            guard !line.isEmpty else { continue }
            rules.append(GitIgnoreRule(pattern: line, negated: negated, directoryOnly: directoryOnly, anchored: anchored))
        }
        return rules
    }
}
