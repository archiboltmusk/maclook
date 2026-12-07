import AppKit
import AVFoundation
import WebKit
import SwiftUI
import Combine
import ServiceManagement

@MainActor
final class DesktopWallpaperEngine: ObservableObject {
    static let shared = DesktopWallpaperEngine()
    
    private var windows: [CGDirectDisplayID: NSWindow] = [:]
    private var players: [CGDirectDisplayID: AVQueuePlayer] = [:]
    private var loopers: [CGDirectDisplayID: AVPlayerLooper] = [:]
    private var screenCoveredStates: [CGDirectDisplayID: Bool] = [:]
    private var coverMonitor: ScreenCoverMonitor?
    private var shuffleTimer: Timer?
    private var cancellables = Set<AnyCancellable>()
    
    private let preferencesKey = "MacLook.Preferences.v2"
    
    @Published var isManuallyPaused: Bool = false {
        didSet { evaluateAllPlaybackStates() }
    }
    
    @Published var preferences: AppPreferences {
        didSet {
            savePreferences()
            evaluateAllPlaybackStates()
            configureShuffleTimer()
        }
    }
    
    init() {
        if let data = UserDefaults.standard.data(forKey: preferencesKey),
           let decoded = try? JSONDecoder().decode(AppPreferences.self, from: data) {
            self.preferences = decoded
        } else {
            self.preferences = AppPreferences()
        }
        
        setupObservers()
        restoreSavedWallpapers()
        configureShuffleTimer()
    }
    
    func applyVideo(url: URL, to targetDisplayID: CGDirectDisplayID? = nil, isDarkVariant: Bool = false) {
        let targetScreens = NSScreen.screens.filter { screen in
            guard let targetDisplayID else { return true }
            return screen.displayID == targetDisplayID
        }
        
        for screen in targetScreens {
            let key = String(screen.displayID)
            var config = preferences.displayConfigs[key] ?? DisplayWallpaperConfig(lightModePath: url.path)
            config.sourceType = .video
            
            if isDarkVariant {
                config.darkModePath = url.path
            } else {
                config.lightModePath = url.path
            }
            
            preferences.displayConfigs[key] = config
            
            if !preferences.playlistPaths.contains(url.path) {
                preferences.playlistPaths.append(url.path)
            }
            
            configureScreen(screen, config: config)
        }
    }
    
    func applyWebWallpaper(urlString: String, to targetDisplayID: CGDirectDisplayID? = nil) {
        let targetScreens = NSScreen.screens.filter { screen in
            guard let targetDisplayID else { return true }
            return screen.displayID == targetDisplayID
        }
        
        for screen in targetScreens {
            let key = String(screen.displayID)
            var config = preferences.displayConfigs[key] ?? DisplayWallpaperConfig(lightModePath: urlString)
            config.sourceType = .web
            config.lightModePath = urlString
            preferences.displayConfigs[key] = config
            configureScreen(screen, config: config)
        }
    }
    
    func applyMusicReactive(to targetDisplayID: CGDirectDisplayID? = nil) {
        let targetScreens = NSScreen.screens.filter { screen in
            guard let targetDisplayID else { return true }
            return screen.displayID == targetDisplayID
        }
        
        for screen in targetScreens {
            let key = String(screen.displayID)
            var config = preferences.displayConfigs[key] ?? DisplayWallpaperConfig(lightModePath: "music-sync")
            config.sourceType = .musicReactive
            preferences.displayConfigs[key] = config
            configureScreen(screen, config: config)
        }
    }
    
    func updateTransform(displayID: CGDirectDisplayID, zoom: CGFloat, offsetX: CGFloat, offsetY: CGFloat, rate: Float, volume: Float, scaleMode: VideoScaleMode) {
        let key = String(displayID)
        guard var config = preferences.displayConfigs[key] else { return }
        config.zoomScale = zoom
        config.offsetX = offsetX
        config.offsetY = offsetY
        config.playbackRate = rate
        config.volume = volume
        config.scaleMode = scaleMode
        preferences.displayConfigs[key] = config
        
        if let player = players[displayID] {
            player.volume = volume
            player.isMuted = volume <= 0.01
            if shouldPlay(on: displayID) {
                player.rate = rate
            }
        }
        
        if let layer = windows[displayID]?.contentView?.layer as? AVPlayerLayer {
            layer.videoGravity = scaleMode == .fill ? .resizeAspectFill : .resizeAspect
            applyLayerTransform(layer, zoom: zoom, offsetX: offsetX, offsetY: offsetY)
        }
    }
    
