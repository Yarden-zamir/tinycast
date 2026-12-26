import SwiftUI

/// The windows that edit keys from the palette: one row's global shortcut, or a menu's action keys.
@MainActor
final class ActionShortcutsCoordinator {
    /// Environment injection and activity reads only — never for state this type owns.
    private unowned let core: AppCore
    private var window: AppWindowController?

    init(core: AppCore) {
        self.core = core
    }

    /// The row that puts a launcher item's own shortcut one step away; nil when it cannot have one.
    func menuItem(for action: HotKeyAction?) -> PopoverMenuItem? {
        guard let action else { return nil }
        let title =
            core.hotKeys.binding(for: action) == nil
            ? String(localized: "Add Shortcut…") : String(localized: "Edit Shortcuts…")
        return PopoverMenuItem(id: "launcher.shortcut", title: title, systemImage: "keyboard") { [self] in
            editShortcuts(of: action)
        }
    }

    func editShortcuts(of action: HotKeyAction) {
        show(title: core.hotKeys.displayName(of: action)) { [hotKeys = core.hotKeys] in
            ShortcutTriggersEditor(action: action) { [weak self] in self?.window?.close() }
                // The point of opening this for an unset item is to press the keys right away.
                .task { if hotKeys.binding(for: action) == nil { hotKeys.startRecording(action, at: 0) } }
        }
    }

    func editKeys(of menu: PopoverMenuContent) {
        show(title: String(localized: "Action Keys")) {
            ActionKeysEditor(menu: menu) { [weak self] in self?.window?.close() }
        }
    }

    /// A new window each time, so an open one never keeps showing the last item.
    private func show(title: String, @ViewBuilder content: () -> some View) {
        window?.close()
        core.paletteCoordinator.hidePalette()
        let window = AppWindowController(
            title: title, contentSize: Theme.Size.shortcutEditorWindow, resizable: true,
            activation: core.activationPolicy, closesOnEscape: true,
            onClose: { [weak self] in self?.window = nil })
        self.window = window
        window.show {
            ScrollView { content().padding(Theme.Spacing.dialogInset) }
                .shortcutRecorderPopoverHost()
                .environment(core.hotKeys)
                .environment(core.appIndex)
                .environment(core.settings)
        }
    }
}
