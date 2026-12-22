import Foundation
import PRtyCore

/// Asks `follow` before a session follows a redirect, and it can refuse. URLSession calls it on a queue of its own, so it holds nothing that changes.
final class Redirects: NSObject, URLSessionTaskDelegate, Sendable {
    private let follow: @Sendable (URLRequest) -> URLRequest?

    init(_ follow: @escaping @Sendable (URLRequest) -> URLRequest?) { self.follow = follow }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) { completionHandler(follow(request)) }
}
