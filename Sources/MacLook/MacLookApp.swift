import SwiftUI
import UniformTypeIdentifiers

@main
struct MacLookApp: App {
    @StateObject private var engine = DesktopWallpaperEngine.shared
    @State private var showFileImporter = false
    @State private var targetDisplayID: CGDirectDisplayID?
    @State private var selectingDarkVariant = false
    
    var body: some Scene {
        WindowGroup("MacLook", id: "main") {
            MainDashboardView(
                engine: engine,
                showFileImporter: $showFileImporter,
                targetDisplayID: $targetDisplayID,
                selectingDarkVariant: $selectingDarkVariant
            )
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.mpeg4Movie, .quickTimeMovie, .movie],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    _ = url.startAccessingSecurityScopedResource()
                    engine.applyVideo(url: url, to: targetDisplayID, isDarkVariant: selectingDarkVariant)
                }
            }
        }
        .windowResizability(.contentSize)
        
        MenuBarExtra("MacLook", systemImage: engine.isManuallyPaused ? "pause.circle" : "play.desktopcomputer") {
            Button(engine.isManuallyPaused ? "Resume All" : "Pause All") {
                engine.isManuallyPaused.toggle()
            }
            Button("Next Shuffle Wallpaper") {
                engine.advanceShuffle()
            }
            Button("Activate Music Sync Gradient") {
                engine.applyMusicReactive()
            }
            Divider()
            Toggle("Pause on Fullscreen", isOn: $engine.preferences.pauseOnFullscreen)
            Toggle("Auto Day/Night Switch", isOn: $engine.preferences.autoSwitchDayNight)
            Divider()
            Button("Quit MacLook") {
                NSApplication.shared.terminate(nil)
            }
            .keyboardShortcut("q")
        }
    }
}
