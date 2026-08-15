import Foundation

enum APIError: LocalizedError {
    case offline
    case blocked(String)
    case http(Int, String)
    case decoding

    var errorDescription: String? {
        switch self {
        case .offline:
            "API apagada. Instalala o rearrancala con:\ncd notif-api && ./install.sh"
        case .blocked(let help):
            help
        case .http(let code, let body):
            "HTTP \(code): \(body)"
        case .decoding:
            "No se pudo leer la respuesta de la API."
        }
    }
}

struct APIClient: Sendable {
    var baseURL = URL(string: "http://127.0.0.1:8787")!

    static let startCommand = "cd notif-api && ./install.sh"

    func getHealth() async throws -> HealthResponse {
        try await get(path: "/health")
    }

    func getSettings() async throws -> SettingsPayload {
        try await get(path: "/settings")
    }

    func putSettings(_ payload: SettingsPayload) async throws -> SettingsPayload {
        var request = URLRequest(url: baseURL.appending(path: "/settings"))
        request.httpMethod = "PUT"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 4
        request.httpBody = try JSONEncoder().encode(payload)
        return try await send(request)
    }

    func getNotifications(app: String? = nil, limit: Int = 200, since: String? = nil) async throws -> NotificationsResponse {
        var components = URLComponents(url: baseURL.appending(path: "/notifications"), resolvingAgainstBaseURL: false)!
        var items = [URLQueryItem(name: "limit", value: String(limit))]
        if let app, !app.isEmpty {
            items.append(URLQueryItem(name: "app", value: app))
        }
        if let since {
            items.append(URLQueryItem(name: "since", value: since))
        }
        components.queryItems = items
        return try await get(url: components.url!)
    }

    func getApps() async throws -> AppsResponse {
        try await get(path: "/apps")
    }

    func exportJSONL(app: String? = nil) async throws -> Data {
        var components = URLComponents(url: baseURL.appending(path: "/export.jsonl"), resolvingAgainstBaseURL: false)!
        if let app, !app.isEmpty {
            components.queryItems = [URLQueryItem(name: "app", value: app)]
        }
        let (data, response) = try await URLSession.shared.data(from: components.url!)
        guard let http = response as? HTTPURLResponse else { throw APIError.offline }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        return data
    }

    private func get<T: Decodable>(path: String) async throws -> T {
        try await get(url: baseURL.appending(path: path))
    }

    private func get<T: Decodable>(url: URL) async throws -> T {
        var request = URLRequest(url: url)
        request.timeoutInterval = 4
        return try await send(request)
    }

    private func send<T: Decodable>(_ request: URLRequest) async throws -> T {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw APIError.offline
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.offline }
        if http.statusCode == 403 {
            let help = (try? JSONDecoder().decode(HealthResponse.self, from: data).help)
                ?? String(data: data, encoding: .utf8)
                ?? "Acceso completo al disco denegado."
            throw APIError.blocked(help)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decoding
        }
    }
}
