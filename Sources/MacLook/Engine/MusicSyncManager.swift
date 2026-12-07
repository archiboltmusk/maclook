import AppKit
import Combine

struct NowPlayingTrack: Equatable {
    let title: String
    let artist: String
    let album: String
    let player: String
    let isPlaying: Bool
    let primaryColor: NSColor
    let secondaryColor: NSColor
}

@MainActor
final class MusicSyncManager: ObservableObject {
    static let shared = MusicSyncManager()
    
    @Published var currentTrack: NowPlayingTrack?
    
    init() {
        let dnc = DistributedNotificationCenter.default()
        
        dnc.addObserver(
            forName: NSNotification.Name("com.apple.Music.playerInfo"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor in
                self?.handleNotification(notification, playerName: "Apple Music")
            }
        }
        
        dnc.addObserver(
            forName: NSNotification.Name("com.spotify.client.PlaybackStateChanged"),
            object: nil,
            queue: .main
        ) { [weak self] notification in
            Task { @MainActor in
                self?.handleNotification(notification, playerName: "Spotify")
            }
        }
    }
    
    private func handleNotification(_ notification: Notification, playerName: String) {
        guard let info = notification.userInfo else { return }
        
        let state = (info["Player State"] as? String) ?? ""
        let isPlaying = state == "Playing"
        let title = (info["Name"] as? String) ?? "Unknown Track"
        let artist = (info["Artist"] as? String) ?? "Unknown Artist"
        let album = (info["Album"] as? String) ?? ""
        
        let palette = Self.generateHarmonicColors(seed: "\(artist)-\(album)-\(title)")
        
        currentTrack = NowPlayingTrack(
            title: title,
            artist: artist,
            album: album,
            player: playerName,
            isPlaying: isPlaying,
            primaryColor: palette.0,
            secondaryColor: palette.1
        )
    }
    
    private static func generateHarmonicColors(seed: String) -> (NSColor, NSColor) {
        var hash: UInt64 = 5381
        for byte in seed.utf8 {
            hash = ((hash << 5) &+ hash) &+ UInt64(byte)
        }
        let hue1 = CGFloat(hash % 360) / 360.0
        let hue2 = (hue1 + 0.14).truncatingRemainder(dividingBy: 1.0)
        
        let c1 = NSColor(calibratedHue: hue1, saturation: 0.72, brightness: 0.55, alpha: 1.0)
        let c2 = NSColor(calibratedHue: hue2, saturation: 0.80, brightness: 0.30, alpha: 1.0)
        return (c1, c2)
    }
}
