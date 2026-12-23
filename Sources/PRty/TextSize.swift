import Observation
import SwiftUI

/// How large the list and Settings are, chosen in Settings. macOS has no text size that apps are told about.
/// Everything grows together: words, icons, room and the window, so nothing is cut off.
enum TextSize: Int, CaseIterable {
    case standard = 100
    case large = 120
    case extraLarge = 140
    case largest = 160

    var name: String {
        switch self {
        case .standard: "Standard"
        case .large: "Large"
        case .extraLarge: "Extra large"
        case .largest: "Largest"
        }
    }

    var factor: CGFloat { CGFloat(rawValue) / 100 }

    func points(_ number: CGFloat) -> CGFloat {
        // To half a point, which is a whole pixel on a Retina screen, so edges stay sharp.
        self == .standard ? number : (number * factor * 2).rounded() / 2
    }
}

/// The size in use. Every view that asks for `12.pt` is drawn again when it changes.
@MainActor @Observable
final class Scale {
    static let shared = Scale()
    var size = TextSize.standard
}

/// A measure of the list or Settings, at the text size you chose. Write every one of them like this, as `12.pt`:
/// a test looks for those without it. Lines of 1 or 2 pt stay as thin as they are.
@MainActor
extension Int { var pt: CGFloat { Scale.shared.size.points(CGFloat(self)) } }

@MainActor
extension CGFloat { var pt: CGFloat { Scale.shared.size.points(self) } }

@MainActor
extension Double { var pt: CGFloat { Scale.shared.size.points(self) } }
