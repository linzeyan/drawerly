import CoreData
import SwiftUI

struct LocationRow: View {
    @ObservedObject var location: Location
    var isShared = false
    var isDeleting = false
    @State private var showsProgress = false

    var body: some View {
        Group {
            if isDeleting {
                row.accessibilityElement(children: .combine)
            } else {
                row
            }
        }
        .task(id: isDeleting) {
            showsProgress = false
            guard isDeleting, (try? await Task.sleep(for: .milliseconds(250))) != nil else { return }
            withAnimation(.easeOut(duration: 0.2)) { showsProgress = true }
        }
    }

    private var row: some View {
        HStack(spacing: 12) {
            CodeChip(code: location.code)
                .opacity(isDeleting ? 0.4 : 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(location.name)
                    .foregroundStyle(.primary)
                    .opacity(isDeleting ? 0.4 : 1)
                if isDeleting && showsProgress {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityHidden(true)
                        Text("刪除中")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .transition(.opacity)
                } else if let summary {
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .opacity(isDeleting ? 0.4 : 1)
                }
            }
            if isShared {
                Spacer(minLength: 8)
                Image(systemName: "person.2.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("已和家人共享"))
            }
        }
        .padding(.vertical, 2)
    }

    private var summary: String? {
        let places = location.children?.count ?? 0
        let things = location.items?.count ?? 0
        switch (places, things) {
        case (0, 0): return nil
        case (_, 0): return String(localized: "\(places) 個位置")
        case (0, _): return String(localized: "\(things) 件物品")
        default: return String(localized: "\(places) 個位置") + " · " + String(localized: "\(things) 件物品")
        }
    }
}

struct ItemRow: View {
    @ObservedObject var item: Item
    var showsPath = false

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            PhotoThumbnail(data: item.thumbnail)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .foregroundStyle(.primary)
                if showsPath, let location = item.location {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        CodeChip(code: location.code)
                        Text(location.pathText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                } else if let detail {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                if let expiresAt = item.expiresAt {
                    ExpiryText(date: expiresAt)
                }
                if ReminderPlanner.isLow(quantity: item.quantity, threshold: item.lowStockThreshold) {
                    StatusText(
                        text: Text("快用完了，剩 \(item.quantity)"), systemImage: "arrow.down.circle", color: .orange)
                }
            }
            Spacer(minLength: 8)
            if item.quantity != 1 {
                Text("×\(item.quantity)")
                    .font(.body)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("數量 \(item.quantity)"))
            }
        }
        .padding(.vertical, 2)
    }

    private var detail: String? {
        let parts = [item.tagList.joined(separator: "、"), item.note].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

struct ExpiryText: View {
    let date: Date

    var body: some View {
        let expired = date < Calendar.current.startOfDay(for: .now)
        let day = date.formatted(date: .abbreviated, time: .omitted)
        StatusText(
            text: Text(expired ? "已過期 \(day)" : "到期 \(day)"),
            systemImage: expired ? "exclamationmark.circle" : "calendar",
            color: expired ? .red : .secondary)
    }
}

struct StatusText: View {
    let text: Text
    let systemImage: String
    let color: Color

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: systemImage)
                .accessibilityHidden(true)
            text
        }
        .font(.footnote)
        .foregroundStyle(color)
    }
}
