import Foundation

public enum PackMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case selectedFiles
    case reviewChanges
    case continueElsewhere

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .selectedFiles: "Selected Files"
        case .reviewChanges: "Review Changes"
        case .continueElsewhere: "Continue Elsewhere"
        }
    }
}

public enum ExportFormat: String, Codable, Sendable, CaseIterable, Identifiable {
    case markdown
    case plainText
    case xml

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .markdown: "Markdown"
        case .plainText: "Plain Text"
        case .xml: "XML"
        }
    }

    public var fileExtension: String {
        switch self {
        case .markdown: "md"
        case .plainText: "txt"
        case .xml: "xml"
        }
    }
}

public enum TokenBudget: Sendable, Equatable, Hashable {
    case eightK
    case thirtyTwoK
    case oneTwentyEightK
    case custom(Int)

    public var tokens: Int {
        switch self {
        case .eightK: 8_000
        case .thirtyTwoK: 32_000
        case .oneTwentyEightK: 128_000
        case .custom(let value): max(1, value)
        }
    }

    public var title: String {
        switch self {
        case .eightK: "8k"
        case .thirtyTwoK: "32k"
        case .oneTwentyEightK: "128k"
        case .custom(let value): "Custom (\(value))"
        }
    }
}

public struct PackLimits: Codable, Sendable, Equatable {
    public var maxFileBytes: Int
    public var maxPackBytes: Int
    public var customExclusions: [String]

    public static let `default` = PackLimits(
        maxFileBytes: 512 * 1024,
        maxPackBytes: 5 * 1024 * 1024,
        customExclusions: []
    )

    public init(maxFileBytes: Int, maxPackBytes: Int, customExclusions: [String] = []) {
        self.maxFileBytes = max(1, maxFileBytes)
        self.maxPackBytes = max(1, maxPackBytes)
        self.customExclusions = customExclusions
    }
}

public enum SkipReason: String, Codable, Sendable, Equatable {
    case ignored
    case binary
    case oversized
    case symlinkOutsideRoot
    case secretPath
    case dependencyOrArtifact
    case hiddenSecretDirectory
    case serviceFile
    case customExclusion
    case unreadable
    case notARegularFile

    public var title: String {
        switch self {
        case .ignored: "Ignored by .gitignore"
        case .binary: "Binary file"
        case .oversized: "Larger than the file limit"
        case .symlinkOutsideRoot: "Symlink leaves the project root"
        case .secretPath: "Secret or credential path"
        case .dependencyOrArtifact: "Dependency or build artifact"
        case .hiddenSecretDirectory: "Hidden secret directory"
        case .serviceFile: "Service file"
        case .customExclusion: "Custom exclusion rule"
        case .unreadable: "Unreadable"
        case .notARegularFile: "Not a regular file"
        }
    }
}

public struct FileNode: Identifiable, Sendable, Hashable {
    public var id: String { relativePath }
    public var name: String
    public var relativePath: String
    public var isDirectory: Bool
    public var children: [FileNode]
    public var skipReason: SkipReason?
    public var byteCount: Int?
    public var isChanged: Bool
    public var isSelectable: Bool { skipReason == nil && !isDirectory || (isDirectory && children.contains(where: \.hasSelectableDescendant)) }

    public var hasSelectableDescendant: Bool {
        if !isDirectory { return skipReason == nil }
        return children.contains(where: \.hasSelectableDescendant)
    }

    public init(
        name: String,
        relativePath: String,
        isDirectory: Bool,
        children: [FileNode] = [],
        skipReason: SkipReason? = nil,
        byteCount: Int? = nil,
        isChanged: Bool = false
    ) {
        self.name = name
        self.relativePath = relativePath
        self.isDirectory = isDirectory
        self.children = children
        self.skipReason = skipReason
        self.byteCount = byteCount
        self.isChanged = isChanged
    }
}

public enum CheckState: String, Sendable, Equatable {
    case off
    case mixed
    case on
}

public struct ContinueFields: Codable, Sendable, Equatable {
    public var goal: String
    public var done: String
    public var decisions: String
    public var problems: String
    public var testResults: String
    public var nextStep: String

    public static let empty = ContinueFields(
        goal: "", done: "", decisions: "", problems: "", testResults: "", nextStep: ""
    )

    public init(
        goal: String,
        done: String,
        decisions: String,
        problems: String,
        testResults: String,
        nextStep: String
    ) {
        self.goal = goal
        self.done = done
        self.decisions = decisions
        self.problems = problems
        self.testResults = testResults
        self.nextStep = nextStep
    }
}

public enum GitChangeKind: String, Codable, Sendable, Equatable {
    case staged
    case unstaged
    case untracked
}

public struct GitChange: Identifiable, Sendable, Equatable, Hashable {
    public var id: String { "\(kind.rawValue):\(relativePath)" }
    public var relativePath: String
    public var kind: GitChangeKind
    public var diffText: String?

    public init(relativePath: String, kind: GitChangeKind, diffText: String? = nil) {
        self.relativePath = relativePath
        self.kind = kind
        self.diffText = diffText
    }
}

public enum SecretRisk: String, Codable, Sendable, Equatable, Comparable {
    case medium
    case high

    public static func < (lhs: SecretRisk, rhs: SecretRisk) -> Bool {
        lhs == .medium && rhs == .high
    }
}

public struct SecretFinding: Identifiable, Sendable, Equatable {
    public var id: String { "\(location)|\(kind)|\(line)" }
    public var kind: String
    public var risk: SecretRisk
    public var location: String
    public var line: Int
    public var masked: Bool

