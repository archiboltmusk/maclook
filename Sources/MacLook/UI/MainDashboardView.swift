import SwiftUI

struct MainDashboardView: View {
    @ObservedObject var engine: DesktopWallpaperEngine
    @ObservedObject var catalog = CatalogManager.shared
    @ObservedObject var music = MusicSyncManager.shared
    
    @Binding var showFileImporter: Bool
    @Binding var targetDisplayID: CGDirectDisplayID?
    @Binding var selectingDarkVariant: Bool
    
    @State private var editingScreen: NSScreen?
    @State private var launchAtLogin = DesktopWallpaperEngine.shared.isLaunchAtLoginEnabled
    
    var body: some View {
        TabView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    headerBar
                    
                    if let track = music.currentTrack {
                        HStack {
                            Image(systemName: "music.note")
                                .foregroundStyle(.pink)
                            Text("\(track.isPlaying ? "Now Playing" : "Paused"): \(track.title) — \(track.artist)")
                                .font(.caption.weight(.medium))
                            Spacer()
                            Button("Activate Music Sync") {
                                engine.applyMusicReactive()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }
                        .padding(10)
                        .background(Color(nsColor: .controlBackgroundColor))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                    
                    Text("Displays")
                        .font(.headline)
                    
                    ForEach(NSScreen.screens, id: \.displayID) { screen in
                        displayCard(for: screen)
                    }
                    
                    Text("Playlist & Shuffle")
                        .font(.headline)
                    
                    HStack {
                        Toggle("Auto-Shuffle Saved Videos", isOn: $engine.preferences.shuffleEnabled)
                        Spacer()
                        Stepper("Every \(engine.preferences.shuffleIntervalMinutes) min", value: $engine.preferences.shuffleIntervalMinutes, in: 1...180)
                        Button("Shuffle Now") {
                            engine.advanceShuffle()
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(12)
                    .background(Color(nsColor: .controlBackgroundColor))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .padding(24)
            }
            .tabItem { Label("Displays", systemImage: "display.2") }
            
            VStack(spacing: 12) {
                HStack {
                    TextField("Search tags, titles...", text: $catalog.searchQuery)
                        .textFieldStyle(.roundedBorder)
                    Picker("Category", selection: $catalog.selectedCategory) {
                        ForEach(catalog.categories, id: \.self) { cat in
                            Text(cat).tag(cat)
                        }
                    }
                    .frame(width: 150)
                    Button("Refresh") {
                        Task { await catalog.loadFeed(from: engine.preferences.catalogFeedURL) }
                    }
                }
                .padding([.horizontal, .top], 20)
                
                if catalog.filteredItems.isEmpty {
                    VStack(spacing: 12) {
                        Spacer()
                        Image(systemName: "film.stack")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("Add a JSON feed URL in Settings or drop local 4K videos in Displays.")
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                } else {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 16)], spacing: 16) {
                            ForEach(catalog.filteredItems) { item in
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(item.title)
                                        .font(.headline)
                                    Text("\(item.resolution) • \(item.category)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                    Button(catalog.downloadingIDs.contains(item.id) ? "Downloading..." : "Download & Apply") {
                                        Task { await catalog.downloadAndApply(item) }
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .disabled(catalog.downloadingIDs.contains(item.id))
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(nsColor: .controlBackgroundColor))
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }
                        }
                        .padding(20)
                    }
                }
            }
            .tabItem { Label("Explore", systemImage: "sparkles") }
            
            Form {
                Section("Smart Throttling") {
                    Toggle("Pause when fullscreen apps cover desktop", isOn: $engine.preferences.pauseOnFullscreen)
                    Toggle("Pause in macOS Low Power Mode", isOn: $engine.preferences.pauseOnLowPowerMode)
                    Toggle("Pause under critical thermal load", isOn: $engine.preferences.pauseOnHighThermalState)
                }
                Section("macOS Integration") {
                    Toggle("Auto-switch Light / Dark wallpapers with macOS Appearance", isOn: $engine.preferences.autoSwitchDayNight)
                    Toggle("Sync static frame to Lock Screen & Mission Control", isOn: $engine.preferences.syncStaticDesktopFrame)
                    Toggle("Launch MacLook at Login", isOn: $launchAtLogin)
                        .onChange(of: launchAtLogin) { newValue in
                            engine.toggleLaunchAtLogin(newValue)
                        }
                }
                Section("Community Catalog Feed") {
                    TextField("Catalog JSON URL", text: $engine.preferences.catalogFeedURL)
                }
            }
            .formStyle(.grouped)
            .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .frame(width: 680, height: 500)
        .sheet(item: $editingScreen) { screen in
            DisplayEditorSheet(screen: screen, engine: engine)
        }
        .task {
            await catalog.loadFeed(from: engine.preferences.catalogFeedURL)
        }
    }
    
    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("MacLook Studio")
                    .font(.title2.bold())
                Text("4K Video • WebGL Shaders • Apple Music & Spotify Reactive")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button(engine.isManuallyPaused ? "Resume" : "Pause") {
                engine.isManuallyPaused.toggle()
            }
            .buttonStyle(.bordered)
            
            Button("Set Video (All)") {
                targetDisplayID = nil
                selectingDarkVariant = false
                showFileImporter = true
            }
            .buttonStyle(.borderedProminent)
        }
    }
    
    private func displayCard(for screen: NSScreen) -> some View {
        let cfg = engine.preferences.displayConfigs[String(screen.displayID)]
        return HStack(spacing: 14) {
            Image(systemName: "display")
                .font(.title2)
                .foregroundStyle(.blue)
            
            VStack(alignment: .leading, spacing: 4) {
                Text(screen.localizedName)
                    .font(.headline)
                if let cfg {
                    Text("\(cfg.sourceType.rawValue) • \(URL(fileURLWithPath: cfg.lightModePath).lastPathComponent)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("Default macOS Desktop")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            
            Spacer()
            
            Button("Tune") {
                editingScreen = screen
            }
            .buttonStyle(.bordered)
            
            Button("Light Video") {
                targetDisplayID = screen.displayID
                selectingDarkVariant = false
                showFileImporter = true
            }
            .buttonStyle(.bordered)
            
            Button("Dark Video") {
                targetDisplayID = screen.displayID
                selectingDarkVariant = true
                showFileImporter = true
            }
            .buttonStyle(.bordered)
            
            if cfg != nil {
                Button(role: .destructive) {
                    engine.clearWallpaper(for: screen.displayID)
                } label: {
                    Image(systemName: "trash")
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(12)
        .background(Color(nsColor: .controlBackgroundColor))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

extension NSScreen: @retroactive Identifiable {
    public var id: CGDirectDisplayID { displayID }
}
