import SwiftUI
import AppKit
import OpenLawyerCore

private enum DesktopCalendarMode: String, CaseIterable, Identifiable {
    case month = "月"
    case week = "周"
    case day = "日"
    case year = "年"

    var id: String { rawValue }
}

struct DesktopCalendarView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var mode: DesktopCalendarMode = .month
    @State private var selectedDate = Date()
    @State private var visibleMonth = Date()
    @State private var selectedEvent: WorkEvent?
    @State private var showNewEvent = false

    private let calendar = Calendar.current
    private let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
    private var monthColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
    }

    var body: some View {
        VStack(spacing: 0) {
            header

            Divider().overlay(Theme.border)

            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    switch mode {
                    case .month:
                        monthView
                    case .week:
                        weekView
                    case .day:
                        dayHeader
                    case .year:
                        yearView
                    }
                }
                .frame(maxWidth: .infinity, alignment: .top)

                eventPanel
                    .frame(width: 300)
            }
            .padding(18)
        }
        .frame(width: 940, height: 700)
        .background(Theme.bg)
        .sheet(item: $selectedEvent) { event in
            MacEventDetailView(event: event)
                .environmentObject(app)
        }
        .sheet(isPresented: $showNewEvent) {
            EventEditorSheet(existing: nil, defaultDate: selectedDate)
                .environmentObject(app)
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Text("日历")
                .scaledFont(size: 16, weight: .semibold)
                .foregroundStyle(Theme.text)

            Picker("", selection: $mode) {
                ForEach(DesktopCalendarMode.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 240)

            Spacer()

            Button("今天") {
                selectedDate = Date()
                visibleMonth = Date()
            }
            .buttonStyle(GhostButtonStyle())

            Button {
                showNewEvent = true
            } label: {
                Label("新建日程", systemImage: "plus")
                    .scaledFont(size: 11.5, weight: .medium)
            }
            .buttonStyle(PrimaryButtonStyle())

            Button("关闭") { dismiss() }
                .buttonStyle(GhostButtonStyle())
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
    }

    // MARK: - Month

    private var monthView: some View {
        VStack(spacing: 10) {
            HStack {
                Button { shiftMonth(-1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain)
                Spacer()
                Text(visibleMonth.formatted(.dateTime.year().month(.wide)))
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button { shiftMonth(1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.plain)
            }
            .foregroundStyle(Theme.secondary)

            LazyVGrid(columns: monthColumns, spacing: 4) {
                ForEach(weekdays, id: \.self) { day in
                    Text(day)
                        .scaledMono(9)
                        .foregroundStyle(Theme.muted)
                        .padding(.horizontal, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }

            LazyVGrid(columns: monthColumns, spacing: 4) {
                ForEach(Array(monthDays.enumerated()), id: \.offset) { _, date in
                    if let date {
                        dayCell(date)
                    } else {
                        Color.clear.frame(height: 56)
                    }
                }
            }
        }
        .panel(padding: 14)
    }

    private func dayCell(_ date: Date) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: selectedDate)
        let today = calendar.isDateInToday(date)
        let dayEvents = app.events.filter { calendar.isDate($0.start, inSameDayAs: date) }
        let tint = dayEvents.first.map { eventTint($0.kind) } ?? Theme.accent

        return Button {
            selectedDate = date
            visibleMonth = date
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text("\(calendar.component(.day, from: date))")
                    .scaledFont(size: 12, weight: selected ? .semibold : .regular)
                HStack(spacing: 3) {
                    ForEach(Array(dayEvents.prefix(3))) { event in
                        Circle()
                            .fill(selected ? Theme.onAccent : eventTint(event.kind))
                            .frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: 56)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Theme.accent : (today ? Theme.panelAlt : Color.clear))
            )
            .foregroundStyle(selected ? Theme.onAccent : Theme.text)
            .overlay(alignment: .bottomLeading) {
                if !selected && !dayEvents.isEmpty {
                    Rectangle()
                        .fill(tint.opacity(0.35))
                        .frame(height: 1)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var monthDays: [Date?] {
        guard let start = calendar.date(from: calendar.dateComponents([.year, .month], from: visibleMonth)),
              let range = calendar.range(of: .day, in: .month, for: start) else {
            return []
        }
        let firstWeekday = calendar.component(.weekday, from: start)
        var cells: [Date?] = Array(repeating: nil, count: firstWeekday - 1)
        for day in range {
            cells.append(calendar.date(byAdding: .day, value: day - 1, to: start))
        }
        while cells.count % 7 != 0 { cells.append(nil) }
        return cells
    }

    private func shiftMonth(_ delta: Int) {
        if let next = calendar.date(byAdding: .month, value: delta, to: visibleMonth) {
            visibleMonth = next
        }
    }

    // MARK: - Week

    private var weekView: some View {
        let start = calendar.dateInterval(of: .weekOfYear, for: selectedDate)?.start ?? selectedDate
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }

        return VStack(spacing: 10) {
            HStack {
                Button { shiftWeek(-1, from: start) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain)
                Spacer()
                Text("\(start.formatted(.dateTime.month().day())) – \(days.last?.formatted(.dateTime.month().day()) ?? "")")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button { shiftWeek(1, from: start) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.plain)
            }
            .foregroundStyle(Theme.secondary)

            HStack(spacing: 8) {
                ForEach(days, id: \.self) { day in
                    let selected = calendar.isDate(day, inSameDayAs: selectedDate)
                    Button {
                        selectedDate = day
                    } label: {
                        VStack(spacing: 4) {
                            Text(day.formatted(.dateTime.weekday(.narrow)))
                                .scaledMono(9)
                            Text(day.formatted(.dateTime.day()))
                                .scaledFont(size: 16, weight: .semibold)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 62)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(selected ? Theme.accent : Theme.panelAlt)
                        )
                        .foregroundStyle(selected ? Theme.onAccent : Theme.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .panel(padding: 14)
    }

    private func shiftWeek(_ delta: Int, from start: Date) {
        if let next = calendar.date(byAdding: .weekOfYear, value: delta, to: start) {
            selectedDate = next
        }
    }

    // MARK: - Day

    private var dayHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(selectedDate.formatted(.dateTime.year().month().day().weekday(.wide)))
                .scaledFont(size: 20, weight: .semibold)
                .foregroundStyle(Theme.text)
            Text("共 \(dayEvents.count) 项安排")
                .scaledMono(10)
                .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(padding: 16)
    }

    // MARK: - Year

    private var yearView: some View {
        let year = calendar.component(.year, from: visibleMonth)
        let months = (1...12).compactMap { month -> Date? in
            var components = DateComponents()
            components.year = year
            components.month = month
            components.day = 1
            return calendar.date(from: components)
        }

        return VStack(spacing: 12) {
            HStack {
                Button { visibleMonth = calendar.date(byAdding: .year, value: -1, to: visibleMonth) ?? visibleMonth }
                    label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain)
                Spacer()
                Text("\(String(year)) 年")
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button { visibleMonth = calendar.date(byAdding: .year, value: 1, to: visibleMonth) ?? visibleMonth }
                    label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.plain)
            }
            .foregroundStyle(Theme.secondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(months, id: \.self) { month in
                    let count = app.events.filter {
                        calendar.component(.month, from: $0.start) == calendar.component(.month, from: month)
                        && calendar.component(.year, from: $0.start) == year
                    }.count
                    Button {
                        visibleMonth = month
                        selectedDate = month
                        mode = .month
                    } label: {
                        VStack(spacing: 4) {
                            Text(month.formatted(.dateTime.month(.wide)))
                                .scaledFont(size: 12, weight: .medium)
                            Text(count == 0 ? "无安排" : "\(count) 项")
                                .scaledMono(9)
                                .foregroundStyle(count == 0 ? Theme.muted : Theme.accent)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 18)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Theme.panelAlt)
                        )
                        .foregroundStyle(Theme.text)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .panel(padding: 14)
    }

    // MARK: - Events panel

    private var dayEvents: [WorkEvent] {
        app.events
            .filter { $0.status != "cancelled" && calendar.isDate($0.start, inSameDayAs: selectedDate) }
            .sorted { $0.start < $1.start }
    }

    private var eventPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(selectedDate.formatted(.dateTime.month().day().weekday(.wide)))
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                Text("\(dayEvents.count) 项")
                    .scaledMono(9)
                    .foregroundStyle(Theme.muted)
            }

            if dayEvents.isEmpty {
                Text("这一天没有安排")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(dayEvents) { event in
                            Button {
                                selectedEvent = event
                            } label: {
                            HStack(alignment: .top, spacing: 9) {
                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(event.start.formatted(date: .omitted, time: .shortened))
                                        .scaledMono(10)
                                        .foregroundStyle(Theme.text)
                                    Text(event.end.formatted(date: .omitted, time: .shortened))
                                        .scaledMono(8)
                                        .foregroundStyle(Theme.muted)
                                }
                                .frame(width: 44, alignment: .trailing)

                                Rectangle()
                                    .fill(eventTint(event.kind))
                                    .frame(width: 2)
                                    .cornerRadius(1)

                                VStack(alignment: .leading, spacing: 3) {
                                    Text(event.title)
                                        .scaledFont(size: 12, weight: .medium)
                                        .foregroundStyle(event.isDone ? Theme.muted : Theme.text)
                                        .strikethrough(event.isDone)
                                    if let contact = app.contacts.first(where: { $0.id == event.contactId }) {
                                        Text(contact.name)
                                            .scaledFont(size: 10)
                                            .foregroundStyle(Theme.accent)
                                    }
                                    if !event.detail.isEmpty {
                                        Text(event.detail)
                                            .scaledFont(size: 10)
                                            .foregroundStyle(Theme.secondary)
                                            .lineLimit(2)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Theme.panelAlt.opacity(0.6))
                            )
                            .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .panel(padding: 14)
    }

}

func eventTint(_ kind: String) -> Color {
    switch kind {
    case "schedule": return Theme.teal
    case "content": return Theme.amber
    case "client": return Theme.green
    case "document": return Theme.purple
    case "intel": return Theme.red
    default: return Theme.secondary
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


struct MacEventDetailView: View {
    let event: WorkEvent
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var showEdit = false

    private var current: WorkEvent {
        app.events.first { $0.id == event.id } ?? event
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(eventKindLabel(current.kind))
                    .scaledMono(9)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(eventTint(current.kind).opacity(0.14)))
                    .foregroundStyle(eventTint(current.kind))
                if current.isDone {
                    Text("已完成")
                        .scaledMono(9)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Theme.green.opacity(0.14)))
                        .foregroundStyle(Theme.green)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            Text(current.title)
                .scaledFont(size: 20, weight: .semibold)
                .foregroundStyle(Theme.text)

            Text("\(current.start.formatted(date: .abbreviated, time: .shortened)) – \(current.end.formatted(date: .omitted, time: .shortened))")
                .scaledMono(10)
                .foregroundStyle(Theme.secondary)

            if !current.location.isEmpty {
                detailLine("地点", current.location)
            }
            if let contact = app.contacts.first(where: { $0.id == current.contactId }) {
                detailLine("客户", contact.name)
            }
            if let matter = app.matters.first(where: { $0.id == current.matterId }) {
                detailLine("事项", matter.title)
            }
            if !current.detail.isEmpty {
                Text(current.detail)
                    .scaledFont(size: 12)
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(4)
            }

            HStack(spacing: 8) {
                Button(current.isDone ? "恢复待办" : "标记完成") {
                    app.toggleEventDone(current)
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("编辑") { showEdit = true }
                    .buttonStyle(GhostButtonStyle())
                Spacer()
                Button("删除") {
                    app.deleteEvent(current)
                    dismiss()
                }
                .buttonStyle(DangerButtonStyle())
            }

            if let assistant = app.assistants.first(where: { $0.id == current.assistantId }),
               current.source == "ai" {
                HStack(spacing: 10) {
                    AssistantAvatar(assistant: assistant, size: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(assistant.name)
                            .scaledFont(size: 12, weight: .medium)
                            .foregroundStyle(Theme.text)
                        Text("由助理从对话加入日历")
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.muted)
                    }
                    Spacer()
                    Button("和它对话") {
                        app.selectedAssistantID = assistant.id
                        app.section = .chat
                        dismiss()
                    }
                    .buttonStyle(GhostButtonStyle())
                }
                .padding(10)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.panel)
                )
            }
        }
        .padding(22)
        .frame(width: 480)
        .background(Theme.bg)
        .sheet(isPresented: $showEdit) {
            EventEditorSheet(existing: current, defaultDate: current.start)
                .environmentObject(app)
        }
    }

    private func detailLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.muted)
                .frame(width: 34, alignment: .leading)
            Text(value)
                .scaledFont(size: 11.5)
                .foregroundStyle(Theme.text)
            Spacer(minLength: 0)
        }
    }
}