    func clearWallpaper(for targetDisplayID: CGDirectDisplayID? = nil) {
        let targetScreens = NSScreen.screens.filter { screen in
            guard let targetDisplayID else { return true }
            return screen.displayID == targetDisplayID
        }
        
        for screen in targetScreens {
            teardownDisplay(screen.displayID)
            preferences.displayConfigs.removeValue(forKey: String(screen.displayID))
        }
    }
    
    func toggleLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            print("Launch at login error: \(error.localizedDescription)")
        }
    }
    
    var isLaunchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }
    
    func restoreSavedWallpapers() {
        for screen in NSScreen.screens {
            let key = String(screen.displayID)
            if let config = preferences.displayConfigs[key] {
                configureScreen(screen, config: config)
            }
        }
    }
    
    private func activePath(for config: DisplayWallpaperConfig) -> String {
        if preferences.autoSwitchDayNight,
           isSystemDarkMode,
           let darkPath = config.darkModePath,
           !darkPath.isEmpty {
            return darkPath
        }
        return config.lightModePath
    }
    
    private var isSystemDarkMode: Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
    
    private func configureScreen(_ screen: NSScreen, config: DisplayWallpaperConfig) {
        let displayID = screen.displayID
        teardownDisplay(displayID)
        
        let window = NSWindow(
            contentRect: screen.frame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        
        window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)))
        window.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        window.ignoresMouseEvents = true
        window.isOpaque = true
        window.backgroundColor = .black
        window.hasShadow = false
        
        switch config.sourceType {
        case .video:
            let path = activePath(for: config)
            guard FileManager.default.fileExists(atPath: path) else { return }
            let url = URL(fileURLWithPath: path)
            
            let asset = AVURLAsset(url: url)
            let item = AVPlayerItem(asset: asset)
            let queuePlayer = AVQueuePlayer()
            queuePlayer.volume = config.volume
            queuePlayer.isMuted = config.volume <= 0.01
            queuePlayer.preventsDisplaySleepDuringVideoPlayback = false
            
            let looper = AVPlayerLooper(player: queuePlayer, templateItem: item)
            let playerLayer = AVPlayerLayer(player: queuePlayer)
            playerLayer.frame = CGRect(origin: .zero, size: screen.frame.size)
            playerLayer.autoresizingMask = [.layerWidthSizable, .layerHeightSizable]
            playerLayer.videoGravity = config.scaleMode == .fill ? .resizeAspectFill : .resizeAspect
            applyLayerTransform(playerLayer, zoom: config.zoomScale, offsetX: config.offsetX, offsetY: config.offsetY)
            
            let hostView = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
            hostView.wantsLayer = true
            hostView.layer = playerLayer
            window.contentView = hostView
            
            players[displayID] = queuePlayer
            loopers[displayID] = looper
            
            if preferences.syncStaticDesktopFrame {
                syncStaticFrame(from: url, for: screen)
            }
            
        case .web:
            let webConfig = WKWebViewConfiguration()
            webConfig.mediaTypesRequiringUserActionForPlayback = []
            let webView = WKWebView(frame: CGRect(origin: .zero, size: screen.frame.size), configuration: webConfig)
            webView.setValue(false, forKey: "drawsBackground")
            if let url = URL(string: config.lightModePath) {
                webView.load(URLRequest(url: url))
            }
            window.contentView = webView
            
        case .musicReactive:
            let hosting = NSHostingView(rootView: MusicGradientOverlayView())
            hosting.frame = CGRect(origin: .zero, size: screen.frame.size)
            window.contentView = hosting
        }
        
        window.alphaValue = 0.0
        window.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.45
            window.animator().alphaValue = 1.0
        }
        
        windows[displayID] = window
        evaluatePlaybackState(for: displayID)
    }
    
    private func applyLayerTransform(_ layer: CALayer, zoom: CGFloat, offsetX: CGFloat, offsetY: CGFloat) {
        var transform = CATransform3DIdentity
        transform = CATransform3DTranslate(transform, offsetX, offsetY, 0)
        transform = CATransform3DScale(transform, zoom, zoom, 1.0)
        layer.transform = transform
    }
    
    private func teardownDisplay(_ displayID: CGDirectDisplayID) {
        players[displayID]?.pause()
        loopers[displayID]?.disableLooping()
        windows[displayID]?.close()
        
        players.removeValue(forKey: displayID)
        loopers.removeValue(forKey: displayID)
        windows.removeValue(forKey: displayID)
    }
    
    private func shouldPlay(on displayID: CGDirectDisplayID) -> Bool {
        if isManuallyPaused { return false }
        if preferences.pauseOnLowPowerMode && ProcessInfo.processInfo.isLowPowerModeEnabled {
            return false
        }
        if preferences.pauseOnHighThermalState && ProcessInfo.processInfo.thermalState == .critical {
            return false
        }
        if preferences.pauseOnFullscreen && (screenCoveredStates[displayID] ?? false) {
            return false
        }
        return true
    }
    
    private func evaluatePlaybackState(for displayID: CGDirectDisplayID) {
        guard let player = players[displayID] else { return }
        let rate = preferences.displayConfigs[String(displayID)]?.playbackRate ?? 1.0
        
        if shouldPlay(on: displayID) {
            player.play()
            player.rate = rate
        } else {
            player.pause()
        }
    }
    
    private func evaluateAllPlaybackStates() {
        for displayID in players.keys {
            evaluatePlaybackState(for: displayID)
        }
    }
    
    private func configureShuffleTimer() {
        shuffleTimer?.invalidate()
        guard preferences.shuffleEnabled, preferences.playlistPaths.count > 1 else { return }
        
        let interval = TimeInterval(max(1, preferences.shuffleIntervalMinutes) * 60)
        shuffleTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.advanceShuffle()
            }
        }
    }
    
    func advanceShuffle() {
        let validPaths = preferences.playlistPaths.filter { FileManager.default.fileExists(atPath: $0) }
        guard let nextPath = validPaths.randomElement() else { return }
        applyVideo(url: URL(fileURLWithPath: nextPath))
    }
    
    private func syncStaticFrame(from videoURL: URL, for screen: NSScreen) {
        Task.detached(priority: .utility) {
            let asset = AVURLAsset(url: videoURL)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            
            guard let cgImage = try? await generator.image(at: .zero).image else { return }
            let bitmap = NSBitmapImageRep(cgImage: cgImage)
            guard let jpegData = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.9]) else { return }
            
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let folder = appSupport.appendingPathComponent("MacLook", isDirectory: true)
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            
            let fileURL = folder.appendingPathComponent("static-\(screen.displayID)-\(UUID().uuidString.prefix(6)).jpg")
            try? jpegData.write(to: fileURL)
            
            await MainActor.run {
                try? NSWorkspace.shared.setDesktopImageURL(fileURL, for: screen, options: [:])
            }
        }
    }
    
    private func setupObservers() {
        let workspaceNC = NSWorkspace.shared.notificationCenter
        
        workspaceNC.publisher(for: NSWorkspace.willSleepNotification)
            .sink { [weak self] _ in self?.players.values.forEach { $0.pause() } }
            .store(in: &cancellables)
        
        workspaceNC.publisher(for: NSWorkspace.didWakeNotification)
            .sink { [weak self] _ in self?.evaluateAllPlaybackStates() }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
            .sink { [weak self] _ in self?.evaluateAllPlaybackStates() }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .sink { [weak self] _ in self?.evaluateAllPlaybackStates() }
            .store(in: &cancellables)
        
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .sink { [weak self] _ in self?.restoreSavedWallpapers() }
            .store(in: &cancellables)
        
        DistributedNotificationCenter.default().publisher(for: Notification.Name("AppleInterfaceThemeChangedNotification"))
            .sink { [weak self] _ in self?.restoreSavedWallpapers() }
            .store(in: &cancellables)
        
        coverMonitor = ScreenCoverMonitor { [weak self] states in
            Task { @MainActor in
                self?.screenCoveredStates = states
                self?.evaluateAllPlaybackStates()
            }
        }
        coverMonitor?.start()
    }
    
    private func savePreferences() {
        if let data = try? JSONEncoder().encode(preferences) {
            UserDefaults.standard.set(data, forKey: preferencesKey)
        }
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        return deviceDescription[key] as? CGDirectDisplayID ?? 0
    }
}
