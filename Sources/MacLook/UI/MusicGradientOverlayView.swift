import SwiftUI

struct MusicGradientOverlayView: View {
    @ObservedObject var musicManager = MusicSyncManager.shared
    @State private var animatePhase = false
    
    private var colors: [Color] {
        if let track = musicManager.currentTrack, track.isPlaying {
            return [
                Color(nsColor: track.primaryColor),
                Color(nsColor: track.secondaryColor),
                Color.black
            ]
        }
        return [Color(red: 0.08, green: 0.10, blue: 0.18), Color.black]
    }
    
    var body: some View {
        ZStack {
            LinearGradient(
                colors: colors,
                startPoint: animatePhase ? .topLeading : .bottomLeading,
                endPoint: animatePhase ? .bottomTrailing : .topTrailing
            )
            .animation(.easeInOut(duration: 4.0), value: colors)
            
            if let track = musicManager.currentTrack, track.isPlaying {
                VStack(alignment: .leading, spacing: 6) {
                    Spacer()
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(track.title)
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundStyle(.white.opacity(0.85))
                            Text("\(track.artist) • \(track.player)")
                                .font(.system(size: 16, weight: .medium, design: .rounded))
                                .foregroundStyle(.white.opacity(0.60))
                        }
                        Spacer()
                    }
                    .padding(48)
                }
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 8).repeatForever(autoreverses: true)) {
                animatePhase.toggle()
            }
        }
    }
}
