import AppKit
import SwiftUI

/// SemVer precedence. Git tags may start with "v". Build metadata is
/// validated but deliberately excluded from ordering and equality.
struct ReleaseVersion: Comparable, Sendable {
    private let core: [String]
    private let prerelease: [String]
    var isPrerelease: Bool { !prerelease.isEmpty }

    init?(_ tag: String) {
        guard !tag.isEmpty, tag.utf8.count <= 256 else { return nil }
        let value = tag.first == "v" || tag.first == "V" ? tag.dropFirst() : tag[...]
        let parts = value.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false)
        let main = parts[0].split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        func components(_ raw: Substring) -> [String] {
            raw.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        }
        func validIdentifier(_ part: String) -> Bool {
            !part.isEmpty && part.utf8.allSatisfy {
                (48...57).contains($0) || (65...90).contains($0) || (97...122).contains($0) || $0 == 45
            }
        }
        func leadingZero(_ part: String) -> Bool { part.count > 1 && part.first == "0" }
        core = components(main[0])
        prerelease = main.count == 2 ? components(main[1]) : []
        guard core.count == 3, core.allSatisfy({ Self.numeric($0) && !leadingZero($0) }),
              prerelease.allSatisfy({ validIdentifier($0) && !(Self.numeric($0) && leadingZero($0)) }),
              parts.count == 1 || components(parts[1]).allSatisfy(validIdentifier) else { return nil }
    }

    private static func numeric(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.allSatisfy { (48...57).contains($0) }
    }

    static func < (lhs: Self, rhs: Self) -> Bool {
        // Compare decimal digits directly so large identifiers cannot overflow.
        for (a, b) in zip(lhs.core, rhs.core) where a != b {
            return a.count == b.count ? a < b : a.count < b.count
        }
        if lhs.isPrerelease != rhs.isPrerelease { return lhs.isPrerelease }
        for (a, b) in zip(lhs.prerelease, rhs.prerelease) where a != b {
            let na = numeric(a), nb = numeric(b)
            if na != nb { return na }
            if na && a.count != b.count { return a.count < b.count }
            return a < b
        }
        return lhs.prerelease.count < rhs.prerelease.count
    }
}

struct GitHubRelease: Decodable, Sendable {
    let tag: String
    let draft: Bool
    let prerelease: Bool
    var body: String? = nil
    enum CodingKeys: String, CodingKey {
        case tag = "tag_name", draft, prerelease, body
    }

    static func latest(in releases: [Self], for installed: ReleaseVersion) -> String? {
        releases.compactMap { release -> (String, ReleaseVersion)? in
            guard !release.draft, let version = ReleaseVersion(release.tag),
                  installed.isPrerelease || (!release.prerelease && !version.isPrerelease)
            else { return nil }
            return (release.tag, version)
        }.max { $0.1 < $1.1 }?.0
    }

    // Generate outbound links from validated tags. Ignore any embedded links
    // and asset URLs. The user must explicitly open the GitHub release page.
    static func page(for tag: String) -> URL? {
        guard ReleaseVersion(tag) != nil else { return nil }
        return URL(string: "https://github.com/georgisman/JSpace/releases/tag/" + tag)
    }

    static func fetch() async throws -> [Self] {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 25
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        // /latest omits prereleases. Compare the returned tags by SemVer,
        // since creation date and version order can differ.
        let url = URL(string: "https://api.github.com/repos/georgisman/JSpace/releases?per_page=100")!
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("JSpace", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200,
              http.url?.host == "api.github.com", http.url?.scheme == "https"
        else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode([Self].self, from: data)
    }
}

@MainActor
final class UpdateChecker: ObservableObject {
    nonisolated static let currentVersion = Bundle.main.object(forInfoDictionaryKey: "JSpaceVersion") as? String ?? "0.3.0-beta.1"
    enum Status { case idle, checking, current, noReleases, available, failed }

    @Published private(set) var status = Status.idle
    @Published private(set) var available: String?
    @Published private(set) var installedNotes: String?
    @Published private(set) var installedTag: String?
    @Published var automatic: Bool {
        didSet {
            guard automatic != oldValue else { return }
            defaults.set(automatic, forKey: "updates.automatic")
            if !automatic && automaticRequest {
                task?.cancel()
                task = nil
                automaticRequest = false
                status = available == nil ? .idle : .available
            }
            schedule()
        }
    }

    private let defaults: UserDefaults
    private let fetch: () async throws -> [GitHubRelease]
    private let prefix = "updates." + currentVersion + "."
    private var started = false
    private var automaticRequest = false
    private var task: Task<Void, Never>?
    private var timer: Timer?
    private var availableTag: String?
    private static let interval: TimeInterval = 24 * 60 * 60

