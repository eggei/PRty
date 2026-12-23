import AVFAudio
import AppKit

/// Says the lines of the list to someone who uses VoiceOver.
@MainActor
final class Voice {
    /// VoiceOver only says what the app in front tells it. For the rest PRty speaks itself, with the voice of VoiceOver.
    private lazy var own = AVSpeechSynthesizer()
    private var waiting: Task<Void, Never>?

    /// `isOpening` waits a moment: VoiceOver says the name of a window that opens, and would cut this off.
    func say(_ text: String, from window: NSWindow, isOpening: Bool) {
        // The newest line is the one that counts.
        waiting?.cancel()
        guard isOpening else { return say(text, from: window) }
        waiting = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { self?.say(text, from: window) }
        }
    }

    private func say(_ text: String, from window: NSWindow) {
        if NSApp.isActive {
            NSAccessibility.post(
                element: window.isVisible ? window : NSApp as Any, notification: .announcementRequested,
                userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        } else {
            own.stopSpeaking(at: .immediate)
            let line = AVSpeechUtterance(string: text)
            line.prefersAssistiveTechnologySettings = true
            own.speak(line)
        }
    }
}
