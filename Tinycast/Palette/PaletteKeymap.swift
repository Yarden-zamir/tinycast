import Carbon.HIToolbox
import Foundation

/// The user's own keys for palette actions, by action id. An id missing here keeps its built-in key.
@MainActor
struct PaletteKeymap {
    /// What a key press means in the menu of the selected row.
    enum Resolution {
        case run(PopoverMenuItem)
        /// The key belonged to an action that now has another one, so nothing may answer to it.
        case taken
        /// Nothing about this key was changed; the palette handles it as always.
        case unchanged
    }

    /// The app's one keymap; a closure, so an edit re-renders every open menu.
    static var current: () -> [String: KeyShortcut] = { [:] }
    /// Opens the editor for a menu's actions. Set by `AppCore`; nil hides the row that offers it.
    static var edit: ((PopoverMenuContent) -> Void)?

    var shortcuts: [String: KeyShortcut]

    init(_ shortcuts: [String: KeyShortcut] = Self.current()) {
        self.shortcuts = shortcuts
    }

    /// The menu with every key the user moved, and none left on the action it was taken from.
    func applied(to content: PopoverMenuContent) -> PopoverMenuContent {
        let taken = Set(content.items.compactMap { item in item.id.flatMap { shortcuts[$0]?.menuLabel } })
        let items = content.items.map { item in
            var item = item
            if let label = item.id.flatMap({ shortcuts[$0]?.menuLabel }) {
                item.shortcut = label
            } else if let label = item.shortcut, taken.contains(label) {
                item.shortcut = nil
            }
            return item
        }
        return PopoverMenuContent(header: content.header, items: items)
    }

    func resolve(_ label: String, in content: PopoverMenuContent) -> Resolution {
        let applied = applied(to: content)
        for (built, item) in zip(content.items, applied.items)
        where item.shortcut == label && built.shortcut != label && item.isSelectable {
            return .run(item)
        }
        let wasMoved = zip(content.items, applied.items).contains {
            $0.shortcut == label && $1.shortcut != label
        }
        return wasMoved ? .taken : .unchanged
    }

    /// Gives `id` a key. An action that had it takes the old key of `id`, so none loses its place.
    func assigning(_ shortcut: KeyShortcut, to id: String, in content: PopoverMenuContent) -> PaletteKeymap {
        var next = self
        let before = applied(to: content)
        let previous = before.items.first { $0.id == id }?.shortcut
        let owner = before.items.first { $0.id != id && $0.shortcut == shortcut.menuLabel }
        next.set(shortcut, for: id, in: content)
        if let owner = owner?.id, let previous = previous.flatMap(KeyShortcut.init(menuLabel:)) {
            next.set(previous, for: owner, in: content)
        }
        return next
    }

    /// Back to the built-in key; whoever holds that key now goes back to its own too.
    func resetting(_ id: String, in content: PopoverMenuContent) -> PaletteKeymap {
        var next = self
        next.shortcuts[id] = nil
        guard let label = content.items.first(where: { $0.id == id })?.shortcut else { return next }
        for item in content.items {
            if let other = item.id, next.shortcuts[other]?.menuLabel == label { next.shortcuts[other] = nil }
        }
        return next
    }

    private mutating func set(_ shortcut: KeyShortcut, for id: String, in content: PopoverMenuContent) {
        let builtIn = content.items.first { $0.id == id }?.shortcut
        shortcuts[id] = shortcut.menuLabel == builtIn ? nil : shortcut
    }

    /// Keys the palette needs for itself, or that would type into the search field.
    static func accepts(_ shortcut: KeyShortcut) -> Bool {
        let flags = shortcut.modifierFlags
        if shortcut.carbonKeyCode == kVK_Return { return true }
        if KeyShortcut.isFunctionKey(shortcut.carbonKeyCode) { return true }
        guard !flags.isDisjoint(with: [.command, .control]) else { return false }
        let own: Set<String> = [
            "⌘A", "⌘C", "⌘V", "⌘X", "⌘Z", "⇧⌘Z", "⌘K", "⌘P", "⌘Q", "⌘W", "⌘,", "⌃N", "⌃P", "⌃F", "⌃B"
        ]
        let navigation = [
            kVK_Escape, kVK_Tab, kVK_Space, kVK_Delete, kVK_ForwardDelete, kVK_UpArrow, kVK_DownArrow
        ]
        return !own.contains(shortcut.menuLabel) && !navigation.contains(shortcut.carbonKeyCode)
    }
}

extension PopoverMenuContent {
    /// The user's keys, plus the row that edits them when this menu has actions they can change.
    @MainActor func keyed() -> PopoverMenuContent {
        let applied = PaletteKeymap().applied(to: self)
        guard let edit = PaletteKeymap.edit, items.contains(where: { $0.id != nil }) else { return applied }
        let row = PopoverMenuItem(
            title: String(localized: "Change Action Keys…"), systemImage: "command", startsSection: true
        ) { edit(self) }
        return PopoverMenuContent(header: header, items: applied.items + [row])
    }
}
