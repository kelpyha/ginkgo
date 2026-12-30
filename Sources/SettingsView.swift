import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @AppStorage(Prefs.hideMinutesKey) private var hideMinutes = 5
    @AppStorage(Prefs.expireHoursKey) private var expireHours = 24
    @AppStorage(Prefs.useTrashKey) private var useTrash = true
    let folder: URL
    let showLeaf: () -> Void

    private var launchAtLogin: Binding<Bool> {
        Binding(
            get: { SMAppService.mainApp.status == .enabled },
            set: { on in
                do {
                    if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                } catch {
                    NSAlert(error: error).runModal()
                }
            })
    }

    var body: some View {
        Form {
            Picker("Hide the leaf after", selection: $hideMinutes) {
                ForEach([1, 2, 5, 10, 30, 60], id: \.self) { Text($0 == 1 ? "1 minute" : "\($0) minutes").tag($0) }
            }
            Picker("Clear held files after", selection: $expireHours) {
                Text("1 hour").tag(1)
                Text("6 hours").tag(6)
                Text("1 day").tag(24)
                Text("3 days").tag(72)
                Text("1 week").tag(168)
                Text("Never").tag(0)
            }
            Toggle("Cleared files go to the Trash", isOn: $useTrash)
            Toggle("Open Ginkgo at login", isOn: launchAtLogin)
            LabeledContent("Held files") {
                Button("Show in Finder") { NSWorkspace.shared.open(folder) }
            }
            LabeledContent("Grab shortcut", value: "⌘G while dragging a file")
            HStack {
                Button("Show Ginkgo", action: showLeaf)
                Spacer()
                Button("Quit Ginkgo") { NSApp.terminate(nil) }
            }
        }
        .formStyle(.grouped)
        .frame(width: 420, height: 370)
    }
}
