import Foundation
import Observation

@MainActor
@Observable
final class RegistroModel {
    var health: HealthResponse?
    var settings: SettingsPayload?
    var notifications: [NotificationItem] = []
    var apps: AppsResponse?
    var connectionError: String?
    var apiOffline = false
    var selectedTab: FilterTab = .all
    var searchText = ""
    var selectedID: String?
    var whatsAppEnabled = true
    var instagramEnabled = true
    var tikTokEnabled = true
    var isSavingSettings = false

    private let client = APIClient()
    private var pollTask: Task<Void, Never>?

    var selectedItem: NotificationItem? {
        notifications.first { $0.id == selectedID }
    }

    var visibleNotifications: [NotificationItem] {
        notifications.filter { item in
            selectedTab.matches(item) && matchesSearch(item)
        }
    }

    var menuPreview: [NotificationItem] {
        Array(visibleNotifications.prefix(8))
    }

    var statusSymbol: String {
        if apiOffline { return "circle.fill" }
        if health?.isBlocked == true { return "exclamationmark.circle.fill" }
        if health?.isOK == true { return "circle.fill" }
        return "circle"
    }

    var statusOK: Bool {
        !apiOffline && health?.isOK == true
    }

    func startPolling() {
        guard pollTask == nil else { return }
        pollTask = Task { [weak self] in
            await ApiSupervisor.ensureRunning()
            while !Task.isCancelled {
                await self?.refresh()
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    func refresh() async {
        do {
            let health = try await client.getHealth()
            apiOffline = false
            connectionError = nil
            self.health = health
            if health.isBlocked {
                connectionError = health.help
            }
            let settings = try await client.getSettings()
            self.settings = settings
            applyToggles(from: settings)
            if health.isOK {
                notifications = try await client.getNotifications(limit: 500).notifications
                apps = try? await client.getApps()
            }
        } catch APIError.offline {
            apiOffline = true
            health = nil
            connectionError = APIError.offline.errorDescription
        } catch {
            apiOffline = false
            connectionError = error.localizedDescription
        }
    }

    func saveToggles() async {
        isSavingSettings = true
        defer { isSavingSettings = false }
        var bundleIds: [String] = []
        var patterns: [String] = []
        if whatsAppEnabled {
            bundleIds.append(contentsOf: AppPreset.whatsApp.bundleIds)
            patterns.append(contentsOf: AppPreset.whatsApp.patterns)
        }
        if instagramEnabled {
            bundleIds.append(contentsOf: AppPreset.instagram.bundleIds)
        }
        if tikTokEnabled {
            bundleIds.append(contentsOf: AppPreset.tikTok.bundleIds)
        }
        do {
            settings = try await client.putSettings(SettingsPayload(bundleIds: bundleIds, patterns: patterns))
            await refresh()
        } catch {
            connectionError = error.localizedDescription
        }
    }

    func export(app: String? = nil) async -> URL? {
        do {
            let data = try await client.exportJSONL(app: app)
            let name = app.map { "notificaciones-\($0).jsonl" } ?? "notificaciones.jsonl"
            let url = FileManager.default.temporaryDirectory.appending(path: name)
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            connectionError = error.localizedDescription
            return nil
        }
    }

    private func applyToggles(from settings: SettingsPayload) {
        whatsAppEnabled = AppPreset.whatsApp.isEnabled(in: settings)
        instagramEnabled = AppPreset.instagram.isEnabled(in: settings)
        tikTokEnabled = AppPreset.tikTok.isEnabled(in: settings)
    }

    private func matchesSearch(_ item: NotificationItem) -> Bool {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return true }
        return item.preview.localizedCaseInsensitiveContains(query)
            || (item.sourceApp ?? "").localizedCaseInsensitiveContains(query)
            || (item.bundleId ?? "").localizedCaseInsensitiveContains(query)
    }
}