    init(defaults: UserDefaults = .standard, fetch: @escaping () async throws -> [GitHubRelease] = GitHubRelease.fetch) {
        self.defaults = defaults
        self.fetch = fetch
        automatic = defaults.object(forKey: "updates.automatic") as? Bool ?? true
        if let tag = defaults.string(forKey: prefix + "installedTag"),
           ReleaseVersion(tag) == ReleaseVersion(Self.currentVersion) {
            installedTag = tag
            installedNotes = defaults.string(forKey: prefix + "notes")
        }
        if let tag = defaults.string(forKey: prefix + "newerTag"),
           let version = ReleaseVersion(tag), let installed = ReleaseVersion(Self.currentVersion),
           version > installed, installed.isPrerelease || !version.isPrerelease {
            availableTag = tag
            available = Self.display(tag)
            status = .available
        }
    }

    deinit {
        timer?.invalidate()
        task?.cancel()
    }

    func start() {
        started = true
        schedule()
    }

    func check() { begin(automatically: false) }

    func openRelease() {
        guard let tag = availableTag, let page = GitHubRelease.page(for: tag) else { return }
        NSWorkspace.shared.open(page)
    }

    private static func display(_ tag: String) -> String {
        tag.first == "v" || tag.first == "V" ? String(tag.dropFirst()) : tag
    }

    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard started, automatic, task == nil else { return }
        let now = Date()
        if let last = defaults.object(forKey: prefix + "lastAttempt") as? Date,
           now >= last, now.timeIntervalSince(last) < Self.interval {
            let wait = Self.interval - now.timeIntervalSince(last)
            let next = Timer.scheduledTimer(withTimeInterval: wait, repeats: false) { [weak self] _ in
                Task { @MainActor in self?.schedule() }
            }
            next.tolerance = min(wait * 0.1, 120)
            timer = next
        } else {
            begin(automatically: true)
        }
    }

    private func begin(automatically: Bool) {
        guard task == nil else { return }
        timer?.invalidate()
        timer = nil
        automaticRequest = automatically
        status = .checking
        // Count failed attempts too. Relaunching while offline should not
        // hammer the API, and a manual check can always bypass this limit.
        defaults.set(Date(), forKey: prefix + "lastAttempt")
        task = Task { [weak self, fetch] in
            guard !Task.isCancelled else { return }
            do {
                let releases = try await fetch()
                guard let self, !Task.isCancelled else { return }
                self.apply(releases)
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.status = .failed
            }
            self?.automaticRequest = false
            self?.task = nil
            self?.schedule()
        }
    }

    private func apply(_ releases: [GitHubRelease]) {
        guard let installed = ReleaseVersion(Self.currentVersion) else { status = .failed; return }
        if let release = releases.first(where: { !$0.draft && ReleaseVersion($0.tag) == installed }) {
            installedTag = release.tag
            let text = release.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            installedNotes = text.isEmpty ? nil : String(text.prefix(12_000))
            defaults.set(installedTag, forKey: prefix + "installedTag")
            defaults.set(installedNotes, forKey: prefix + "notes")
        }
        let latest = GitHubRelease.latest(in: releases, for: installed)
        if let latest, let version = ReleaseVersion(latest), version > installed {
            availableTag = latest
            defaults.set(latest, forKey: prefix + "newerTag")
            available = Self.display(latest)
            status = .available
        } else {
            availableTag = nil
            defaults.removeObject(forKey: prefix + "newerTag")
            available = nil
            status = latest == nil ? .noReleases : .current
        }
    }
}

struct UpdateSettingsView: View {
    @EnvironmentObject private var updates: UpdateChecker

    private var summary: String {
        switch updates.status {
        case .idle: return tr("Установлена версия ", "Installed version ") + UpdateChecker.currentVersion
        case .checking: return tr("Проверяем GitHub Releases…", "Checking GitHub Releases…")
        case .current: return tr("Установлена последняя версия", "JSpace is up to date")
        case .noReleases: return tr("Подходящих релизов пока нет", "No compatible releases published yet")
        case .available: return tr("Доступна версия ", "New version · ") + (updates.available ?? "")
        case .failed: return tr("Не удалось проверить GitHub Releases", "Could not check GitHub Releases")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(tr("Проверять обновления раз в сутки", "Check for updates daily")).fontWeight(.medium)
                Spacer()
                Toggle(tr("Автопроверка обновлений", "Automatic update checks"), isOn: $updates.automatic)
                    .labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            HStack(spacing: 10) {
                Text(summary).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if updates.available != nil {
                    Button(action: updates.openRelease) {
                        Label(tr("Релиз", "Release"), systemImage: "arrow.up.right.square")
                    }
                }
                Button(tr("Проверить", "Check now"), action: updates.check)
                    .disabled(updates.status == .checking)
            }.controlSize(.small)
        }
    }
}
