import Foundation
import CoreGraphics

enum WallpaperSourceType: String, Codable, CaseIterable, Identifiable {
    case video = "4K Video"
    case web = "Interactive Web / Shader"
    case musicReactive = "Music Sync Gradient"
    
    var id: String { rawValue }
}

enum VideoScaleMode: String, Codable, CaseIterable, Identifiable {
    case fill = "Fill Screen"
    case fit = "Fit Screen"
    
    var id: String { rawValue }
}

struct DisplayWallpaperConfig: Codable, Equatable {
    var sourceType: WallpaperSourceType = .video
    var lightModePath: String
    var darkModePath: String?
    var scaleMode: VideoScaleMode = .fill
    var zoomScale: CGFloat = 1.0
    var offsetX: CGFloat = 0.0
    var offsetY: CGFloat = 0.0
    var playbackRate: Float = 1.0
    var volume: Float = 0.0
}

struct CatalogItem: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let author: String
    let category: String
    let resolution: String
    let durationSeconds: Int
    let thumbnailURL: URL
    let videoURL: URL
    let tags: [String]
}

struct AppPreferences: Codable {
    var pauseOnFullscreen: Bool = true
    var pauseOnLowPowerMode: Bool = true
    var pauseOnHighThermalState: Bool = true
    var autoSwitchDayNight: Bool = true
    var syncStaticDesktopFrame: Bool = true
    var shuffleEnabled: Bool = false
    var shuffleIntervalMinutes: Int = 15
    var catalogFeedURL: String = "https://raw.githubusercontent.com/archiboltmusk/maclook/main/catalog.json"
    var displayConfigs: [String: DisplayWallpaperConfig] = [:]
    var playlistPaths: [String] = []
}
