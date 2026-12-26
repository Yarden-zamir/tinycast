import AppKit
import SwiftUI

/// Every action of one palette menu with the key that runs it.
struct ActionKeysEditor: View {
    let menu: PopoverMenuContent
    let onDone: () -> Void

    @Environment(AppSettings.self) private var settings
    @Environment(HotKeyManager.self) private var hotKeys
    @State private var capture = ActionKeyCapture()

    private var keymap: PaletteKeymap { PaletteKeymap(settings.actionShortcuts) }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.lg) {
            Text("Click a key, then press the new one. An action that already has it takes the old key.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            ForEach(Array(keymap.applied(to: menu).items.enumerated()), id: \.offset) { _, item in
                if let id = item.id { row(item, id: id) }
            }

            Text(capture.refused ?? String(localized: "Use Return, or a key with ⌘ or ⌃."))
                .font(.caption)
                .foregroundStyle(capture.refused == nil ? Theme.Colors.textSecondary : Theme.Colors.warning)

            Button("Done", action: onDone)
                .buttonStyle(.modalAction(.primary))
        }
        .onChange(of: capture.recording != nil) { _, isRecording in
            hotKeys.isRecordingActionKey = isRecording
        }
        .onDisappear {
            capture.stop()
            hotKeys.isRecordingActionKey = false
        }
    }

    private func row(_ item: PopoverMenuItem, id: String) -> some View {
        let isRecording = capture.recording == id
        return HStack(spacing: Theme.Spacing.md) {
            Text(item.title).lineLimit(1)
            Spacer(minLength: Theme.Spacing.md)
            if settings.actionShortcuts[id] != nil {
                Button("Reset", systemImage: "arrow.counterclockwise") {
                    settings.actionShortcuts = keymap.resetting(id, in: menu).shortcuts
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Back to the built-in key")
            }
            Button {
                if isRecording { return capture.stop() }
                capture.start(id) {
                    settings.actionShortcuts = keymap.assigning($0, to: id, in: menu).shortcuts
                }
            } label: {
                Text(isRecording ? String(localized: "Press a key…") : item.shortcut ?? "–")
                    .foregroundStyle(isRecording ? Theme.Colors.textSecondary : Theme.Colors.textPrimary)
                    .frame(width: Theme.Size.shortcutRecorder)
            }
            .accessibilityLabel("Change the key of \(item.title)")
        }
    }
}

/// Reads one key for one action while its window has the keyboard.
@MainActor
@Observable
final class ActionKeyCapture {
    private(set) var recording: String?
    private(set) var refused: String?
    @ObservationIgnored private var monitor: Any?

    isolated deinit { stop() }

    func start(_ id: String, accept: @escaping (KeyShortcut) -> Void) {
        stop()
        recording = id
        refused = nil
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let shortcut = KeyShortcut(paletteEvent: event)
            MainActor.assumeIsolated { self?.receive(shortcut, accept: accept) }
            return nil
        }
    }

    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = nil
    }

    private func receive(_ shortcut: KeyShortcut?, accept: (KeyShortcut) -> Void) {
        guard let shortcut else { return }
        if shortcut.isBareEscape { return stop() }
        guard PaletteKeymap.accepts(shortcut) else {
            refused = String(localized: "\(shortcut.menuLabel) is needed for typing or by Tinycast itself.")
            return
        }
        refused = nil
        accept(shortcut)
        stop()
    }
}
