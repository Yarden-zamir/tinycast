import SwiftUI

@MainActor
enum AppActionsMenu {
    static func content(
        app: AppEntry, searchQuery: String, core: AppCore, running: Bool,
        favorites: FavoriteActions, onResetRanking: @escaping () -> Void,
        onHideFromSearch: @escaping () -> Void
    ) -> PopoverMenuContent {
        var items = leadingItems(app: app, searchQuery: searchQuery, core: core)
        // A query-driven row lives only for its query, so no preference could outlive it.
        let isPersistent = !CommandCatalog.isQueryDriven(app)
        if isPersistent { items.append(contentsOf: favorites.items) }
        if let shortcut = core.actionShortcuts.menuItem(for: app.bindableAction) { items.append(shortcut) }
        if let deepLink = core.launcherCoordinator.deepLink(for: app) {
            items.append(
                PopoverMenuItem(
                    id: "launcher.copyDeeplink", title: String(localized: "Copy Deeplink"),
                    systemImage: "link", shortcut: "⇧⌘C"
                ) {
                    core.launcherCoordinator.copyDeepLink(deepLink)
                })
        }
        if core.launcherRanking.hasRanking(for: app.preferenceKey) {
            items.append(
                PopoverMenuItem(
                    id: "launcher.resetRanking", title: String(localized: "Reset Ranking"),
                    systemImage: "arrow.counterclockwise"
                ) {
                    onResetRanking()
                })
        }
        // These carry their own Show in root search switch rather than a pane checkbox.
        let hidesFromRoot = app.kind == .quicklink || app.kind == .customCommand
        if isPersistent, app.canHideFromSearch || hidesFromRoot {
            let title =
                hidesFromRoot
                ? String(localized: "Hide from Root Search") : String(localized: "Hide from Search")
            items.append(
                PopoverMenuItem(
                    id: "launcher.hide", title: title, systemImage: "eye.slash", shortcut: "⇧⌘H",
                    action: onHideFromSearch))
        }
        if running, app.kind == .application {
            items.append(
                PopoverMenuItem(
                    id: "launcher.restart", title: String(localized: "Restart Application"),
                    systemImage: "arrow.clockwise",
                    startsSection: true, shortcut: "⌘R"
                ) {
                    core.launcherCoordinator.restart(app)
                })
            items.append(
                PopoverMenuItem(
                    id: "launcher.quit", title: String(localized: "Quit Application"), systemImage: "power",
                    shortcut: "⌃⇧Q"
                ) {
                    core.launcherCoordinator.quit(app)
                })
            items.append(
                PopoverMenuItem(
                    id: "launcher.forceQuit", title: String(localized: "Force Quit Application"),
                    systemImage: "xmark.circle",
                    shortcut: "⌃⌥⇧Q"
                ) {
                    core.launcherCoordinator.quit(app, force: true)
                })
        }
        if app.kind == .quicklink, let quicklink = core.quicklinks.quicklink(entryID: app.id) {
            items.append(
                PopoverMenuItem(
                    id: "quicklinks.copyLink", title: String(localized: "Copy Link"),
                    systemImage: "doc.on.clipboard",
                    startsSection: true, shortcut: "⌃⌘C"
                ) {
                    core.quicklinkCoordinator.copyQuicklink(id: quicklink.id)
                })
            items.append(
                PopoverMenuItem(
                    id: "quicklinks.edit", title: String(localized: "Edit Quicklink"), systemImage: "pencil",
                    shortcut: "⌘E"
                ) {
                    core.quicklinkCoordinator.editQuicklink(quicklink)
                })
        }
        if app.kind == .extensionCommand {
            if core.extensions.isBackgroundSchedulable(for: app) {
                let enabled = core.extensions.isBackgroundEnabled(for: app)
                items.append(
                    PopoverMenuItem(
                        id: "launcher.toggleBackground",
                        title: enabled
                            ? String(localized: "Disable Background Refresh")
                            : String(localized: "Enable Background Refresh"),
                        systemImage: enabled ? "pause.circle" : "play.circle", startsSection: true
                    ) {
                        core.extensions.toggleBackgroundRefresh(for: app)
                    })
                if enabled {
                    items.append(
                        PopoverMenuItem(
                            id: "launcher.refresh", title: String(localized: "Refresh Now"),
                            systemImage: "arrow.clockwise"
                        ) {
                            core.extensions.refreshNow(app)
                        })
                }
            }
            items.append(
                PopoverMenuItem(
                    id: "launcher.configureExtension", title: String(localized: "Configure Extension"),
                    systemImage: "slider.horizontal.3",
                    startsSection: true
                ) {
                    core.extensionCoordinator.showExtensionSettings(for: app)
                })
            items.append(
                PopoverMenuItem(
                    id: "launcher.uninstallExtension", title: String(localized: "Uninstall Extension"),
                    systemImage: "trash",
                    isDestructive: true
                ) {
                    core.extensionCoordinator.confirmUninstall(app)
                })
        }
        return PopoverMenuContent(header: app.name, items: items)
    }

    private static func leadingItems(
        app: AppEntry, searchQuery: String, core: AppCore
    ) -> [PopoverMenuItem] {
        if app.kind == .customCommand, let command = core.customCommands.command(entryID: app.id) {
            return CustomCommandActionsMenu.leadingItems(
                command: command, coordinator: core.customCommandCoordinator
            ) {
                core.launcherCoordinator.launch(app, searchQuery: searchQuery)
            }
        }
        let primarySymbol =
            switch app.kind {
            case .application, .command, .extensionCommand: "list.dash.header.rectangle"
            default: "list.bullet.rectangle"
            }
        var items = [
            PopoverMenuItem(
                id: "launcher.open", title: app.kind.descriptor.openVerb.resolved(),
                systemImage: primarySymbol,
                shortcut: "↵"
            ) { core.launcherCoordinator.launch(app, searchQuery: searchQuery) }
        ]
        if app.kind == .snippet, let id = StoredSnippet.id(fromEntryID: app.id),
            let record = core.snippetsStore.record(id: id)
        {
            items.append(
                PopoverMenuItem(
                    id: "snippets.edit", title: String(localized: "Edit Snippet"), systemImage: "pencil",
                    shortcut: "⌘E"
                ) {
                    core.snippetCoordinator.editSnippet(record)
                })
        }
        if app.canRevealInFinder {
            items.append(
                PopoverMenuItem(
                    id: "launcher.showInFinder", title: String(localized: "Show in Finder"),
                    systemImage: "folder", shortcut: "⌘↵"
                ) {
                    core.launcherCoordinator.showInFinder(app)
                })
        }
        return items
    }
}
