import AppKit

/// The Accessibility Keyboard of macOS, which some people type on with the pointer. A click on it is a key for the
/// list, not a click in another app.
@MainActor
enum ScreenKeyboard {
    private static let id = "com.apple.inputmethod.AssistiveControl"

    /// Asks macOS only for the app behind the one window under the pointer, right after a click. That needs no
    /// permission, and it says nothing of what is in the window.
    static var isUnderPointer: Bool {
        let window = NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0)
        guard window > 0, NSRunningApplication.runningApplications(withBundleIdentifier: id).first != nil else {
            return false
        }
        let found = CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(window)) as? [[String: Any]]
        guard let owner = found?.first?[kCGWindowOwnerPID as String] as? pid_t else { return false }
        return NSRunningApplication(processIdentifier: owner)?.bundleIdentifier == id
    }
}
