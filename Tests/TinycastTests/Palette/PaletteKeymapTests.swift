import Carbon.HIToolbox
import Foundation
import SwiftUI
import Testing

@testable import Tinycast

@MainActor
struct PaletteKeymapTests {
    private static let returnKey = KeyShortcut(carbonKeyCode: kVK_Return, carbonModifiers: 0)

    /// The shape of a file's menu: a primary, a secondary, one without a key, and a paste.
    private final class Ran { var ids: [String] = [] }

    private static func menu(_ ran: Ran = Ran()) -> PopoverMenuContent {
        func item(_ id: String?, _ key: String?, enabled: Bool = true) -> PopoverMenuItem {
            PopoverMenuItem(
                id: id, title: id ?? "fixed", systemImage: "doc", isEnabled: enabled, shortcut: key
            ) { ran.ids.append(id ?? "fixed") }
        }
        return PopoverMenuContent(
            header: "File",
            items: [
                item("files.open", "↵"), item("files.showInFinder", "⌘↵"), item("files.share", nil),
                item("files.paste", "⇧⌘V"), item(nil, "⌘E"), item("files.off", "⌘Y", enabled: false)
            ])
    }

    private static func keys(_ keymap: PaletteKeymap) -> [String?] {
        keymap.applied(to: menu()).items.map(\.shortcut)
    }

    private func run(_ label: String, _ keymap: PaletteKeymap) -> [String]? {
        let ran = Ran()
        switch keymap.resolve(label, in: Self.menu(ran)) {
        case .run(let item): item.action()
        case .taken: return []
        case .unchanged: return nil
        }
        return ran.ids
    }

    @Test func withoutChangesEveryKeyIsLeftToThePalette() {
        for label in ["↵", "⌘↵", "⇧⌘V", "⌘E", "⌘J"] { #expect(run(label, PaletteKeymap([:])) == nil) }
        #expect(Self.keys(PaletteKeymap([:])) == ["↵", "⌘↵", nil, "⇧⌘V", "⌘E", "⌘Y"])
    }

    @Test func returnCanPasteAndOpenTakesTheKeyPasteHad() {
        let keymap = PaletteKeymap([:]).assigning(Self.returnKey, to: "files.paste", in: Self.menu())
        #expect(Self.keys(keymap) == ["⇧⌘V", "⌘↵", nil, "↵", "⌘E", "⌘Y"])
        #expect(run("↵", keymap) == ["files.paste"])
        #expect(run("⇧⌘V", keymap) == ["files.open"])
        #expect(run("⌘↵", keymap) == nil, "an untouched key keeps its built-in path")
    }

    @Test func aKeyTakenByAnActionThatHadNoneAnswersToNothingElse() throws {
        let key = try #require(KeyShortcut(menuLabel: "⇧⌘V"))
        let keymap = PaletteKeymap([:]).assigning(key, to: "files.share", in: Self.menu())
        #expect(Self.keys(keymap) == ["↵", "⌘↵", "⇧⌘V", nil, "⌘E", "⌘Y"])
        #expect(run("⇧⌘V", keymap) == ["files.share"])
    }

    @Test func anOldKeyStopsWorkingOnceItsActionMoved() throws {
        let key = try #require(KeyShortcut(menuLabel: "⌘J"))
        let keymap = PaletteKeymap([:]).assigning(key, to: "files.paste", in: Self.menu())
        #expect(run("⌘J", keymap) == ["files.paste"])
        #expect(run("⇧⌘V", keymap) == [], "taken, so the built-in paste must not run")
    }

    @Test func givingAnActionItsBuiltInKeyStoresNothing() throws {
        let key = try #require(KeyShortcut(menuLabel: "⇧⌘V"))
        #expect(PaletteKeymap([:]).assigning(key, to: "files.paste", in: Self.menu()).shortcuts.isEmpty)
    }

    @Test func resettingOneSideOfASwapRestoresBoth() {
        let swapped = PaletteKeymap([:]).assigning(Self.returnKey, to: "files.paste", in: Self.menu())
        #expect(swapped.resetting("files.paste", in: Self.menu()).shortcuts.isEmpty)
        #expect(swapped.resetting("files.open", in: Self.menu()).shortcuts.isEmpty)
    }

    @Test func aDisabledActionDoesNotRunFromItsNewKey() throws {
        let key = try #require(KeyShortcut(menuLabel: "⌘J"))
        #expect(PaletteKeymap(["files.off": key]).resolve("⌘J", in: Self.menu()).isRun == false)
    }

    // MARK: Keys

    @Test(arguments: ["↵", "⌘↵", "⌃⌥⇧⌘↵", "⇧⌘V", "⌃X", "⌥⌘↑", "⌘.", "F5", "⌘1"])
    func aMenuLabelReadsBackAsItsKey(_ label: String) throws {
        #expect(try #require(KeyShortcut(menuLabel: label)).menuLabel == label)
    }

    @Test(arguments: ["⌘K", "⌘C", "⌘V", "⌘,", "⌃N", "A", "⇧A", "⌥A", "⇥", "esc", "↑", "⌘⌫"])
    func keysThePaletteNeedsAreRefused(_ label: String) throws {
        #expect(!PaletteKeymap.accepts(try #require(KeyShortcut(menuLabel: label))))
    }

    @Test(arguments: ["↵", "⌥↵", "⇧⌘V", "⌃X", "⌘J", "F5", "⌘."])
    func keysAnActionCanHaveAreAccepted(_ label: String) throws {
        #expect(PaletteKeymap.accepts(try #require(KeyShortcut(menuLabel: label))))
    }

    // MARK: Storage

    @Test func changedKeysSurviveARelaunchAndTheSettingsFile() throws {
        let scratch = try ScratchDefaults("action-keys")
        let settings = AppSettings(defaults: scratch.defaults, domain: scratch.name)
        let (hotKeys, _) = HotKeyDispatchTests.manager(on: scratch.defaults)
        let binding = HotKeySettingsFile(hotKeys: hotKeys).actionKeysBinding(
            for: .actionShortcuts, settings: settings)
        let json = SettingsFileJSON.object([
            "files.open": .string("shift+cmd+v"), "files.paste": .string("return")
        ])
        #expect(binding.write(json).isEmpty)
        #expect(settings.actionShortcuts["files.paste"] == Self.returnKey)
        #expect(binding.read() == json)
        #expect(
            AppSettings(defaults: scratch.defaults, domain: scratch.name).actionShortcuts
                == settings.actionShortcuts)
    }

