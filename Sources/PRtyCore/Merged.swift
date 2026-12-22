import Foundation

/// How long your merged PRs stay on Mine, chosen in Settings.
public enum MergedFor: Int, CaseIterable, Sendable {
    case never = 0
    case day = 24
    case twoDays = 48
    case threeDays = 72
    case week = 168

    public static let standard = MergedFor.twoDays

    public var name: String {
        switch self {
        case .never: "Never"
        case .day, .twoDays: "\(rawValue) hours"
        case .threeDays: "3 days"
        case .week: "1 week"
        }
    }

    /// PRs merged after this show. Nil for none.
    public func since(_ now: Date) -> Date? { self == .never ? nil : now.addingTimeInterval(-Double(rawValue) * 3600) }

    /// The search covers the longest choice, so another one shows at once. From a whole day, as GitHub takes it.
    public static func search(now: Date) -> String {
        let day = now.addingTimeInterval(-Double(week.rawValue) * 3600).formatted(.iso8601.year().month().day())
        return "is:pr is:merged author:@me merged:>=\(day)"
    }
}
