import SwiftUI

struct SettingsView: View {
    @Environment(RegistroModel.self) private var model

    var body: some View {
        Form {
            Section("Archivar") {
                Toggle("WhatsApp", isOn: toggleBinding(\.whatsAppEnabled))
                Text(AppPreset.whatsApp.detail)
                    .foregroundStyle(.secondary)
                Toggle("Instagram", isOn: toggleBinding(\.instagramEnabled))
                Text(AppPreset.instagram.detail)
                    .foregroundStyle(.secondary)
                Toggle("TikTok", isOn: toggleBinding(\.tikTokEnabled))
                Text(AppPreset.tikTok.detail)
                    .foregroundStyle(.secondary)
            }

            Section("Notas") {
                Text("WhatsApp del iPhone no se espeja porque WhatsApp está instalado en el Mac. Se archiva la app de Mac (y Web si llega aviso).")
                Text("Instagram y TikTok requieren iPhone Mirroring, “Permitir notificaciones del iPhone” y “Mostrar en Mac”. Pueden figurar como awaiting (0 avisos) hasta que el Mac los reciba.")
            }

            Section("API") {
                LabeledContent("Estado", value: apiStatus)
                LabeledContent("Guardados", value: "\(model.health?.stored ?? 0)")
                if let error = model.health?.lastError, !error.isEmpty {
                    Text(error).foregroundStyle(.secondary)
                }
                if model.apiOffline || model.health?.fdaDenied == true {
                    Text(model.health?.help ?? APIClient.startCommand)
                        .font(.system(.footnote, design: .monospaced))
                        .textSelection(.enabled)
                }
                Text("Arranque:\n\(APIClient.startCommand)")
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 420, minHeight: 360)
        .padding()
        .task {
            await model.refresh()
        }
    }

    private func toggleBinding(_ keyPath: ReferenceWritableKeyPath<RegistroModel, Bool>) -> Binding<Bool> {
        Binding(
            get: { model[keyPath: keyPath] },
            set: { value in
                model[keyPath: keyPath] = value
                Task { await model.saveToggles() }
            }
        )
    }

    private var apiStatus: String {
        if model.apiOffline { return "Apagada" }
        if model.health?.isBlocked == true { return "Bloqueada (FDA)" }
        if model.statusOK { return "OK" }
        return "Desconocido"
    }
}
