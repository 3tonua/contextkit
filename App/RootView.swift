import AppKit
import ContextKitCore
import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            if model.demoLabelVisible {
                HStack {
                    Text("Demo")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(.yellow.opacity(0.35), in: Capsule())
                    Text("Fictional files, temporary storage, isolated pasteboard. Real folders are not used.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(.bar)
            }
            toolbar
            Divider()
            if model.rootURL == nil {
                emptyState
            } else {
                HSplitView {
                    leftColumn
                        .frame(minWidth: 220, idealWidth: 260)
                    centerColumn
                        .frame(minWidth: 380)
                    rightColumn
                        .frame(minWidth: 240, idealWidth: 280)
                }
            }
            Divider()
            bottomBar
        }
        .onDrop(of: [.fileURL], isTargeted: nil) { providers in
            handleDrop(providers)
        }
        .sheet(isPresented: $model.showAbout) {
            AboutView()
        }
        .alert("ContextKit", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    private var toolbar: some View {
        HStack(spacing: 10) {
            Button("Open Folder…") { model.openFolderPanel() }
                .disabled(model.isDemo)
            if let root = model.rootURL {
                Text(root.lastPathComponent)
                    .font(.headline)
                Text(root.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Picker("Mode", selection: $model.mode) {
                ForEach(PackMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 420)
            .onChange(of: model.mode) { _, _ in model.markStaleAndRebuild() }
            Picker("Format", selection: $model.format) {
                ForEach(ExportFormat.allCases) { format in
                    Text(format.title).tag(format)
                }
            }
            .frame(width: 130)
            .onChange(of: model.format) { _, _ in model.markStaleAndRebuild() }
            Button("Build Pack") { model.rebuild() }
                .disabled(model.rootURL == nil || model.isBuilding)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 36, weight: .light))
                .foregroundStyle(.secondary)
            Text("Drop a project folder")
                .font(.title2.weight(.semibold))
            Text("Choose files and changes, inspect every character, then copy or export. Nothing is sent to a model.")
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            Button("Open Folder…") { model.openFolderPanel() }
                .keyboardShortcut(.defaultAction)
                .disabled(model.isDemo)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var leftColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                TextField("Search files", text: $model.search)
                    .textFieldStyle(.roundedBorder)
                Button("Changed Files") { model.selectChangedFiles() }
                    .disabled(model.changes.isEmpty)
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)
            if model.isWalking {
                ProgressView("Reading folder…")
                    .padding(.horizontal, 10)
            }
            ScrollView {
                if let tree = model.filteredTree {
                    FileTreeView(node: tree, model: model, isRoot: true)
                        .padding(.horizontal, 8)
                }
            }
            if model.mode == .reviewChanges {
                Divider()
                Text("Changes")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                ScrollView {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(model.changes) { change in
                            Toggle(isOn: Binding(
                                get: { model.selectedChanges.contains(change.id) },
                                set: { _ in model.toggleChange(change) }
                            )) {
                                Text("\(change.kind.rawValue): \(change.relativePath)")
                                    .font(.caption)
                                    .lineLimit(1)
                            }
                            .toggleStyle(.checkbox)
                        }
                    }
                    .padding(.horizontal, 10)
                }
                .frame(maxHeight: 160)
            }
        }
    }

    private var centerColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Task")
                .font(.caption.weight(.semibold))
            TextEditor(text: $model.taskText)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(minHeight: 70, maxHeight: 110)
                .background(Color(nsColor: .textBackgroundColor))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator))
                .onChange(of: model.taskText) { _, _ in model.markStaleAndRebuild() }
            if model.mode == .continueElsewhere {
                ContinueFieldsView(fields: $model.continueFields)
                    .onChange(of: model.continueFields) { _, _ in model.markStaleAndRebuild() }
            }
            HStack {
                Text("Preview")
                    .font(.caption.weight(.semibold))
                if model.isStale {
                    Text("Stale")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.orange)
                    Text("Selection changed. Rebuild before copy or export.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if model.snapshot != nil {
                    Text("Reviewed snapshot")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                if model.isBuilding { ProgressView().controlSize(.small) }
            }
            ScrollView {
                Text(model.snapshot?.text ?? "Build a pack to see every character that would be copied.")
                    .font(.system(.body, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
            .background(Color(nsColor: .textBackgroundColor))
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(.separator))
        }
        .padding(10)
    }

    private var rightColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                inspectorSection("Pack contents") {
                    if let items = model.snapshot?.items, !items.isEmpty {
                        ForEach(items) { item in
                            HStack {
                                Text(item.relativePath).lineLimit(1)
                                Spacer()
                                Text(byteLabel(item.byteCount)).foregroundStyle(.secondary)
                            }
                            .font(.caption)
                        }
                    } else {
                        Text("Nothing selected.").foregroundStyle(.secondary).font(.caption)
                    }
                }
                inspectorSection("Dangerous fragments") {
                    Text("The detector cannot guarantee finding every secret.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if let findings = model.snapshot?.findings, !findings.isEmpty {
                        ForEach(findings) { finding in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(finding.risk == .high ? "High" : "Medium") · \(finding.kind)")
                                    .font(.caption.weight(.semibold))
                                Text("\(finding.location) · line \(finding.line)\(finding.masked ? " · masked" : " · unresolved")")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    } else {
                        Text("No suspicious fragments in the current snapshot.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                inspectorSection("Heaviest files") {
                    ForEach(model.snapshot?.heaviest ?? []) { item in
                        HStack {
                            Text(item.relativePath).lineLimit(1)
                            Spacer()
                            Text(byteLabel(item.byteCount)).foregroundStyle(.secondary)
                        }
                        .font(.caption)
                    }
                }
                inspectorSection("Budget") {
                    Picker("Budget", selection: $model.budget) {
                        Text("8k").tag(TokenBudget.eightK)
                        Text("32k").tag(TokenBudget.thirtyTwoK)
                        Text("128k").tag(TokenBudget.oneTwentyEightK)
                        Text("Custom").tag(TokenBudget.custom(model.customBudget))
                    }
                    .onChange(of: model.budget) { _, _ in model.markStaleAndRebuild() }
                    if case .custom = model.budget {
                        Stepper("Custom \(model.customBudget)", value: $model.customBudget, in: 1000...512_000, step: 1000)
                            .onChange(of: model.customBudget) { _, value in
                                model.budget = .custom(value)
                                model.markStaleAndRebuild()
                            }
                    }
                    if model.snapshot?.overBudget == true {
                        Text("Over budget. Exclude files rather than truncating them.")
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    if model.snapshot?.overPackLimit == true {
                        Text("Pack exceeds the size limit. Copy and export are blocked.")
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
                inspectorSection("Skipped") {
                    ForEach(Array((model.snapshot?.skipped ?? model.skipped).prefix(20).enumerated()), id: \.offset) { _, item in
                        Text("\(item.path) — \(item.reason.title)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(10)
        }
    }

    private var bottomBar: some View {
        HStack {
            Text(model.statusMessage)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Text("\(model.byteCount) bytes")
                .font(.caption.monospacedDigit())
            Text("~\(model.approximateTokens) tokens (approx.)")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            Button("Copy") { model.copySnapshot() }
                .disabled(!model.canCopyOrExport)
            Button("Export…") { model.exportSnapshot() }
                .disabled(!model.canCopyOrExport)
                .keyboardShortcut("e", modifiers: [.command])
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func inspectorSection(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.weight(.semibold))
            content()
        }
    }

    private func byteLabel(_ count: Int) -> String {
        if count < 1024 { return "\(count) B" }
        return String(format: "%.1f KiB", Double(count) / 1024)
    }

    private func handleDrop(_ providers: [NSItemProvider]) -> Bool {
        guard !model.isDemo else { return false }
        guard let provider = providers.first else { return false }
        provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
            let url: URL?
            if let data = item as? Data {
                url = URL(dataRepresentation: data, relativeTo: nil)
            } else {
                url = item as? URL
            }
            guard let url else { return }
            var isDir: ObjCBool = false
            FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir)
            let folder = isDir.boolValue ? url : url.deletingLastPathComponent()
            Task { @MainActor in
                model.open(root: folder)
            }
        }
        return true
    }
}

struct FileTreeView: View {
    let node: FileNode
    @Bindable var model: AppModel
    var isRoot: Bool = false

    var body: some View {
        if isRoot {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(node.children) { child in
                    FileTreeView(node: child, model: model)
                }
            }
        } else if node.isDirectory && node.skipReason == nil {
            DisclosureGroup(isExpanded: .constant(true)) {
                ForEach(node.children) { child in
                    FileTreeView(node: child, model: model)
                }
            } label: {
                row
            }
        } else {
            row
        }
    }

    private var row: some View {
        HStack(spacing: 6) {
            TriStateCheckbox(state: SelectionMath.state(for: node, selected: model.selectedPaths)) {
                model.toggle(node)
            }
            .disabled(node.skipReason != nil && !node.isDirectory)
            Image(systemName: node.isDirectory ? "folder" : "doc")
                .foregroundStyle(.secondary)
                .font(.caption)
            Text(node.name)
                .lineLimit(1)
                .foregroundStyle(node.skipReason == nil ? .primary : .secondary)
            if node.isChanged {
                Text("changed")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if let reason = node.skipReason {
                Text(reason.title)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 1)
        .help(node.relativePath)
    }
}

struct TriStateCheckbox: View {
    var state: CheckState
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .foregroundStyle(state == .off ? Color.secondary : Color.accentColor)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(state == .on ? "Selected" : state == .mixed ? "Partially selected" : "Not selected")
    }

    private var symbol: String {
        switch state {
        case .on: "checkmark.square.fill"
        case .mixed: "minus.square.fill"
        case .off: "square"
        }
    }
}

struct ContinueFieldsView: View {
    @Binding var fields: ContinueFields

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            field("Goal", text: $fields.goal)
            field("Done", text: $fields.done)
            field("Decisions", text: $fields.decisions)
            field("Problems", text: $fields.problems)
            field("Test results", text: $fields.testResults)
            field("Next step", text: $fields.nextStep)
        }
    }

    private func field(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption2).foregroundStyle(.secondary)
            TextField(title, text: text)
                .textFieldStyle(.roundedBorder)
        }
    }
}
