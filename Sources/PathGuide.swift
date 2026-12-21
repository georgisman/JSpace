import Foundation

enum PathGuide {
    case system, library, personal, cache, program, ordinary

    static func classify(_ path: String, cache: Bool = false) -> Self {
        var parts = path.lowercased().split(separator: "/")
        if parts.first == "volumes", parts.count > 1 { parts.removeFirst(2) }
        guard let first = parts.first else { return .system }
        if ["system", "library", "private", "bin", "sbin", "usr", "etc", "dev", "var", "tmp",
            "cores", "opt", "boot", "network", "volumes", "mach_kernel", "vm", "preboot",
            "recovery", ".spotlight-v100", ".fseventsd", ".documentrevisions-v100", ".trashes"].contains(first)
            || parts.contains(".timemachine") || parts.contains("backups.backupdb") { return .system }
        if first == "applications" || parts.contains(where: { $0.hasSuffix(".app") }) { return .program }
        if parts.contains(where: { $0.hasSuffix(".photoslibrary") || $0.hasSuffix(".fcpbundle") ||
            $0.hasSuffix(".lrcat") || $0.hasSuffix("smart previews.lrdata") ||
            ["mobile documents", "cloudstorage", "mobilesync", "mail", "messages", "keychains",
             ".ssh", ".gnupg", ".aws", "group containers", "containers"].contains($0) }) { return .personal }
        if cache || parts.contains("caches") || parts.contains(".cache") { return .cache }
        if parts.contains("library") || (first == "users" && parts.count <= 2) { return .library }
        return .ordinary
    }

    var symbol: String {
        switch self {
        case .system: return "lock.shield.fill"
        case .personal, .library: return "exclamationmark.triangle.fill"
        case .cache: return "arrow.triangle.2.circlepath"
        case .program: return "app.badge"
        case .ordinary: return "info.circle"
        }
    }
    var label: String {
        switch self {
        case .system: return tr("Системные данные", "System data")
        case .personal: return tr("Важные данные", "Important data")
        case .library: return tr("Данные пользователя", "User data")
        case .cache: return tr("Кэш", "Cache")
        case .program: return tr("Программы", "Applications")
        case .ordinary: return tr("Проверь содержимое", "Inspect contents")
        }
    }
    var advice: String {
        switch self {
        case .system: return tr("Не удаляй вручную. Эти файлы могут понадобиться macOS, службам или резервным копиям.", "Leave these files in place. macOS, services or backups may depend on them.")
        case .personal: return tr("Здесь могут быть оригиналы, проекты, пароли или облачные файлы. Удаление может затронуть другие устройства.", "May contain originals, projects, credentials or synced files. Changes can affect other devices.")
        case .library: return tr("Здесь могут храниться настройки и документы. Не удаляй папку целиком.", "May contain documents and settings. Keep the parent folder intact.")
        case .cache: return tr("Проверь содержимое. Очищай через настройки программы, если это возможно.", "Inspect the contents. Use the app’s cache controls when available.")
        case .program: return tr("Не удаляй части программы вручную. Проверь её в разделе «Удаление программ».", "Keep application bundles intact. Review the app in Uninstall apps.")
        case .ordinary: return tr("Проверь содержимое и резервную копию перед удалением.", "Review the contents and your backup before removing anything.")
        }
    }
    var hint: String { label + " · " + advice }
}
