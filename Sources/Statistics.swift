import Foundation

// Closed vocabulary on both ends. Never serialize an InstalledApp or RemovalItem.
enum CleanupStatistics {
    enum Family: String, Codable {
        case firefox, chrome, vscode, vlc, blender, other
        init(id: String) {
            switch id.lowercased() {
            case "org.mozilla.firefox": self = .firefox
            case "com.google.chrome": self = .chrome
            case "com.microsoft.vscode": self = .vscode
            case "org.videolan.vlc": self = .vlc
            case "org.blenderfoundation.blender": self = .blender
            default: self = .other
            }
        }
    }

    struct Event: Codable {
        let version: Int
        let family: Family
        let categories: [RemovalKind]
    }

    // Configure only at build time. Changing the destination requires fresh consent.
    static var endpoint: URL? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: "JSpaceStatisticsURL") as? String,
              let url = URL(string: value), url.scheme == "https", url.host != nil,
              url.user == nil, url.password == nil, url.query == nil, url.fragment == nil,
              url.path == "/v1/cleanup" else { return nil }
        return url
    }
    static let consentKey = "cleanup.consent.v1"
    static func payload(_ items: [RemovalItem], app: String) -> Data? {
        let kinds = Set(items.map(\.kind))
        guard !kinds.isEmpty else { return nil }
        return try? JSONEncoder().encode(Event(version: 1, family: Family(id: app),
                                               categories: RemovalKind.allCases.filter { kinds.contains($0) }))
    }
    static func record(_ items: [RemovalItem], app: String) {
        guard let endpoint, UserDefaults.standard.string(forKey: consentKey) == endpoint.absoluteString,
              let body = payload(items, app: app) else { return }
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 10
        let session = URLSession(configuration: config, delegate: NoRedirect(), delegateQueue: nil)
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("JSpace", forHTTPHeaderField: "User-Agent")
        request.httpBody = body
        session.dataTask(with: request) { _, _, _ in }.resume()
        session.finishTasksAndInvalidate()
    }
    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) { completionHandler(nil) }
    }
}
