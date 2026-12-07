import AppKit
import CoreGraphics

final class ScreenCoverMonitor {
    private var timer: Timer?
    private let onCoverageChanged: ([CGDirectDisplayID: Bool]) -> Void
    private var lastStates: [CGDirectDisplayID: Bool] = [:]
    
    init(onCoverageChanged: @escaping ([CGDirectDisplayID: Bool]) -> Void) {
        self.onCoverageChanged = onCoverageChanged
    }
    
    func start() {
        stop()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            self?.checkScreens()
        }
        checkScreens()
    }
    
    func stop() {
        timer?.invalidate()
        timer = nil
    }
    
    private func checkScreens() {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windowList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return
        }
        
        let mainHeight = NSScreen.screens.first?.frame.height ?? 0
        var currentStates: [CGDirectDisplayID: Bool] = [:]
        
        for screen in NSScreen.screens {
            let displayID = screen.displayID
            let quartzScreenFrame = CGRect(
                x: screen.frame.origin.x,
                y: mainHeight - screen.frame.origin.y - screen.frame.height,
                width: screen.frame.width,
                height: screen.frame.height
            )
            
            let isCovered = windowList.contains { info in
                guard
                    let layer = info[kCGWindowLayer as String] as? Int,
                    layer == 0,
                    let alpha = info[kCGWindowAlpha as String] as? Double,
                    alpha >= 0.99,
                    let boundsDict = info[kCGWindowBounds as String] as? [String: CGFloat],
                    let windowBounds = CGRect(dictionaryRepresentation: boundsDict as CFDictionary)
                else {
                    return false
                }
                
                let intersection = windowBounds.intersection(quartzScreenFrame)
                let screenArea = quartzScreenFrame.width * quartzScreenFrame.height
                guard screenArea > 0 else { return false }
                return (intersection.width * intersection.height) / screenArea >= 0.98
            }
            
            currentStates[displayID] = isCovered
        }
        
        if currentStates != lastStates {
            lastStates = currentStates
            onCoverageChanged(currentStates)
        }
    }
}
