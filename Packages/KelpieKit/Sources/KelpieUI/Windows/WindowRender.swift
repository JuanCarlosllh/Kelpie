import AppKit
import KelpieCore
import ScreenCaptureKit

/// The window server composites glass, vibrancy and Metal. Windows of this process need no Screen Recording consent.
enum WindowRender {
    @MainActor
    static func png(of window: NSWindow) async throws(CaptureError) -> Data {
        let image: CGImage
        do {
            image = try await capture(CGWindowID(window.windowNumber), pixels: window.convertToBacking(window.frame).size)
        } catch let error as CaptureError {
            throw error
        } catch {
            Log.control.error("window capture failed: \(String(describing: error), privacy: .public)")
            throw .renderFailed
        }
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else { throw .renderFailed }
        return png
    }

    private static func capture(_ id: CGWindowID, pixels: CGSize) async throws -> CGImage {
        guard let target = try await SCShareableContent.currentProcess.windows.first(where: { $0.windowID == id && $0.isOnScreen }) else {
            throw CaptureError.noWindow
        }
        let configuration = SCStreamConfiguration()
        configuration.width = Int(pixels.width)
        configuration.height = Int(pixels.height)
        configuration.colorSpaceName = CGColorSpace.sRGB
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        return try await SCScreenshotManager.captureImage(contentFilter: SCContentFilter(desktopIndependentWindow: target), configuration: configuration)
    }
}
