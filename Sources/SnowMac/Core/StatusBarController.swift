import AppKit
import ServiceManagement

/// NSStatusItem with the SnowMac menu: intensity, snowplow, wallpapers, reset, quit.
final class StatusBarController: NSObject, NSMenuDelegate {
    private let settings: SettingsStore
    private let overlayManager: OverlayManager
    private weak var windowTracker: WindowTracker?
    private let statusItem: NSStatusItem
    private let wallpaperManager = WallpaperManager.shared

    private var intensityMenuItems: [SnowIntensity: NSMenuItem] = [:]
    private var countdownItem: NSMenuItem!
    private var launchAtLoginItem: NSMenuItem!
    private var displayMenu: NSMenu!
    private var permissionItem: NSMenuItem!
    private var diagnosticsItem: NSMenuItem!

    init(settings: SettingsStore, overlayManager: OverlayManager, windowTracker: WindowTracker) {
        self.settings = settings
        self.overlayManager = overlayManager
        self.windowTracker = windowTracker
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        super.init()

        if let button = statusItem.button {
            button.title = "❄️"
        }

        let menu = buildMenu()
        menu.delegate = self
        statusItem.menu = menu
        updateCountdown()
    }

    func menuWillOpen(_ menu: NSMenu) {
        if menu === displayMenu {
            rebuildDisplayMenu()
            return
        }
        updateCountdown()
        launchAtLoginItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        // Only shown once WindowTracker's heuristic actually flags Screen
        // Recording access as restricted — see WindowTracker.windowInfoRestricted.
        permissionItem.isHidden = !(windowTracker?.windowInfoRestricted ?? false)
    }

    /// Rebuilt on every open (not cached) so hotplugged displays appear
    /// immediately, same rationale as updateCountdown() above.
    private func rebuildDisplayMenu() {
        displayMenu.removeAllItems()
        for (index, screen) in NSScreen.screens.enumerated() {
            guard let id = displayID(for: screen) else { continue }
            let name = screen.localizedName
            let item = NSMenuItem(title: name.isEmpty ? "디스플레이 \(index + 1)" : name, action: #selector(toggleDisplayEnabled(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = NSNumber(value: id)
            item.state = settings.isDisplayEnabled(id) ? .on : .off
            displayMenu.addItem(item)
        }
    }

    private func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        return CGDirectDisplayID(number.uint32Value)
    }

    private func updateCountdown() {
        let calendar = Calendar.current
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)
        let year = calendar.component(.year, from: now)

        var christmas = calendar.date(from: DateComponents(year: year, month: 12, day: 25))!
        if startOfToday > christmas {
            christmas = calendar.date(from: DateComponents(year: year + 1, month: 12, day: 25))!
        }
        let startOfChristmas = calendar.startOfDay(for: christmas)

        if startOfToday == startOfChristmas {
            countdownItem.title = "🎄 메리 크리스마스!"
        } else {
            let days = calendar.dateComponents([.day], from: startOfToday, to: startOfChristmas).day ?? 0
            countdownItem.title = "🎄 크리스마스까지 D-\(days)"
        }
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()

        countdownItem = NSMenuItem(title: "🎄 크리스마스까지 D-?", action: nil, keyEquivalent: "")
        countdownItem.isEnabled = false
        menu.addItem(countdownItem)

        menu.addItem(.separator())

