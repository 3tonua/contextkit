import AppKit
import SwiftUI

@main
struct ContextKitApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var model = AppModel()

    var body: some Scene {
        WindowGroup("ContextKit") {
            RootView(model: model)
                .frame(minWidth: 980, minHeight: 620)
                .onAppear {
                    appDelegate.model = model
                    if AppModel.isDemoLaunch && !model.isDemo {
                        model.startDemo()
                    }
                }
        }
        .defaultSize(width: 1180, height: 740)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Open Folder…") { model.openFolderPanel() }
                    .keyboardShortcut("o", modifiers: [.command])
                    .disabled(model.isDemo)
            }
            CommandGroup(after: .pasteboard) {
                Button("Copy Pack") { model.copySnapshot() }
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                    .disabled(!model.canCopyOrExport)
                Button("Export Pack…") { model.exportSnapshot() }
                    .keyboardShortcut("e", modifiers: [.command, .shift])
                    .disabled(!model.canCopyOrExport)
            }
            CommandGroup(replacing: .appInfo) {
                Button("About ContextKit") { model.showAbout = true }
            }
        }

        Settings {
            SettingsView(model: model)
        }

        Window("About ContextKit", id: "about") {
            AboutView()
        }
        .windowResizability(.contentSize)
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        if AppModel.isDemoLaunch {
            model?.startDemo()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            if let window = sender.windows.first(where: { $0.canBecomeMain }) {
                window.makeKeyAndOrderFront(nil)
            } else {
                sender.windows.forEach { $0.makeKeyAndOrderFront(nil) }
            }
            sender.activate(ignoringOtherApps: true)
        }
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}