    public init(kind: String, risk: SecretRisk, location: String, line: Int, masked: Bool) {
        self.kind = kind
        self.risk = risk
        self.location = location
        self.line = line
        self.masked = masked
    }
}

public struct PackItem: Identifiable, Sendable, Equatable {
    public var id: String { relativePath + ":" + role }
    public var relativePath: String
    public var role: String
    public var byteCount: Int

    public init(relativePath: String, role: String, byteCount: Int) {
        self.relativePath = relativePath
        self.role = role
        self.byteCount = byteCount
    }
}

public struct FileFingerprint: Sendable, Equatable, Codable {
    public var relativePath: String
    public var byteCount: Int
    public var modifiedAt: TimeInterval
    public var sha256: String

    public init(relativePath: String, byteCount: Int, modifiedAt: TimeInterval, sha256: String) {
        self.relativePath = relativePath
        self.byteCount = byteCount
        self.modifiedAt = modifiedAt
        self.sha256 = sha256
    }
}

public struct PackSnapshot: Sendable, Equatable {
    public var text: String
    public var utf8: Data
    public var format: ExportFormat
    public var mode: PackMode
    public var byteCount: Int
    public var approximateTokens: Int
    public var items: [PackItem]
    public var skipped: [(path: String, reason: SkipReason)]
    public var findings: [SecretFinding]
    public var fingerprints: [FileFingerprint]
    public var heaviest: [PackItem]
    public var overBudget: Bool
    public var overPackLimit: Bool
    public var unresolvedHighRisk: Bool
    public var builtAt: Date

    public init(
        text: String,
        format: ExportFormat,
        mode: PackMode,
        items: [PackItem],
        skipped: [(path: String, reason: SkipReason)],
        findings: [SecretFinding],
        fingerprints: [FileFingerprint],
        budget: TokenBudget,
        limits: PackLimits,
        builtAt: Date
    ) {
        self.text = text
        self.utf8 = Data(text.utf8)
        self.format = format
        self.mode = mode
        self.byteCount = utf8.count
        self.approximateTokens = TokenEstimator.approximateTokens(utf8Count: utf8.count)
        self.items = items
        self.skipped = skipped
        self.findings = findings
        self.fingerprints = fingerprints
        self.heaviest = Array(items.sorted { $0.byteCount > $1.byteCount }.prefix(8))
        self.overBudget = approximateTokens > budget.tokens
        self.overPackLimit = byteCount > limits.maxPackBytes
        self.unresolvedHighRisk = findings.contains { $0.risk == .high && !$0.masked }
        self.builtAt = builtAt
    }

    public static func == (lhs: PackSnapshot, rhs: PackSnapshot) -> Bool {
        lhs.utf8 == rhs.utf8
            && lhs.format == rhs.format
            && lhs.mode == rhs.mode
            && lhs.findings == rhs.findings
            && lhs.fingerprints == rhs.fingerprints
    }

    public var canCopyOrExport: Bool {
        !unresolvedHighRisk && !overPackLimit
    }
}

public struct PackRequest: Sendable {
    public var root: URL
    public var mode: PackMode
    public var selectedPaths: Set<String>
    public var selectedChanges: Set<String>
    public var task: String
    public var continueFields: ContinueFields
    public var format: ExportFormat
    public var limits: PackLimits
    public var budget: TokenBudget
    public var autoMask: Bool
    public var includeUntracked: Bool

    public init(
        root: URL,
        mode: PackMode,
        selectedPaths: Set<String>,
        selectedChanges: Set<String> = [],
        task: String,
        continueFields: ContinueFields = .empty,
        format: ExportFormat = .markdown,
        limits: PackLimits = .default,
        budget: TokenBudget = .thirtyTwoK,
        autoMask: Bool = true,
        includeUntracked: Bool = true
    ) {
        self.root = root
        self.mode = mode
        self.selectedPaths = selectedPaths
        self.selectedChanges = selectedChanges
        self.task = task
        self.continueFields = continueFields
        self.format = format
        self.limits = limits
        self.budget = budget
        self.autoMask = autoMask
        self.includeUntracked = includeUntracked
    }
}

public struct SelectionPreset: Codable, Sendable, Equatable, Identifiable {
    public var id: UUID
    public var name: String
    public var mode: PackMode
    public var selectedPaths: [String]
    public var selectedChanges: [String]
    public var format: ExportFormat
    public var customExclusions: [String]
    public var maxFileBytes: Int
    public var maxPackBytes: Int

    public init(
        id: UUID = UUID(),
        name: String,
        mode: PackMode,
        selectedPaths: [String],
        selectedChanges: [String],
        format: ExportFormat,
        customExclusions: [String],
        maxFileBytes: Int,
        maxPackBytes: Int
    ) {
        self.id = id
        self.name = name
        self.mode = mode
        self.selectedPaths = selectedPaths
        self.selectedChanges = selectedChanges
        self.format = format
        self.customExclusions = customExclusions
        self.maxFileBytes = maxFileBytes
        self.maxPackBytes = maxPackBytes
    }
}

public enum TokenEstimator {
    /// Rough GPT-style estimate: about four UTF-8 bytes per token. Always labeled approximate.
    public static func approximateTokens(utf8Count: Int) -> Int {
        max(0, Int((Double(utf8Count) / 4.0).rounded(.up)))
    }
}
