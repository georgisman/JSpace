import Foundation

#if UPDATES_STANDALONE
// Compile just Updates.swift and this offline test without the rest of the app.
func tr(_ ru: String, _ en: String) -> String { en }
#endif

@main
struct UpdateTests {
    @MainActor
    static func waitUntilIdle(_ checker: UpdateChecker) async throws {
        for _ in 0..<200 {
            if checker.status != .checking { return }
            try await Task.sleep(nanoseconds: 5_000_000)
        }
        throw POSIXError(.ETIMEDOUT)
    }

    @MainActor
    static func main() async throws {
        let sorted = ["0.1.99", "0.2.0-alpha", "0.2.0-alpha.1", "0.2.0-alpha.beta",
                      "0.2.0-beta", "0.2.0-beta.1", "0.2.0-beta.2", "0.2.0-beta.11",
                      "0.2.0-rc.1", "0.2.0", "0.2.1", "0.10.0", "1.0.0", "10.0.0",
                      "123456789012345678901234.0.0"]
        let versions = sorted.compactMap(ReleaseVersion.init)
        precondition(versions.count == sorted.count)
        for (i, a) in versions.enumerated() {
            for (j, b) in versions.enumerated() {
                precondition((a < b) == (i < j))
                precondition((a == b) == (i == j))
            }
        }
        precondition(ReleaseVersion("v0.2.0-beta.1+build.03") == ReleaseVersion("0.2.0-beta.1"))
        precondition(ReleaseVersion("1.2.3-0alpha") != nil)
        for bad in ["", "v", "+", "v+", ".", "1.2", "1.2.3.4", "v01.2.3", "1.02.3",
                    "1.2.03", "1.2.3-01", "1.2.3-beta.", "1.2.3+", "1.2.3++", "v1.2.3-",
                    "1.2.3-+b", "1.2.3+..", "1.2.3/%2f", "v1.2.3?token", "1.2.3#test",
                    "1.2.3-alpha_1", "v1.2.3-💡", "1.2.3\n", "1.2.٣", "https://example.com"] {
            precondition(ReleaseVersion(bad) == nil, bad)
            precondition(GitHubRelease.page(for: bad) == nil, bad)
        }
        print("PASS  SemVer precedence, pre-release numbers, build metadata, invalid and untrusted tags")

        let payload = Data("""
        [
          {"tag_name":"v9.0.0","draft":true,"prerelease":false},
          {"tag_name":"v0.2.0-beta.9","draft":false,"prerelease":true},
          {"tag_name":"v0.2.0","draft":false,"prerelease":false,"html_url":"https://example.com"},
          {"tag_name":"https://example.com","draft":false,"prerelease":false},
          {"tag_name":"0.1.0","draft":false,"prerelease":false}
        ]
        """.utf8)
        let releases = try JSONDecoder().decode([GitHubRelease].self, from: payload)
        let beta = ReleaseVersion("0.2.0-beta.1")!, stable = ReleaseVersion("0.2.0")!
        precondition(GitHubRelease.latest(in: releases, for: beta) == "v0.2.0")
        precondition(GitHubRelease.page(for: "v0.2.0")?.absoluteString == "https://github.com/georgisman/JSpace/releases/tag/v0.2.0")
        let upcoming = releases + [GitHubRelease(tag: "v0.3.0-beta.2", draft: false, prerelease: false),
                                   GitHubRelease(tag: "0.2.1", draft: false, prerelease: true)]
        precondition(GitHubRelease.latest(in: upcoming, for: beta) == "v0.3.0-beta.2")
        precondition(GitHubRelease.latest(in: upcoming, for: stable) == "v0.2.0")
        precondition(GitHubRelease.latest(in: [], for: beta) == nil)
        print("PASS  GitHub response decoding, draft exclusion, stable and prerelease channels, trusted links")

        let suite = "JSpace.Updates.tests." + UUID().uuidString
        let preferences = UserDefaults(suiteName: suite)!
        defer { preferences.removePersistentDomain(forName: suite) }
        var requests = 0
        let candidate = GitHubRelease(tag: "v9000.0.0", draft: false, prerelease: false)
        let checker = UpdateChecker(defaults: preferences) {
            requests += 1
            return [candidate]
        }
        checker.start()
        checker.start()
        checker.check()
        try await waitUntilIdle(checker)
        precondition(requests == 1 && checker.available == "9000.0.0" && checker.status == .available)
        checker.start()
        let nextLaunch = UpdateChecker(defaults: preferences) {
            requests += 1
            return []
        }
        nextLaunch.start()
        precondition(nextLaunch.available == checker.available && nextLaunch.status == .available)
        precondition(requests == 1 && nextLaunch.automatic)
        nextLaunch.automatic = false
        let disabled = UpdateChecker(defaults: preferences) {
            requests += 1
            return []
        }
        disabled.start()
        precondition(disabled.status != .checking && !disabled.automatic)
        disabled.check()
        try await waitUntilIdle(disabled)
        precondition(requests == 2 && disabled.available == nil && disabled.status == .noReleases)
        let failing = UpdateChecker(defaults: preferences) { throw URLError(.notConnectedToInternet) }
        failing.check()
        try await waitUntilIdle(failing)
        precondition(failing.status == .failed)
        let current = UpdateChecker(defaults: preferences) {
            [GitHubRelease(tag: "v" + UpdateChecker.currentVersion, draft: true, prerelease: true, body: "draft"),
             GitHubRelease(tag: "v" + UpdateChecker.currentVersion, draft: false, prerelease: true, body: "New features")]
        }
        current.check()
        try await waitUntilIdle(current)
        precondition(current.status == .current && current.installedNotes == "New features")
        precondition(UpdateChecker(defaults: preferences).installedNotes == "New features")
        let last = "updates." + UpdateChecker.currentVersion + ".lastAttempt"
        preferences.set(Date(timeIntervalSinceNow: -25 * 60 * 60), forKey: last)
        let due = UpdateChecker(defaults: preferences) {
            requests += 1
            return [candidate]
        }
        due.start()
        precondition(due.status == .idle && !due.automatic)
        due.automatic = true
        try await waitUntilIdle(due)
        precondition(requests == 3 && due.status == .available)
        preferences.set(Date(timeIntervalSinceNow: -25 * 60 * 60), forKey: last)
        let cancelled = UpdateChecker(defaults: preferences) {
            requests += 1
            return []
        }
        cancelled.start()
        precondition(cancelled.status == .checking)
        cancelled.automatic = false
        await Task.yield()
        precondition(requests == 3 && cancelled.status == .available)
        print("PASS  daily rate limit, repeat launches, manual override, opt-out, cancellation, empty and offline responses")
    }
}
