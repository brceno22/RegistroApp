import SwiftUI
import AppKit

struct MainWindowView: View {
    @Environment(RegistroModel.self) private var model

    var body: some View {
        @Bindable var model = model
        return NavigationSplitView {
            List(FilterTab.allCases, selection: $model.selectedTab) { tab in
                Text(tab.rawValue).tag(tab)
            }
            .navigationSplitViewColumnWidth(min: 140, ideal: 160)
        } content: {
            VStack(spacing: 0) {
                if model.apiOffline {
                    Banner(
                        text: "API apagada. Arrancala con:\n\(APIClient.startCommand)",
                        color: .red
                    )
                } else if model.health?.isBlocked == true {
                    Banner(
                        text: model.health?.help ?? "Acceso completo al disco denegado para Terminal o Cursor, no para esta app.",
                        color: .orange
                    )
                }

                List(selection: $model.selectedID) {
                    ForEach(model.visibleNotifications) { item in
                        NotificationRow(item: item, compact: false)
                            .tag(item.id)
                    }
                }
                .searchable(text: $model.searchText, prompt: "Buscar texto o app")
            }
            .navigationSplitViewColumnWidth(min: 280, ideal: 360)
        } detail: {
            if let item = model.selectedItem {
                DetailView(item: item)
            } else {
                ContentUnavailableView("Selecciona un aviso", systemImage: "tray")
            }
        }
        .navigationTitle("Registro")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Exportar") {
                    Task { await saveExport() }
                }
            }
        }
        .task {
            model.startPolling()
            await model.refresh()
        }
    }

    private func saveExport() async {
        guard let url = await model.export() else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.plainText]
        panel.nameFieldStringValue = "notificaciones.jsonl"
        if panel.runModal() == .OK, let dest = panel.url {
            try? FileManager.default.removeItem(at: dest)
            try? FileManager.default.copyItem(at: url, to: dest)
        }
    }
}

struct Banner: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.white)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(color.opacity(0.85))
            .textSelection(.enabled)
    }
}
