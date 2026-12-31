import ContextKitCore
import SwiftUI

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        Form {
            Section("Limits") {
                Stepper("Max file size: \(model.limits.maxFileBytes / 1024) KiB", value: Binding(
                    get: { model.limits.maxFileBytes / 1024 },
                    set: { model.limits.maxFileBytes = max(1, $0) * 1024 }
                ), in: 16...8192, step: 16)
                Stepper("Max pack size: \(model.limits.maxPackBytes / 1024) KiB", value: Binding(
                    get: { model.limits.maxPackBytes / 1024 },
                    set: { model.limits.maxPackBytes = max(1, $0) * 1024 }
                ), in: 256...51200, step: 256)
            }
            Section("Protection") {
                Toggle("Mask suspicious values automatically", isOn: $model.autoMask)
                Text("The detector cannot guarantee finding every secret. Unresolved high risk blocks copy and export.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section("Custom exclusions") {
                HStack {
                    TextField("Pattern, for example *.tmp", text: $model.customExclusionDraft)
                    Button("Add") { model.addCustomExclusion() }
                }
                ForEach(model.limits.customExclusions, id: \.self) { rule in
                    Text(rule).font(.caption.monospaced())
                }
            }
            Section("Privacy") {
                Text("ContextKit never sends pack contents anywhere. Presets would store selection parameters only. This version keeps the current session in memory.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 420)
        .padding()
        .onDisappear { model.persistSettings() }
        .onChange(of: model.autoMask) { _, _ in
            model.persistSettings()
            model.markStaleAndRebuild()
        }
        .onChange(of: model.limits) { _, _ in
            model.persistSettings()
        }
    }
}

struct AboutView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(.system(size: 36))
            Text("ContextKit")
                .font(.title2.weight(.semibold))
            Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1.0")")
                .foregroundStyle(.secondary)
            Link("github.com/3tonua/contextkit", destination: URL(string: "https://github.com/3tonua/contextkit")!)
            Text("Local context packs. No accounts, no telemetry, no model API.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(28)
        .frame(width: 360)
    }
}
