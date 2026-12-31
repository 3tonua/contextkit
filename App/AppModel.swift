import AppKit
import ContextKitCore
import Foundation
import Observation
import UniformTypeIdentifiers

@MainActor
@Observable
final class AppModel {
    static var isDemoLaunch: Bool {
        CommandLine.arguments.contains("--demo")
    }

    var isDemo = false
    var demoLabelVisible = false
    var rootURL: URL?
    var tree: FileNode?
    var search = ""
    var selectedPaths: Set<String> = []
    var selectedChanges: Set<String> = []
    var changes: [GitChange] = []
    var mode: PackMode = .selectedFiles
    var format: ExportFormat = .markdown
    var taskText = ""
    var continueFields = ContinueFields.empty
    var budget: TokenBudget = .thirtyTwoK
    var customBudget = 16_000
    var limits = PackLimits.default
    var autoMask = true
    var snapshot: PackSnapshot?
    var isStale = false
    var isBuilding = false
    var isWalking = false
    var statusMessage = "Open a folder to begin."
    var errorMessage: String?
    var skipped: [(path: String, reason: SkipReason)] = []
    var showAbout = false
    var customExclusionDraft = ""
    var walkMilliseconds: Int?

    private var walkGeneration = 0
    private var buildGeneration = 0
    private var walkTask: Task<Void, Never>?
    private var buildTask: Task<Void, Never>?
    private let isolatedPasteboard = IsolatedPasteboard()
    private var demoRoot: URL?
    private let builder = PackBuilder()
    private let git = GitClient()
    private let defaults = UserDefaults.standard

    var filteredTree: FileNode? {
        tree?.filtered(query: search)
    }

    var canCopyOrExport: Bool {
        guard let snapshot, !isStale, !isBuilding else { return false }
        return snapshot.canCopyOrExport
    }

    var approximateTokens: Int {
        snapshot?.approximateTokens ?? 0
    }

