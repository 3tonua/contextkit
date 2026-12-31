import Foundation

public enum DefaultExclusions {
    public static let dependencyDirectories: Set<String> = [
        "node_modules", ".build", "DerivedData", "dist", ".swiftpm", "Pods",
        "Carthage", ".gradle", "target", "vendor", ".venv", "venv", "__pycache__",
        ".tox", ".mypy_cache", ".pytest_cache", "xcuserdata", ".idea",
    ]

    public static let hiddenSecretDirectories: Set<String> = [
        ".ssh", ".aws", ".gnupg", ".kube", ".docker", ".gem", ".npm",
        ".config/gcloud", ".azure",
    ]

    public static let serviceNames: Set<String> = [
        ".DS_Store", "Thumbs.db", ".git", ".svn", ".hg",
    ]

    public static func skipReason(
        name: String,
        relativePath: String,
        isDirectory: Bool,
        customExclusions: [String]
    ) -> SkipReason? {
        if SecretPathRules.isSecretPath(name: name, relativePath: relativePath) {
            return .secretPath
        }
        if serviceNames.contains(name) {
            return .serviceFile
        }
        if isDirectory && dependencyDirectories.contains(name) {
            return .dependencyOrArtifact
        }
        if isDirectory && (hiddenSecretDirectories.contains(name) || hiddenSecretDirectories.contains(relativePath)) {
            return .hiddenSecretDirectory
        }
        if isDirectory && name.hasPrefix(".") && hiddenSecretDirectories.contains(name) {
            return .hiddenSecretDirectory
        }
        for pattern in customExclusions where Glob.matches(pattern: pattern, path: relativePath, name: name) {
            return .customExclusion
        }
        return nil
    }
}

public enum Glob {
    public static func matches(pattern: String, path: String, name: String) -> Bool {
        let trimmed = pattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if trimmed.contains("/") {
            return fnmatchLike(pattern: trimmed, value: path)
        }
        return fnmatchLike(pattern: trimmed, value: name) || fnmatchLike(pattern: trimmed, value: path)
    }

    static func fnmatchLike(pattern: String, value: String) -> Bool {
        var regex = "^"
        var i = pattern.startIndex
        while i < pattern.endIndex {
            let c = pattern[i]
            if c == "*" {
                let next = pattern.index(after: i)
                if next < pattern.endIndex && pattern[next] == "*" {
                    regex += ".*"
                    i = pattern.index(after: next)
                    if i < pattern.endIndex && pattern[i] == "/" {
                        i = pattern.index(after: i)
                    }
                    continue
                }
                regex += "[^/]*"
            } else if c == "?" {
                regex += "[^/]"
            } else if ".+()[]{}^$|\\".contains(c) {
                regex += "\\\(c)"
            } else {
                regex.append(c)
            }
            i = pattern.index(after: i)
        }
        regex += "$"
        return value.range(of: regex, options: .regularExpression) != nil
    }
}
