import SwiftUI

/// "Restart & Install", in the note at the top of the list and in Settings, while an update waits. The orange dot is
/// the color of something waiting for you.
struct InstallButton: View {
    var version: String

    var body: some View {
        Button {
            Updater.shared.install()
        } label: {
            HStack(spacing: 6) {
                Circle().fill(Theme.orange).frame(width: 7, height: 7)
                Text("Restart & Install")
            }
        }
        .look(PushStyle(start: 9)).help("Install PRty \(version) and open it again")
        .accessibilityLabel("Restart and install PRty \(version)")
    }
}

/// Takes the note about an update away until PRty runs again.
struct DismissUpdateButton: View {
    var model: AppModel
    @Environment(\.theme) private var theme

    var body: some View {
        Button {
            model.dismissUpdate()
        } label: {
            Icon(kind: .cross, size: 16).frame(width: 28, height: 28)
        }
        .look(QuietStyle(reach: Reach(x: 4, y: 6))).foregroundStyle(theme.muted)
        .help("Dismiss until PRty restarts. Settings can still install it.")
        .accessibilityLabel("Dismiss the note about the update")
    }
}

/// The updates part of General in Settings, only in a release build that looks for updates.
struct UpdateSettings: View {
    @Environment(\.theme) private var theme
    var updater = Updater.shared

    var body: some View {
        @Bindable var updater = updater
        HStack(spacing: 16) {
            name("Updates", status).frame(maxWidth: .infinity, alignment: .leading)
            if let ready = updater.installable {
                InstallButton(version: ready.version.description)
            } else if updater.ready == nil {
                Button("Check for updates") { updater.check() }.look(PushStyle()).disabled(isBusy)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 9)
        Toggle(isOn: $updater.isAutomatic) {
            name("Update automatically", "Checks every day and downloads in the background. Installing waits for you.")
        }
        .padding(.horizontal, 16).padding(.vertical, 9)
    }

    private var isBusy: Bool {
        switch updater.state {
        case .checking, .downloading: true
        default: false
        }
    }

    private var status: String {
        let current = "You have PRty \(AppModel.version)."
        switch updater.state {
        case .idle: return current
        case .checking: return "\(current) Checking…"
        case .upToDate: return "You have PRty \(AppModel.version), the newest."
        case .downloading(let version): return "\(current) Downloading version \(version)…"
        case .ready(let ready):
            guard updater.canReplace else {
                return
                    "Version \(ready.version) is ready, but PRty can’t replace itself here. Run the install command again."
            }
            return "Version \(ready.version) is ready. You have \(AppModel.version)."
        case .failed(let reason): return "\(current) \(reason)"
        case .notInstalled(let version):
            return "Version \(version) couldn’t be installed. Run the install command again."
        }
    }

    private func name(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).fontWeight(.semibold)
            Text(text).font(.system(size: 12)).foregroundStyle(theme.muted).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
