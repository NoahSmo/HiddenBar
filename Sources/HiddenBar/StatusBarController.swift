import AppKit
import Combine
import HiddenBarCore

/// Deux items dans la barre des menus :
///  - `toggleItem`    : le chevron cliquable (le plus à droite)
///  - `separatorItem` : la barre « | ». Tout ce qui est à sa GAUCHE est caché.
///
/// Replié, le séparateur est élargi : tout ce qui est à sa gauche ne tient plus
/// dans la barre et disparaît. Déplié, il revient à sa largeur normale.
///
/// Sur macOS 27, élargir le séparateur fait apparaître le bouton « « » de macOS. Avec
/// l'autorisation Accessibilité, on lit plutôt quelles apps sont à sa gauche et
/// `SystemHider` demande à macOS de les retirer. Sans autorisation, on ne cache rien :
/// le séparateur ne s'élargit que si cette méthode n'existe pas.
@MainActor
final class StatusBarController: NSObject {
    private let toggleItem: NSStatusItem
    private let separatorItem: NSStatusItem

    private let settings = Settings()
    private let updateChecker = UpdateChecker()
    private let systemHider = SystemHider()
    /// Apps à gauche du séparateur, cachées par macOS jusqu'au prochain dépliage.
    private var hiddenApps: Set<String> = []
    private lazy var settingsWindow = SettingsWindow(settings: settings, needsAccess: systemHider.isAvailable)
    private lazy var hotKey = HotKey { [weak self] in self?.toggle() }

    private var autoHideTimer: Timer?
    private var subscriptions: Set<AnyCancellable> = []
    private var isCollapsed = false

    /// Mise en page en cours ; annulée par le clic suivant.
    private var layoutTask: Task<Void, Never>?
    private var expandedSince = Date()
    /// Écran pour lequel le séparateur a été dimensionné.
    private var layoutScreenFrame: CGRect?
    /// Temps que met la barre des menus à replacer les items.
    private static let settleTime: TimeInterval = 0.8

    override init() {
        // Créé en premier → placé le plus à droite.
        // Ne pas changer les autosaveName : l'utilisateur perdrait ses réglages.
        toggleItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        toggleItem.autosaveName = "hiddenbar_toggle"
        separatorItem = NSStatusBar.system.statusItem(withLength: CollapseLayout.expandedLength)
        separatorItem.autosaveName = "hiddenbar_separator_v3"
        super.init()

        // `isVisible` est persisté : on garantit que le chevron est toujours là.
        toggleItem.isVisible = true
        separatorItem.isVisible = true

        toggleItem.button?.target = self
        toggleItem.button?.action = #selector(toggleClicked)
        toggleItem.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        separatorItem.button?.imageScaling = .scaleProportionallyDown
        updateAppearance()

        observeScreens()
        observeSettings()
        if settings.hideAtLaunch { collapseWhenReady() }
        updateChecker.startAutomaticChecks()
    }

    // MARK: - Cacher / afficher

    func toggle() {
        isCollapsed ? expand() : collapse()
    }

    private var usesSystemHider: Bool { systemHider.isAvailable }

    private var needsAccess: Bool { usesSystemHider && !MenuBarIcons.canRead }

    func collapse() {
        guard !needsAccess else { return MenuBarIcons.requestAccess() }
        guard separatorIsLeftOfToggle else { return explainWrongOrder() }
        autoHideTimer?.invalidate()
        isCollapsed = true
        updateAppearance()
        usesSystemHider ? startSystemHiding() : startCollapsedLayout()
    }

    private func startSystemHiding() {
        layoutTask?.cancel()
        layoutTask = Task { [weak self] in
            // Annulée : un clic plus récent a pris le relais.
            try? await self?.hideIconsLeftOfSeparator()
        }
    }

    private func hideIconsLeftOfSeparator() async throws {
        // Les icônes viennent peut-être de réapparaître : attendre leur vraie position.
        try await sleep(Self.settleTime - Date().timeIntervalSince(expandedSince))
        guard let separatorMaxX = separatorItem.button?.window?.frame.maxX else { return }
        let found = await MenuBarIcons.apps(leftOf: separatorMaxX)
        try Task.checkCancellation()
        // Les apps déjà cachées n'ont plus de position fiable : on les garde.
        hiddenApps.formUnion(found)
        NSLog("HiddenBar: %ld app(s) left of the separator", hiddenApps.count)
        hideWithSystem()
    }

    private func hideWithSystem() {
        // Rien à gauche : inutile d'imposer les limites de macOS (horloge, etc.).
        guard !hiddenApps.isEmpty else { return }
        systemHider.hide(hiddenApps) { [weak self] accepted in
            guard let self, !accepted else { return }
            self.expand()
            self.showAlert(L("refused.title"), L("refused.detail"))
        }
    }