        let intensityMenu = NSMenu()
        for intensity in SnowIntensity.allCases {
            let item = NSMenuItem(title: intensity.rawValue, action: #selector(selectIntensity(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = intensity
            item.state = (settings.intensity == intensity) ? .on : .off
            intensityMenuItems[intensity] = item
            intensityMenu.addItem(item)
        }
        intensityMenu.addItem(.separator())
        let blizzardItem = NSMenuItem(title: "블리자드", action: #selector(triggerBlizzard), keyEquivalent: "")
        blizzardItem.target = self
        intensityMenu.addItem(blizzardItem)

        let intensityItem = NSMenuItem(title: "눈 양", action: nil, keyEquivalent: "")
        menu.setSubmenu(intensityMenu, for: intensityItem)
        menu.addItem(intensityItem)

        let plowItem = NSMenuItem(title: "제설차 부르기", action: #selector(summonSnowplow), keyEquivalent: "")
        plowItem.target = self
        menu.addItem(plowItem)

        let sweeperItem = NSMenuItem(title: "영서 소환", action: #selector(summonSweeper), keyEquivalent: "")
        sweeperItem.target = self
        menu.addItem(sweeperItem)

        let snowmanBuildItem = NSMenuItem(title: "영서에게 눈사람 부탁", action: #selector(requestSnowmanBuild), keyEquivalent: "")
        snowmanBuildItem.target = self
        menu.addItem(snowmanBuildItem)

        menu.addItem(.separator())

        let displayMenu = NSMenu()
        displayMenu.delegate = self
        self.displayMenu = displayMenu
        let displayItem = NSMenuItem(title: "눈 내릴 화면", action: nil, keyEquivalent: "")
        menu.setSubmenu(displayMenu, for: displayItem)
        menu.addItem(displayItem)

        let wallpaperMenu = NSMenu()
        for i in 1...wallpaperManager.wallpaperCount {
            let item = NSMenuItem(title: "겨울 배경 \(i)", action: #selector(selectWallpaper(_:)), keyEquivalent: "")
            item.target = self
            item.tag = i - 1
            wallpaperMenu.addItem(item)
        }
        let wallpaperItem = NSMenuItem(title: "배경화면", action: nil, keyEquivalent: "")
        menu.setSubmenu(wallpaperMenu, for: wallpaperItem)
        menu.addItem(wallpaperItem)

        let restoreWallpaperItem = NSMenuItem(title: "원래 배경화면 복원", action: #selector(restoreOriginalWallpaper), keyEquivalent: "")
        restoreWallpaperItem.target = self
        menu.addItem(restoreWallpaperItem)

        menu.addItem(.separator())

        let snowOnWindowsItem = NSMenuItem(title: "창 위에 눈 쌓기", action: #selector(toggleSnowOnWindows(_:)), keyEquivalent: "")
        snowOnWindowsItem.target = self
        snowOnWindowsItem.state = settings.snowOnWindows ? .on : .off
        menu.addItem(snowOnWindowsItem)

        let snowOnDockItem = NSMenuItem(title: "Dock 위에 눈 쌓기", action: #selector(toggleSnowOnDock(_:)), keyEquivalent: "")
        snowOnDockItem.target = self
        snowOnDockItem.state = settings.snowOnDock ? .on : .off
        menu.addItem(snowOnDockItem)

        // Hidden by default; menuWillOpen reveals this only while
        // WindowTracker.windowInfoRestricted is true.
        permissionItem = NSMenuItem(title: "권한 설정 (창 위 적설)", action: #selector(openScreenRecordingPermission), keyEquivalent: "")
        permissionItem.target = self
        permissionItem.isHidden = true
        menu.addItem(permissionItem)

        menu.addItem(.separator())

        let clearItem = NSMenuItem(title: "눈 모두 치우기", action: #selector(clearAllSnow), keyEquivalent: "")
        clearItem.target = self
        menu.addItem(clearItem)

        let resetItem = NSMenuItem(title: "눈사람 리셋", action: #selector(resetSnowman), keyEquivalent: "")
        resetItem.target = self
        menu.addItem(resetItem)

        menu.addItem(.separator())

        launchAtLoginItem = NSMenuItem(title: "로그인 시 시작", action: #selector(toggleLaunchAtLogin(_:)), keyEquivalent: "")
        launchAtLoginItem.target = self
        launchAtLoginItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        menu.addItem(launchAtLoginItem)

        menu.addItem(.separator())

        diagnosticsItem = NSMenuItem(title: "진단 정보 복사", action: #selector(copyDiagnostics), keyEquivalent: "")
        diagnosticsItem.target = self
        menu.addItem(diagnosticsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "SnowMac 종료", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    @objc private func selectIntensity(_ sender: NSMenuItem) {
        guard let intensity = sender.representedObject as? SnowIntensity else { return }
        settings.intensity = intensity
        for (key, item) in intensityMenuItems {
            item.state = (key == intensity) ? .on : .off
        }
    }

    @objc private func summonSnowplow() {
        overlayManager.summonSnowplow()
    }

    @objc private func triggerBlizzard() {
        overlayManager.triggerBlizzard()
    }

    @objc private func summonSweeper() {
        overlayManager.summonSweeper()
    }

    @objc private func requestSnowmanBuild() {
        overlayManager.requestSnowmanBuild()
    }

    @objc private func selectWallpaper(_ sender: NSMenuItem) {
        wallpaperManager.apply(wallpaperIndex: sender.tag)
    }

    @objc private func restoreOriginalWallpaper() {
        wallpaperManager.restoreOriginalWallpapers()
    }

    @objc private func openScreenRecordingPermission() {
        let alert = NSAlert()
        alert.messageText = "화면 기록 권한"
        alert.informativeText = "창 위에 눈이 쌓이려면 화면 기록 권한이 필요합니다. 권한이 없으면 눈은 화면 바닥에만 쌓입니다. 잠시 후 열리는 시스템 설정에서 SnowMac을 허용해주세요."
        alert.alertStyle = .informational
        alert.runModal()

        // Only prompts the system permission dialog if the user hasn't
        // already decided; if they previously denied it, this is a no-op
        // and System Settings (opened below) is the only way back in.
        CGRequestScreenCaptureAccess()

        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func copyDiagnostics() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(buildDiagnosticsString(), forType: .string)

        diagnosticsItem.title = "진단 정보 복사됨 ✓"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.diagnosticsItem.title = "진단 정보 복사"
        }
    }

    /// App version, OS version, arch, screen layout, per-display enabled
    /// state, per-scene surface counts, and the Screen Recording
    /// restriction heuristic — everything needed to diagnose a remote
    /// "안 돼요" report from one pasted block.
    private func buildDiagnosticsString() -> String {
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let arch: String = {
            #if arch(arm64)
            return "arm64"
            #elseif arch(x86_64)
            return "x86_64"
            #else
            return "unknown"
            #endif
        }()
        let screens = NSScreen.screens.map { "\(Int($0.frame.width))x\(Int($0.frame.height))" }.joined(separator: ", ")
        let displayStates = NSScreen.screens.compactMap { screen -> String? in
            guard let id = displayID(for: screen) else { return nil }
            return "\(id)=\(settings.isDisplayEnabled(id) ? "on" : "off")"
        }.joined(separator: ", ")

        return """
        SnowMac \(appVersion) (\(arch))
        macOS \(ProcessInfo.processInfo.operatingSystemVersionString)
        screens: \(screens.isEmpty ? "(none)" : screens)
        displays enabled: \(displayStates.isEmpty ? "(none)" : displayStates)
        intensity: \(settings.intensity.rawValue)
        windowInfoRestricted: \(windowTracker?.windowInfoRestricted ?? false)
        surfaces: \(overlayManager.surfaceDiagnosticsSummary())
        """
    }

    @objc private func toggleDisplayEnabled(_ sender: NSMenuItem) {
        guard let number = sender.representedObject as? NSNumber else { return }
        let id = CGDirectDisplayID(number.uint32Value)
        let enabled = !settings.isDisplayEnabled(id)
        settings.setDisplay(id, enabled: enabled)
        sender.state = enabled ? .on : .off
    }

    @objc private func toggleSnowOnWindows(_ sender: NSMenuItem) {
        settings.snowOnWindows.toggle()
        sender.state = settings.snowOnWindows ? .on : .off
    }

    @objc private func toggleSnowOnDock(_ sender: NSMenuItem) {
        settings.snowOnDock.toggle()
        sender.state = settings.snowOnDock ? .on : .off
    }

    @objc private func clearAllSnow() {
        overlayManager.clearAccumulatedSnow()
    }

    @objc private func resetSnowman() {
        overlayManager.resetSnowmen()
    }

    @objc private func toggleLaunchAtLogin(_ sender: NSMenuItem) {
        guard Bundle.main.bundlePath.hasPrefix("/Applications/") else {
            showLaunchAtLoginAlert(message: "SnowMac가 응용 프로그램 폴더에 있지 않습니다.\n응용 프로그램 폴더로 옮긴 후 다시 시도해주세요.")
            sender.state = .off
            return
        }

        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            showLaunchAtLoginAlert(message: "로그인 시 시작 설정을 변경하지 못했습니다.\n응용 프로그램 폴더로 옮긴 후 다시 시도해주세요.")
        }
        sender.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
    }

    private func showLaunchAtLoginAlert(message: String) {
        let alert = NSAlert()
        alert.messageText = "로그인 시 시작"
        alert.informativeText = message
        alert.alertStyle = .warning
        alert.runModal()
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
