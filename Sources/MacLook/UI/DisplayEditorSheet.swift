import SwiftUI

struct DisplayEditorSheet: View {
    let screen: NSScreen
    @ObservedObject var engine: DesktopWallpaperEngine
    @Environment(\.dismiss) private var dismiss
    
    @State private var zoom: CGFloat = 1.0
    @State private var offsetX: CGFloat = 0.0
    @State private var offsetY: CGFloat = 0.0
    @State private var rate: Float = 1.0
    @State private var volume: Float = 0.0
    @State private var scaleMode: VideoScaleMode = .fill
    @State private var webURL: String = "https://www.shadertoy.com/embed/XsXXDn?gui=false&paused=false"
    
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Configure \(screen.localizedName)")
                .font(.title2.bold())
            
            GroupBox("Engine Mode") {
                HStack(spacing: 12) {
                    Button("Music Sync Gradient") {
                        engine.applyMusicReactive(to: screen.displayID)
                    }
                    
                    Button("Load Interactive Web / Shader") {
                        engine.applyWebWallpaper(urlString: webURL, to: screen.displayID)
                    }
                }
                .padding(.vertical, 6)
                
                TextField("Web / Shader URL", text: $webURL)
                    .textFieldStyle(.roundedBorder)
            }
            
            GroupBox("Video Transform & Audio") {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Scaling", selection: $scaleMode) {
                        ForEach(VideoScaleMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    
                    HStack {
                        Text("Zoom: \(String(format: "%.2fx", zoom))")
                            .frame(width: 110, alignment: .leading)
                        Slider(value: $zoom, in: 0.5...2.5)
                    }
                    
                    HStack {
                        Text("X Offset: \(Int(offsetX))px")
                            .frame(width: 110, alignment: .leading)
                        Slider(value: $offsetX, in: -600...600)
                    }
                    
                    HStack {
                        Text("Y Offset: \(Int(offsetY))px")
                            .frame(width: 110, alignment: .leading)
                        Slider(value: $offsetY, in: -400...400)
                    }
                    
                    HStack {
                        Text("Speed: \(String(format: "%.2fx", rate))")
                            .frame(width: 110, alignment: .leading)
                        Slider(value: $rate, in: 0.25...2.0)
                    }
                    
                    HStack {
                        Text("Volume: \(Int(volume * 100))%")
                            .frame(width: 110, alignment: .leading)
                        Slider(value: $volume, in: 0.0...1.0)
                    }
                }
                .padding(6)
            }
            
            HStack {
                Button("Reset") {
                    zoom = 1.0; offsetX = 0; offsetY = 0; rate = 1.0; volume = 0.0
                    applyChanges()
                }
                Spacer()
                Button("Done") {
                    applyChanges()
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
        .frame(width: 480)
        .onAppear {
            if let cfg = engine.preferences.displayConfigs[String(screen.displayID)] {
                zoom = cfg.zoomScale
                offsetX = cfg.offsetX
                offsetY = cfg.offsetY
                rate = cfg.playbackRate
                volume = cfg.volume
                scaleMode = cfg.scaleMode
            }
        }
        .onChange(of: zoom) { _ in applyChanges() }
        .onChange(of: offsetX) { _ in applyChanges() }
        .onChange(of: offsetY) { _ in applyChanges() }
        .onChange(of: rate) { _ in applyChanges() }
        .onChange(of: volume) { _ in applyChanges() }
        .onChange(of: scaleMode) { _ in applyChanges() }
    }
    
    private func applyChanges() {
        engine.updateTransform(
            displayID: screen.displayID,
            zoom: zoom,
            offsetX: offsetX,
            offsetY: offsetY,
            rate: rate,
            volume: volume,
            scaleMode: scaleMode
        )
    }
}
