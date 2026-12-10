import SwiftUI
import OpenLawyerCore

func eventTint(_ kind: String) -> Color {
    switch kind {
    case "schedule": return MTheme.teal
    case "content": return MTheme.amber
    case "client": return MTheme.green
    case "document": return MTheme.purple
    case "intel": return MTheme.red
    default: return MTheme.secondary
    }
}

func eventKindLabel(_ kind: String) -> String {
    switch kind {
    case "schedule": return "日程"
    case "content": return "内容"
    case "client": return "客户"
    case "document": return "文书"
    case "intel": return "资讯"
    default: return "工作"
    }
}

struct WorkTimelineView: View {
    let events: [WorkEvent]
    @Environment(\.dismiss) private var dismiss

    private var grouped: [(Date, [WorkEvent])] {
        let calendar = Calendar.current
        let dict = Dictionary(grouping: events) { calendar.startOfDay(for: $0.start) }
        return dict.keys.sorted().map { day in
            (day, dict[day]!.sorted { $0.start < $1.start })
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    ForEach(grouped, id: \.0) { day, items in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(day.formatted(.dateTime.month().day().weekday(.wide)))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(MTheme.text)

                            ForEach(items) { event in
                                eventRow(event)
                            }
                        }
                    }

                    if grouped.isEmpty {
                        Text("还没有工作安排")
                            .font(.system(size: 12))
                            .foregroundStyle(MTheme.muted)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 30)
                    }
                }
                .padding(16)
            }
            .background(MTheme.bg)
            .navigationTitle("工作安排")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func eventRow(_ event: WorkEvent) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(event.start.formatted(date: .omitted, time: .shortened))
                    .font(.mono(10))
                    .foregroundStyle(MTheme.text)
                Text(event.end.formatted(date: .omitted, time: .shortened))
                    .font(.mono(8))
                    .foregroundStyle(MTheme.muted)
            }
            .frame(width: 48, alignment: .trailing)

            Rectangle()
                .fill(eventTint(event.kind))
                .frame(width: 2)
                .cornerRadius(1)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(event.title)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(MTheme.text)
                    Spacer(minLength: 4)
                    Text(eventKindLabel(event.kind))
                        .font(.mono(8))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(eventTint(event.kind).opacity(0.13)))
                        .foregroundStyle(eventTint(event.kind))
                }
                if !event.detail.isEmpty {
                    Text(event.detail)
                        .font(.system(size: 10.5))
                        .foregroundStyle(MTheme.secondary)
                        .lineSpacing(3)
                }
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(MTheme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(MTheme.border, lineWidth: 1)
        )
    }
}