    /// L'autorisation Accessibilité vient de changer : on passe à la bonne méthode.
    private func accessChanged() {
        settings.canReadIcons = MenuBarIcons.canRead
        guard usesSystemHider else { return }
        // Accordée : on cache tout de suite. Retirée : on réaffiche tout.
        expand()
        if !needsAccess, separatorIsLeftOfToggle { collapse() }
    }

    func expand() {
        layoutTask?.cancel()
        systemHider.showAll()
        if !hiddenApps.isEmpty { expandedSince = Date() }
        hiddenApps = []
        isCollapsed = false
        resetSeparator()
        updateAppearance()
        scheduleAutoHide()
    }

    /// Au démarrage, la barre met un moment à placer nos items (surtout à l'ouverture
    /// de session) : on attend que les positions soient connues.
    private func collapseWhenReady(attemptsLeft: Int = 20) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            // Pas de demande d'autorisation sans action de l'utilisateur.
            guard let self, !self.isCollapsed, !self.needsAccess else { return }
            if self.separatorIsLeftOfToggle {
                self.collapse()
            } else if attemptsLeft > 0 {
                self.collapseWhenReady(attemptsLeft: attemptsLeft - 1)
            }
        }
    }

    private func resetSeparator() {
        guard separatorItem.length != CollapseLayout.expandedLength else { return }
        separatorItem.length = CollapseLayout.expandedLength
        expandedSince = Date()
    }

    private func startCollapsedLayout() {
        layoutTask?.cancel()
        guard #available(macOS 27, *) else {
            separatorItem.length = CollapseLayout.legacyCollapsedLength
            return
        }
        layoutTask = Task { [weak self] in
            // Annulée : un clic plus récent a pris le relais.
            try? await self?.layOutCollapsed()
        }
    }

    /// Essaie les largeurs proposées jusqu'à ce que la barre des menus bouge vraiment.
    private func layOutCollapsed() async throws {
        // Les positions doivent être celles de la barre dépliée et stabilisée.
        resetSeparator()
        try await sleep(Self.settleTime - Date().timeIntervalSince(expandedSince))

        guard let screen = NSScreen.main, let window = separatorItem.button?.window else { return }
        layoutScreenFrame = screen.frame
        let start = window.frame
        let lengths = CollapseLayout.collapsedLengths(
            screenWidth: screen.frame.width,
            separatorMaxX: start.maxX,
            notchMaxX: screen.auxiliaryTopRightArea?.minX
        )
        for length in lengths {
            separatorItem.length = length
            let deadline = Date().addingTimeInterval(Self.settleTime)
            while Date() < deadline {
                try await sleep(0.05)
                if window.frame.minX < start.minX - 1 { return }
            }
            // Refusée : on repart d'un état propre avant d'essayer plus étroit.
            resetSeparator()
            try await sleep(0.2)
        }
        // Rien n'a bougé : le séparateur est déjà hors de la barre, donc les icônes à sa
        // gauche aussi. On garde la plus petite largeur au cas où de la place se libère.
        if let smallest = lengths.last { separatorItem.length = smallest }
    }

    private func sleep(_ seconds: TimeInterval) async throws {
        try Task.checkCancellation()
        if seconds > 0 { try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
    }

    /// Séparateur à DROITE du chevron : l'élargir cacherait le chevron lui-même.
    private var separatorIsLeftOfToggle: Bool {
        guard let toggleX = toggleItem.button?.window?.frame.maxX,
              let separatorX = separatorItem.button?.window?.frame.maxX
        else { return false }
        // Égal : barre pleine, macOS empile les items qui débordent au même endroit.
        return separatorX <= toggleX
    }

    // MARK: - Masquage automatique

    private func scheduleAutoHide() {
        autoHideTimer?.invalidate()
        guard !isCollapsed, settings.autoHideDelay > 0 else { return }
        autoHideTimer = Timer.scheduledTimer(
            withTimeInterval: TimeInterval(settings.autoHideDelay), repeats: false
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.autoHide() }
        }
    }

    private func autoHide() {
        // Séparateur mal placé : ne pas ouvrir d'alerte sans action de l'utilisateur.
        guard separatorIsLeftOfToggle, !needsAccess else { return }
        // Souris dans la barre : l'utilisateur s'en sert, on attend encore un délai.
        mouseIsInMenuBar ? scheduleAutoHide() : collapse()
    }

    private var mouseIsInMenuBar: Bool {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) else { return false }
        let barHeight = max(NSStatusBar.system.thickness, screen.safeAreaInsets.top)
        return mouse.y >= screen.frame.maxY - barHeight
    }

    // MARK: - Observateurs

    private func observeScreens() {
        let workspace = NSWorkspace.shared.notificationCenter
        Publishers.MergeMany(
            NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification),
            workspace.publisher(for: NSWorkspace.didActivateApplicationNotification),
            workspace.publisher(for: NSWorkspace.activeSpaceDidChangeNotification),
            workspace.publisher(for: NSWorkspace.didWakeNotification)
        )
        .debounce(for: .milliseconds(200), scheduler: DispatchQueue.main)
        .sink { [weak self] _ in
            // Chaque écran a ses propres limites : on ne recalcule que s'il a changé.
            guard let self, self.isCollapsed, !self.usesSystemHider, NSScreen.main?.frame != self.layoutScreenFrame else { return }
            self.startCollapsedLayout()
        }
        .store(in: &subscriptions)

        // Une app lancée pendant que tout est caché doit être ajoutée aux apps autorisées.
        workspace.publisher(for: NSWorkspace.didLaunchApplicationNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.isCollapsed, self.usesSystemHider else { return }
                self.hideWithSystem()
                // Son icône met un moment à arriver ; elle est peut-être à gauche.
                self.expandedSince = Date().addingTimeInterval(1)
                self.startSystemHiding()
            }
            .store(in: &subscriptions)

        // macOS prévient juste avant que le changement d'autorisation soit effectif.
        DistributedNotificationCenter.default().publisher(for: Notification.Name("com.apple.accessibility.api"))
            .debounce(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, self.settings.canReadIcons != MenuBarIcons.canRead else { return }
                self.accessChanged()
            }
            .store(in: &subscriptions)
    }

    private func observeSettings() {
        // @Published émet avant la modification : on passe au tour de boucle suivant.
        settings.$autoHideDelay.dropFirst().receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.scheduleAutoHide() }
            .store(in: &subscriptions)
        settings.$shortcutEnabled.receive(on: DispatchQueue.main)
            .sink { [weak self] enabled in
                guard let self else { return }
                self.settings.shortcutUnavailable = !self.hotKey.setEnabled(enabled)
            }
            .store(in: &subscriptions)
    }

    // MARK: - Apparence

    private func updateAppearance() {
        let label = L(isCollapsed ? "toggle.show" : "toggle.hide")
        toggleItem.button?.image = NSImage(
            systemSymbolName: isCollapsed ? "chevron.left" : "chevron.right", accessibilityDescription: label
        )
        toggleItem.button?.toolTip = label
        // On change l'image plutôt que alphaValue : macOS 27 ne rafraîchit pas
        // toujours le rendu d'un item sur un simple changement d'opacité.
        separatorItem.button?.image = isCollapsed ? nil : NSImage(
            systemSymbolName: "poweron", accessibilityDescription: L("separator")
        )
    }

    // MARK: - Clics et menu

    @objc private func toggleClicked() {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            toggle()
        }
    }

    private func showMenu() {
        settings.refreshLoginStatus()
        let menu = NSMenu()
        menu.addItem(item(L(isCollapsed ? "toggle.show" : "toggle.hide"), #selector(toggleFromMenu)))
        menu.addItem(.separator())
        let login = item(L("settings.login"), #selector(toggleLaunchAtLogin))
        login.state = settings.launchAtLogin ? .on : .off
        menu.addItem(login)
        menu.addItem(item(L("menu.settings"), #selector(showSettings), key: ","))
        if let update = updateChecker.availableUpdate {
            menu.addItem(item(L("menu.updateAvailable", update.version), #selector(openUpdate)))
        } else {
            menu.addItem(item(L("menu.checkUpdates"), #selector(checkForUpdates)))
        }
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: L("menu.quit"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        // Affiche le menu sous le chevron, puis le détache pour que le clic gauche reste un toggle.
        toggleItem.menu = menu
        toggleItem.button?.performClick(nil)
        toggleItem.menu = nil
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
        item.target = self
        return item
    }

    @objc private func toggleFromMenu() { toggle() }

    @objc func showSettings() { settingsWindow.show() }

    @objc private func toggleLaunchAtLogin() { settings.setLaunchAtLogin(!settings.launchAtLogin) }

    @objc private func openUpdate() { updateChecker.openReleasePage() }

    @objc private func checkForUpdates() {
        Task {
            guard await updateChecker.check() else {
                showAlert(L("update.failed"), L("update.failed.detail"))
                return
            }
            guard let update = updateChecker.availableUpdate else {
                showAlert(L("update.none"), L("update.version", updateChecker.currentVersion))
                return
            }
            let response = showAlert(
                L("update.available", update.version),
                L("update.available.detail", updateChecker.currentVersion),
                buttons: [L("update.download"), L("update.later")]
            )
            if response == .alertFirstButtonReturn { updateChecker.openReleasePage() }
        }
    }

    private func explainWrongOrder() {
        showAlert(L("order.title"), L("order.detail"))
    }

    @discardableResult
    private func showAlert(_ title: String, _ detail: String, buttons: [String] = []) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        buttons.forEach { alert.addButton(withTitle: $0) }
        NSApp.activate(ignoringOtherApps: true)
        return alert.runModal()
    }
}
