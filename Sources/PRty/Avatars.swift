import AppKit
import Observation
import PRtyCore
import SwiftUI

/// People's pictures from GitHub, kept in memory while the app runs.
@MainActor @Observable
final class Avatars {
    static let shared = Avatars()
    private var images: [String: NSImage] = [:]
    @ObservationIgnored private var asked: [String: Date] = [:]
    /// Nothing goes to disk: the pictures stay in `images`. A redirect away from GitHub's servers for pictures is refused.
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        return URLSession(configuration: config, delegate: Redirects(Redirect.avatar), delegateQueue: nil)
    }()

    func image(_ login: String, at url: URL?) -> NSImage? {
        if let image = images[login] { return image }
        load(login, at: url)
        return nil
    }

    private func load(_ login: String, at url: URL?) {
        guard let url, isAvatar(url), Date.now.timeIntervalSince(asked[login] ?? .distantPast) > 300 else { return }
        asked[login] = .now
        Task {
            let small = url.appending(queryItems: [URLQueryItem(name: "s", value: "48")])
            guard let (data, _) = try? await Avatars.session.data(from: small), let image = NSImage(data: data) else {
                return
            }
            images[login] = image
        }
    }
}

struct Avatar: View {
    var login: String
    var url: URL?
    @Environment(\.theme) private var theme
    private static let colors = [0x007783, 0xb34a12, 0x5c6668, 0x3b6f78, 0x8a5236, 0x4a5254, 0x2b5a63, 0x7c6a60].map {
        Color(hex: $0)
    }

    /// "dana-k" becomes "DK", "dana" "DA".
    private var initials: String {
        let parts = login.split { !$0.isLetter && !$0.isNumber }
        return
            (parts.count > 1 ? parts.prefix(2).compactMap(\.first).map(String.init).joined() : String(login.prefix(2)))
            .uppercased()
    }

    var body: some View {
        Group {
            if let image = Avatars.shared.image(login, at: url) {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                Text(initials).font(.system(size: 11.pt, weight: .bold)).foregroundStyle(.white).frame(
                    maxWidth: .infinity, maxHeight: .infinity
                )
                .background(Avatar.colors[login.unicodeScalars.reduce(0) { $0 + Int($1.value) } % Avatar.colors.count])
            }
        }
        .frame(width: 24.pt, height: 24.pt).clipShape(.circle).overlay { Circle().strokeBorder(theme.photo) }
        .accessibilityHidden(true)
    }
}
