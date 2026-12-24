import AppKit
import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: Settings
    let needsAccess: Bool

    var body: some View {
        Form {
            Section {
                Toggle(L("settings.login"), isOn: Binding(
                    get: { settings.launchAtLogin },
                    set: { settings.setLaunchAtLogin($0) }
                ))
                if settings.loginStatus == .requiresApproval {
                    Text(L("settings.login.approval")).font(.caption).foregroundStyle(.secondary)
                }
                Toggle(L("settings.hideAtLaunch"), isOn: $settings.hideAtLaunch)
            }
            Section {
                Picker(L("settings.autoHide"), selection: $settings.autoHideDelay) {
                    Text(L("settings.autoHide.never")).tag(0)
                    ForEach([5, 10, 30, 60], id: \.self) { Text(L("settings.autoHide.seconds", $0)).tag($0) }
                }
                Toggle(L("settings.shortcut", HotKey.label), isOn: $settings.shortcutEnabled)
                if settings.shortcutUnavailable {
                    Text(L("settings.shortcut.unavailable")).font(.caption).foregroundStyle(.red)
                }
            }
            if needsAccess, !settings.canReadIcons {
                Section {
                    Text(L("settings.access.help")).font(.callout).foregroundStyle(.secondary)
                    Button(L("settings.access.allow")) { MenuBarIcons.requestAccess() }
                }
            }
            Section {
                Text(L("help.drag")).font(.callout).foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 440, height: needsAccess && !settings.canReadIcons ? 420 : 300)
    }
}

@MainActor
final class SettingsWindow {
    private let settings: Settings
    private let needsAccess: Bool
    private var window: NSWindow?

    init(settings: Settings, needsAccess: Bool) {
        self.settings = settings
        self.needsAccess = needsAccess
    }

    func show() {
        settings.refreshLoginStatus()
        settings.canReadIcons = MenuBarIcons.canRead
        if window == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(
                settings: settings, needsAccess: needsAccess
            )))
            window.title = L("settings.title")
            window.styleMask = [.titled, .closable]
            window.isReleasedWhenClosed = false
            window.center()
            self.window = window
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
