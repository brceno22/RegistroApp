import SwiftUI
import AppKit

struct MenuPanelView: View {
    @Environment(RegistroModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Circle()
                    .fill(model.statusOK ? Color.green : Color.red)
                    .frame(width: 8, height: 8)
                Text(statusText)
                    .font(.headline)
                Spacer()
            }

            if let message = model.connectionError, !model.statusOK {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Divider()

            if model.menuPreview.isEmpty {
                Text("Sin avisos todavía.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80, alignment: .center)
            } else {
                List(model.menuPreview) { item in
                    NotificationRow(item: item, compact: true)
                }
                .listStyle(.plain)
            }

            HStack {
                Button("Abrir Registro") {
                    openWindow(id: "main")
                }
                .keyboardShortcut("o")
                Spacer()
                Button("Salir") {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .padding(12)
        .frame(width: 360, height: 420)
        .task {
            model.startPolling()
            await model.refresh()
        }
    }

    private var statusText: String {
        if model.apiOffline { return "API apagada" }
        if model.health?.isBlocked == true { return "API bloqueada" }
        if model.statusOK { return "API activa" }
        return "Conectando…"
    }
}
