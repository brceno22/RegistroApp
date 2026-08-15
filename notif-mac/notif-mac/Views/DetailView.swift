import SwiftUI

struct DetailView: View {
    let item: NotificationItem

    var body: some View {
        Form {
            Section("Origen") {
                LabeledContent("App", value: item.sourceApp ?? "—")
                LabeledContent("Bundle", value: item.bundleId ?? "—")
                LabeledContent("Dispositivo", value: item.isIPhone ? "iPhone" : "Mac")
                LabeledContent("Origen", value: item.origin ?? "—")
                LabeledContent("Recibida") {
                    Text(item.receivedDate, format: .dateTime.year().month().day().hour().minute().second())
                }
                if let host = item.hostBundleId {
                    LabeledContent("Host Continuity", value: host)
                }
            }
            Section("Contenido") {
                if let title = item.title {
                    LabeledContent("Título", value: title)
                }
                if let subtitle = item.subtitle {
                    LabeledContent("Subtítulo", value: subtitle)
                }
                if let body = item.body {
                    Text(body)
                        .textSelection(.enabled)
                }
            }
            Section("JSON") {
                Text(jsonText)
                    .font(.system(.footnote, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Detalle")
    }

    private var jsonText: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        guard let data = try? encoder.encode(item), let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }
}
