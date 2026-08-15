import Darwin
import Foundation

enum ApiSupervisor {
    static let label = "local.notifapi"
    static let healthURL = URL(string: "http://127.0.0.1:8787/health")!

    /// Ruta a `notif-api` tras `./install.sh` (LaunchAgent o marcador en Application Support).
    static var root: URL? {
        if let fromMarker = readMarkerRoot() { return fromMarker }
        if let fromPlist = readLaunchAgentRoot() { return fromPlist }
        return nil
    }

    static var python: URL? {
        guard let root else { return nil }
        return root.appending(path: ".venv/bin/python")
    }

    private static var attempted = false

    static func ensureRunning() async {
        if await isHealthy() { return }
        guard !attempted else { return }
        attempted = true

        if kickstart() {
            try? await Task.sleep(for: .seconds(1))
            if await isHealthy() { return }
        }

        spawnPython()
    }

    private static func markerURL() -> URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/Application Support/Registro/api-root")
    }

    private static func readMarkerRoot() -> URL? {
        let url = markerURL()
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let path = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !path.isEmpty else { return nil }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
            return nil
        }
        return URL(filePath: path)
    }

    private static func readLaunchAgentRoot() -> URL? {
        let plist = FileManager.default.homeDirectoryForCurrentUser
            .appending(path: "Library/LaunchAgents/\(label).plist")
        guard let data = try? Data(contentsOf: plist),
              let obj = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let path = obj["WorkingDirectory"] as? String
        else { return nil }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir), isDir.boolValue else {
            return nil
        }
        return URL(filePath: path)
    }

    private static func isHealthy() async -> Bool {
        var request = URLRequest(url: healthURL)
        request.timeoutInterval = 1.5
        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            return response is HTTPURLResponse
        } catch {
            return false
        }
    }

    private static func kickstart() -> Bool {
        let process = Process()
        process.executableURL = URL(filePath: "/bin/launchctl")
        process.arguments = ["kickstart", "-k", "gui/\(getuid())/\(label)"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    private static func spawnPython() {
        guard let root, let python, FileManager.default.isExecutableFile(atPath: python.path) else { return }
        let process = Process()
        process.executableURL = URL(filePath: "/bin/zsh")
        process.arguments = [
            "-c",
            "nohup '\(python.path)' -m app >/tmp/notif-api.spawn.log 2>&1 &",
        ]
        process.currentDirectoryURL = root
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try? process.run()
        process.waitUntilExit()
    }
}
