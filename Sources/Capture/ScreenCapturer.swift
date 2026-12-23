import AppKit
import ScreenCaptureKit

enum ScreenCapturer {
    static var hasPermission: Bool { CGPreflightScreenCaptureAccess() }

    /// 首次调用时系统会弹出授权提示。
    static func requestPermission() -> Bool { CGRequestScreenCaptureAccess() }

    static func openPermissionSettings() {
        let address = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture"
        if let url = URL(string: address) { NSWorkspace.shared.open(url) }
    }

    static func png(of region: ScreenRegion) async throws -> Data {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == region.displayID }) else {
            throw ServiceError(message: "找不到所选的显示器")
        }
        // 遮罩层可能还没完全消失，截图时排除掉。
        let overlayLevel = Int(CGWindowLevelForKey(.screenSaverWindow))
        let processID = ProcessInfo.processInfo.processIdentifier
        let overlays = content.windows.filter {
            $0.owningApplication?.processID == processID && $0.windowLayer >= overlayLevel
        }
        let filter = SCContentFilter(display: display, excludingWindows: overlays)
        let configuration = SCStreamConfiguration()
        let scale = CGFloat(filter.pointPixelScale)
        configuration.sourceRect = region.rect
        configuration.width = Int(region.rect.width * scale)
        configuration.height = Int(region.rect.height * scale)
        configuration.showsCursor = false
        configuration.captureResolution = .best
        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        guard let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw ServiceError(message: "截图编码失败")
        }
        return data
    }
}