    var byteCount: Int {
        snapshot?.byteCount ?? 0
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: "contextkit.limits"),
           let stored = try? JSONDecoder().decode(PackLimits.self, from: data) {
            limits = stored
        }
        autoMask = UserDefaults.standard.object(forKey: "contextkit.autoMask") as? Bool ?? true
    }

    func persistSettings() {
        guard !isDemo else { return }
        if let data = try? JSONEncoder().encode(limits) {
            defaults.set(data, forKey: "contextkit.limits")
        }
        defaults.set(autoMask, forKey: "contextkit.autoMask")
    }

    func startDemo() {
        isDemo = true
        demoLabelVisible = true
        do {
            let root = try DemoProject.make()
            demoRoot = root
            open(root: root)
            taskText = "Summarize the sample project for a follow-up session."
            mode = .selectedFiles
            statusMessage = "Demo uses fictional files and an isolated pasteboard."
        } catch {
            errorMessage = "Could not create the demo project."
        }
    }

    func openFolderPanel() {
        guard !isDemo else { return }
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.prompt = "Open"
        panel.message = "Choose a project folder. ContextKit stays inside that root."
        if panel.runModal() == .OK, let url = panel.url {
            open(root: url)
        }
    }

    func open(root: URL) {
        cancelWork()
        rootURL = root
        selectedPaths = []
        selectedChanges = []
        snapshot = nil
        isStale = false
        errorMessage = nil
        reloadTree()
    }

    func reloadTree() {
        guard let rootURL else { return }
        walkGeneration += 1
        let generation = walkGeneration
        isWalking = true
        statusMessage = "Reading folder…"
        let limits = self.limits
        let git = self.git
        walkTask = Task.detached {
            let started = Date()
            do {
                try Task.checkCancellation()
                var changed: Set<String> = []
                var changeList: [GitChange] = []
                if git.isRepository(at: rootURL) {
                    changeList = (try? git.changedFiles(at: rootURL)) ?? []
                    changed = Set(changeList.map(\.relativePath))
                }
                let walked = try TreeWalker(git: git, limits: limits).walk(root: rootURL, changedPaths: changed)
                let elapsed = Int(Date().timeIntervalSince(started) * 1000)
                await self.applyWalk(
                    generation: generation,
                    tree: walked.root,
                    skipped: walked.skipped,
                    changes: changeList,
                    fileCount: walked.fileCount,
                    elapsed: elapsed
                )
            } catch is CancellationError {
                await self.finishWalk(generation: generation, cancelled: true, failed: false)
            } catch {
                await self.finishWalk(generation: generation, cancelled: false, failed: true)
            }
        }
    }

    private func applyWalk(
        generation: Int,
        tree: FileNode,
        skipped: [(path: String, reason: SkipReason)],
        changes: [GitChange],
        fileCount: Int,
        elapsed: Int
    ) {
        guard generation == walkGeneration else { return }
        self.tree = tree
        self.skipped = skipped
        self.changes = changes
        isWalking = false
        walkMilliseconds = elapsed
        statusMessage = "\(fileCount) files · \(skipped.count) skipped"
        if isDemo {
            selectedPaths = Set(tree.selectableFilePaths().filter { $0.hasSuffix(".md") || $0.hasSuffix(".swift") })
            markStaleAndRebuild()
        } else if AppLaunch.openFolder != nil {
            selectedPaths = Set(tree.selectableFilePaths())
            if taskText.isEmpty { taskText = "Review the selected files." }
            markStaleAndRebuild()
        }
    }

    private func finishWalk(generation: Int, cancelled: Bool, failed: Bool) {
        guard generation == walkGeneration else { return }
        isWalking = false
        if cancelled {
            statusMessage = "Folder read cancelled."
        } else if failed {
            errorMessage = "Could not read the folder."
            statusMessage = "Folder unavailable."
        }
    }

    func toggle(_ node: FileNode) {
        selectedPaths = SelectionMath.toggling(node: node, selected: selectedPaths)
        markStaleAndRebuild()
    }

    func selectChangedFiles() {
        let changed = Set(changes.map(\.relativePath))
        let selectable = Set(tree?.selectableFilePaths() ?? [])
        selectedPaths.formUnion(changed.intersection(selectable))
        selectedChanges = Set(changes.map(\.id))
        if !changes.isEmpty { mode = .reviewChanges }
        markStaleAndRebuild()
    }

    func toggleChange(_ change: GitChange) {
        if selectedChanges.contains(change.id) {
            selectedChanges.remove(change.id)
        } else {
            selectedChanges.insert(change.id)
        }
        markStaleAndRebuild()
    }

    func markStaleAndRebuild() {
        if snapshot != nil { isStale = true }
        rebuild()
    }

    func rebuild() {
        guard let rootURL else { return }
        buildGeneration += 1
        let generation = buildGeneration
        isBuilding = true
        let request = PackRequest(
            root: rootURL,
            mode: mode,
            selectedPaths: selectedPaths,
            selectedChanges: selectedChanges,
            task: taskText,
            continueFields: continueFields,
            format: format,
            limits: limits,
            budget: budget,
            autoMask: autoMask
        )
        let builder = self.builder
        buildTask = Task.detached {
            do {
                try Task.checkCancellation()
                let snapshot = try builder.build(request)
                await self.applySnapshot(generation: generation, snapshot: snapshot)
            } catch is CancellationError {
                await self.finishBuild(generation: generation, cancelled: true)
            } catch {
                await self.finishBuild(generation: generation, cancelled: false)
            }
        }
    }

    private func applySnapshot(generation: Int, snapshot: PackSnapshot) {
        guard generation == buildGeneration else { return }
        self.snapshot = snapshot
        isStale = false
        isBuilding = false
        statusMessage = snapshot.unresolvedHighRisk
            ? "High risk remains — copy and export are blocked."
            : "Reviewed snapshot ready."
    }

    private func finishBuild(generation: Int, cancelled: Bool) {
        guard generation == buildGeneration else { return }
        isBuilding = false
        if cancelled {
            statusMessage = "Build cancelled."
        } else {
            errorMessage = "Could not build the pack."
        }
    }

    func copySnapshot() {
        guard canCopyOrExport, let snapshot, let rootURL else { return }
        if builder.filesChanged(since: snapshot, root: rootURL) {
            isStale = true
            statusMessage = "Files changed. Rebuild and recheck before copy."
            return
        }
        if isDemo {
            isolatedPasteboard.write(snapshot.text)
            statusMessage = "Copied the reviewed snapshot to the demo pasteboard."
            return
        }
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(snapshot.text, forType: .string)
        statusMessage = "Copied the reviewed snapshot."
    }

    func exportSnapshot() {
        guard canCopyOrExport, let snapshot, let rootURL else { return }
        if builder.filesChanged(since: snapshot, root: rootURL) {
            isStale = true
            statusMessage = "Files changed. Rebuild and recheck before export."
            return
        }
        if isDemo {
            do {
                let url = (demoRoot ?? FileManager.default.temporaryDirectory)
                    .appendingPathComponent("contextkit-demo-export.\(format.fileExtension)")
                try SnapshotExport.write(snapshot, to: url)
                statusMessage = "Wrote the demo export next to the temporary project."
            } catch {
                errorMessage = "Could not write the demo export."
            }
            return
        }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format == .xml ? .xml : (format == .plainText ? .plainText : UTType(filenameExtension: "md") ?? .plainText)]
        panel.nameFieldStringValue = "context-pack.\(format.fileExtension)"
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try SnapshotExport.write(snapshot, to: url)
                let written = try Data(contentsOf: url)
                if written != snapshot.utf8 {
                    errorMessage = "Export did not match the preview."
                    return
                }
                statusMessage = "Exported the reviewed snapshot."
            } catch {
                errorMessage = "Could not export the pack."
            }
        }
    }

    func addCustomExclusion() {
        let value = customExclusionDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return }
        limits.customExclusions.append(value)
        customExclusionDraft = ""
        reloadTree()
        markStaleAndRebuild()
    }

    func cancelWork() {
        walkTask?.cancel()
        buildTask?.cancel()
        walkGeneration += 1
        buildGeneration += 1
        isWalking = false
        isBuilding = false
    }
}
