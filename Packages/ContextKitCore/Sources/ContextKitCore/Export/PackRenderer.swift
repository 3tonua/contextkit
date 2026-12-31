import Foundation

public enum PackRenderer {
    public static func render(
        mode: PackMode,
        format: ExportFormat,
        task: String,
        continueFields: ContinueFields,
        files: [(path: String, content: String)],
        changes: [GitChange],
        untracked: [(path: String, content: String)]
    ) -> String {
        let orderedFiles = files.sorted { $0.path < $1.path }
        let orderedChanges = changes.sorted {
            if $0.relativePath != $1.relativePath { return $0.relativePath < $1.relativePath }
            return $0.kind.rawValue < $1.kind.rawValue
        }
        let orderedUntracked = untracked.sorted { $0.path < $1.path }
        switch format {
        case .markdown:
            return markdown(mode: mode, task: task, continueFields: continueFields, files: orderedFiles, changes: orderedChanges, untracked: orderedUntracked)
        case .plainText:
            return plain(mode: mode, task: task, continueFields: continueFields, files: orderedFiles, changes: orderedChanges, untracked: orderedUntracked)
        case .xml:
            return xml(mode: mode, task: task, continueFields: continueFields, files: orderedFiles, changes: orderedChanges, untracked: orderedUntracked)
        }
    }

    private static func markdown(
        mode: PackMode,
        task: String,
        continueFields: ContinueFields,
        files: [(path: String, content: String)],
        changes: [GitChange],
        untracked: [(path: String, content: String)]
    ) -> String {
        var parts: [String] = ["# Context pack", "", "Mode: \(mode.title)", ""]
        if !task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts += ["## Task", "", task, ""]
        }
        if mode == .continueElsewhere {
            parts += continueMarkdown(continueFields)
        }
        if mode == .reviewChanges {
            parts += ["## Changes", ""]
            if changes.isEmpty && untracked.isEmpty {
                parts += ["No changes selected.", ""]
            }
            for change in changes {
                parts += ["### \(change.kind.rawValue): \(change.relativePath)", ""]
                parts += [fence(change.diffText ?? "", language: "diff"), ""]
            }
            if !untracked.isEmpty {
                parts += ["## Untracked files", ""]
                for file in untracked {
                    parts += ["### \(file.path)", ""]
                    parts += [fence(file.content, language: language(for: file.path)), ""]
                }
            }
        }
        if !files.isEmpty {
            parts += ["## Files", ""]
            for file in files {
                parts += ["### \(file.path)", ""]
                parts += [fence(file.content, language: language(for: file.path)), ""]
            }
        }
        return parts.joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n"
    }

    private static func continueMarkdown(_ fields: ContinueFields) -> [String] {
        var parts = ["## Continue elsewhere", ""]
        let rows: [(String, String)] = [
            ("Goal", fields.goal),
            ("Done", fields.done),
            ("Decisions", fields.decisions),
            ("Problems", fields.problems),
            ("Test results", fields.testResults),
            ("Next step", fields.nextStep),
        ]
        for (title, value) in rows {
            parts += ["### \(title)", "", value.isEmpty ? "_(not filled)_" : value, ""]
        }
        return parts
    }

    private static func plain(
        mode: PackMode,
        task: String,
        continueFields: ContinueFields,
        files: [(path: String, content: String)],
        changes: [GitChange],
        untracked: [(path: String, content: String)]
    ) -> String {
        var parts: [String] = ["Context pack", "Mode: \(mode.title)", ""]
        if !task.isEmpty { parts += ["Task:", task, ""] }
        if mode == .continueElsewhere {
            parts += [
                "Goal:", continueFields.goal,
                "Done:", continueFields.done,
                "Decisions:", continueFields.decisions,
                "Problems:", continueFields.problems,
                "Test results:", continueFields.testResults,
                "Next step:", continueFields.nextStep,
                "",
            ]
        }
        for change in changes {
            parts += ["Change (\(change.kind.rawValue)): \(change.relativePath)", change.diffText ?? "", ""]
        }
        for file in untracked {
            parts += ["Untracked: \(file.path)", file.content, ""]
        }
        for file in files {
            parts += ["File: \(file.path)", file.content, ""]
        }
        return parts.joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n"
    }

    private static func xml(
        mode: PackMode,
        task: String,
        continueFields: ContinueFields,
        files: [(path: String, content: String)],
        changes: [GitChange],
        untracked: [(path: String, content: String)]
    ) -> String {
        var parts = [
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>",
            "<contextPack mode=\"\(escape(mode.rawValue))\">",
            "  <task>\(escape(task))</task>",
        ]
        if mode == .continueElsewhere {
            parts += [
                "  <continue>",
                "    <goal>\(escape(continueFields.goal))</goal>",
                "    <done>\(escape(continueFields.done))</done>",
                "    <decisions>\(escape(continueFields.decisions))</decisions>",
                "    <problems>\(escape(continueFields.problems))</problems>",
                "    <testResults>\(escape(continueFields.testResults))</testResults>",
                "    <nextStep>\(escape(continueFields.nextStep))</nextStep>",
                "  </continue>",
            ]
        }
        for change in changes {
            parts.append("  <change kind=\"\(escape(change.kind.rawValue))\" path=\"\(escape(change.relativePath))\">\(escape(change.diffText ?? ""))</change>")
        }
        for file in untracked {
            parts.append("  <untracked path=\"\(escape(file.path))\">\(escape(file.content))</untracked>")
        }
        for file in files {
            parts.append("  <file path=\"\(escape(file.path))\">\(escape(file.content))</file>")
        }
        parts.append("</contextPack>")
        return parts.joined(separator: "\n") + "\n"
    }

    public static func fence(_ content: String, language: String) -> String {
        var ticks = 3
        var needle = String(repeating: "`", count: ticks)
        while content.contains(needle) {
            ticks += 1
            needle = String(repeating: "`", count: ticks)
        }
        let lang = language
        return "\(needle)\(lang)\n\(content)\n\(needle)"
    }

    public static func escape(_ value: String) -> String {
        value
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    public static func language(for path: String) -> String {
        switch (path as NSString).pathExtension.lowercased() {
        case "swift": "swift"
        case "md": "markdown"
        case "json": "json"
        case "yml", "yaml": "yaml"
        case "py": "python"
        case "js": "javascript"
        case "ts": "typescript"
        case "sh": "bash"
        case "xml": "xml"
        case "html": "html"
        case "css": "css"
        default: ""
        }
    }
}
