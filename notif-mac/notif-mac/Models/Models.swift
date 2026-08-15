import Foundation

struct HealthResponse: Codable, Sendable {
    var status: String
    var watcher: Bool?
    var dbReadable: Bool?
    var fdaDenied: Bool?
    var stored: Int?
    var allowedApps: [String]?
    var patterns: [String]?
    var lastError: String?
    var help: String?

    var isOK: Bool { status == "ok" }
    var isBlocked: Bool { status == "blocked" }
}

struct SettingsPayload: Codable, Equatable, Sendable {
    var bundleIds: [String]
    var patterns: [String]
}

struct NotificationsResponse: Codable, Sendable {
    var count: Int
    var notifications: [NotificationItem]
}

struct NotificationItem: Codable, Identifiable, Hashable, Sendable {
    var id: String
    var receivedAt: String
    var bundleId: String?
    var sourceApp: String?
    var sourceDevice: String?
    var origin: String?
    var title: String?
    var subtitle: String?
    var body: String?
    var hostBundleId: String?

    var preview: String {
        let parts = [title, subtitle, body].compactMap { value -> String? in
            guard let value else { return nil }
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        return parts.isEmpty ? "(sin texto)" : parts.joined(separator: " · ")
    }

    var isIPhone: Bool {
        sourceDevice == "iphone" || origin == "iphone-mirror"
    }

    var receivedDate: Date {
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: receivedAt) { return date }
        iso.formatOptions = [.withInternetDateTime]
        return iso.date(from: receivedAt) ?? .distantPast
    }
}

struct AppsResponse: Codable, Sendable {
    var count: Int?
    var settings: SettingsPayload?
    var stored: [String: Int]?
    var apps: [AppItem]
}

struct AppItem: Codable, Identifiable, Sendable {
    var bundleId: String
    var count: Int?
    var enabled: Bool?
    var exact: Bool?
    var iphone: Bool?
    var awaiting: Bool?

    var id: String { bundleId }
}

enum FilterTab: String, CaseIterable, Identifiable, Hashable {
    case all = "Todas"
    case whatsApp = "WhatsApp"
    case instagram = "Instagram"
    case tikTok = "TikTok"

    var id: String { rawValue }

    func matches(_ item: NotificationItem) -> Bool {
        let bundle = (item.bundleId ?? "").lowercased()
        let app = (item.sourceApp ?? "").lowercased()
        switch self {
        case .all: return true
        case .whatsApp: return bundle.contains("whatsapp") || app.contains("whatsapp")
        case .instagram: return bundle.contains("instagram") || app.contains("instagram")
        case .tikTok: return bundle.contains("musically") || bundle.contains("tiktok") || app.contains("tiktok")
        }
    }
}

enum AppPreset: String, CaseIterable, Identifiable {
    case whatsApp
    case instagram
    case tikTok

    var id: String { rawValue }

    var title: String {
        switch self {
        case .whatsApp: "WhatsApp"
        case .instagram: "Instagram"
        case .tikTok: "TikTok"
        }
    }

    var detail: String {
        switch self {
        case .whatsApp: "Mac + Web"
        case .instagram: "Solo iPhone"
        case .tikTok: "Solo iPhone"
        }
    }

    var bundleIds: [String] {
        switch self {
        case .whatsApp:
            [
                "net.whatsapp.WhatsApp",
                "net.whatsapp.whatsapp",
                "net.whatsapp.WhatsApp.Mac",
                "net.whatsapp.WhatsAppDesktop",
                "_web_center_:web.web.whatsapp.com",
            ]
        case .instagram:
            ["com.burbn.instagram"]
        case .tikTok:
            ["com.zhiliaoapp.musically"]
        }
    }

    var patterns: [String] {
        self == .whatsApp ? ["whatsapp"] : []
    }

    func isEnabled(in settings: SettingsPayload) -> Bool {
        let allowed = Set(settings.bundleIds.map { $0.lowercased() })
        let patterns = Set(settings.patterns.map { $0.lowercased() })
        if self == .whatsApp, patterns.contains("whatsapp") { return true }
        return bundleIds.contains { allowed.contains($0.lowercased()) }
    }
}
