import SwiftUI

struct NotificationRow: View {
    let item: NotificationItem
    var compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(item.sourceApp ?? item.bundleId ?? "App")
                    .font(.subheadline.weight(.semibold))
                if item.isIPhone {
                    Text("iPhone")
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(.blue.opacity(0.15), in: Capsule())
                }
                Spacer()
                Text(item.receivedDate, format: .dateTime.hour().minute())
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(item.preview)
                .font(compact ? .caption : .body)
                .lineLimit(compact ? 2 : 3)
                .foregroundStyle(.primary)
        }
        .padding(.vertical, 2)
    }
}