    @Test(arguments: ["cmd+k", "a", "nonsense", "double-tap f5"])
    func aKeyTheFileCannotUseIsReportedAndLeftOut(_ text: String) throws {
        let scratch = try ScratchDefaults("action-keys-invalid")
        let settings = AppSettings(defaults: scratch.defaults, domain: scratch.name)
        let (hotKeys, _) = HotKeyDispatchTests.manager(on: scratch.defaults)
        let binding = HotKeySettingsFile(hotKeys: hotKeys).actionKeysBinding(
            for: .actionShortcuts, settings: settings)
        #expect(binding.write(.object(["files.paste": .string(text)])).count == 1)
        #expect(settings.actionShortcuts.isEmpty)
    }

    // MARK: Editor

    @Test func theEditorListsEveryChangeableAction() throws {
        let scratch = try ScratchDefaults("action-keys-editor")
        let settings = AppSettings(defaults: scratch.defaults, domain: scratch.name)
        settings.actionShortcuts =
            PaletteKeymap([:]).assigning(Self.returnKey, to: "files.paste", in: Self.menu()).shortcuts
        let (hotKeys, _) = HotKeyDispatchTests.manager(on: scratch.defaults)
        let host = NSHostingView(
            rootView: ActionKeysEditor(menu: Self.menu()) {}
                .padding(Theme.Spacing.dialogInset)
                .frame(width: Theme.Size.shortcutEditorWindow.width)
                .environment(settings).environment(hotKeys)
                .background(Color(nsColor: .windowBackgroundColor)))
        host.frame.size = host.fittingSize
        let window = NSWindow(
            contentRect: host.frame, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width <= Theme.Size.shortcutEditorWindow.width)
        let image = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: image)
        Attachment.record(
            try #require(image.representation(using: .png, properties: [:])), named: "Action keys.png")
    }
}

private extension PaletteKeymap.Resolution {
    var isRun: Bool {
        if case .run = self { return true }
        return false
    }
}
