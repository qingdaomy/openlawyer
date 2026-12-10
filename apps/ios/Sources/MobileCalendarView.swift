import SwiftUI
import OpenLawyerCore
import UserNotifications

enum CalendarMode: String, CaseIterable, Identifiable {
    case month = "月"
    case week = "周"
    case day = "日"
    case year = "年"

    var id: String { rawValue }
}

struct MobileCalendarView: View {
    @EnvironmentObject var state: MobileState

    @State private var mode: CalendarMode = .month
    @State private var selectedDate = Date()
    @State private var visibleMonth = Date()
    @State private var showAdd = false
    @State private var selectedEvent: WorkEvent?
    @State private var reminderOn = UserDefaults.standard.bool(forKey: "calendar_reminder")

    private let calendar = Calendar.current
    private let weekdays = ["日", "一", "二", "三", "四", "五", "六"]

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $mode) {
                ForEach(CalendarMode.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch mode {
                    case .month:
                        monthView
                        eventList
                    case .week:
                        weekView
                        eventList
                    case .day:
                        dayView
                        eventList
                    case .year:
                        yearView
                    }
                }
                .padding(16)
            }
        }
        .background(MTheme.bg)
        .navigationTitle("日历")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("今天") {
                    selectedDate = Date()
                    visibleMonth = Date()
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 14) {
                    Button {
                        toggleReminder()
                    } label: {
                        Image(systemName: reminderOn ? "bell.fill" : "bell")
                    }
                    Button {
                        showAdd = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddEventSheet(date: selectedDate)
                .environmentObject(state)
        }
        .sheet(item: $selectedEvent) { event in
            EventDetailSheet(event: event)
                .environmentObject(state)
        }
        .onChange(of: state.events.count) { _, _ in
            if reminderOn {
                ReminderScheduler.schedule(events: state.events)
            }
        }
    }

    // MARK: - Month

    private var monthView: some View {
        VStack(spacing: 8) {
            HStack {
                Button { shiftMonth(-1) } label: { Image(systemName: "chevron.left") }
                Spacer()
                Text(visibleMonth.formatted(.dateTime.year().month(.wide)))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                Spacer()
                Button { shiftMonth(1) } label: { Image(systemName: "chevron.right") }
            }
            .foregroundStyle(MTheme.secondary)

            HStack(spacing: 0) {
                ForEach(weekdays, id: \.self) { day in
                    Text(day)
                        .font(.mono(9))
                        .foregroundStyle(MTheme.muted)
                        .frame(maxWidth: .infinity)
                }
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(Array(monthDays.enumerated()), id: \.offset) { _, date in
                    if let date {
                        dayCell(date)
                    } else {
                        Color.clear.frame(height: 34)
                    }
                }
            }
        }
        .mCard(padding: 12)
    }

    private func dayCell(_ date: Date) -> some View {
        let selected = calendar.isDate(date, inSameDayAs: selectedDate)
        let today = calendar.isDateInToday(date)
        let hasEvent = state.events.contains { calendar.isDate($0.start, inSameDayAs: date) }
        let tint = state.events.first { calendar.isDate($0.start, inSameDayAs: date) }
            .map { eventTint($0.kind) } ?? MTheme.accent

        return Button {
            selectedDate = date
            visibleMonth = date
        } label: {
            VStack(spacing: 2) {
                Text("\(calendar.component(.day, from: date))")
                    .font(.system(size: 12, weight: selected ? .semibold : .regular))
                Circle()
                    .fill(selected ? Color(hex: 0x0B0D12) : (hasEvent ? tint : Color.clear))
                    .frame(width: 4, height: 4)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 34)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? MTheme.accent : (today ? MTheme.panelAlt : Color.clear))
            )
            .foregroundStyle(selected ? Color(hex: 0x0B0D12) : MTheme.text)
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
                Spacer()
                Text("\(start.formatted(.dateTime.month().day())) – \(days.last?.formatted(.dateTime.month().day()) ?? "")")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                Spacer()
                Button { shiftWeek(1, from: start) } label: { Image(systemName: "chevron.right") }
            }
            .foregroundStyle(MTheme.secondary)

            HStack(spacing: 6) {
                ForEach(days, id: \.self) { day in
                    let selected = calendar.isDate(day, inSameDayAs: selectedDate)
                    Button {
                        selectedDate = day
                    } label: {
                        VStack(spacing: 3) {
                            Text(day.formatted(.dateTime.weekday(.narrow)))
                                .font(.mono(9))
                            Text(day.formatted(.dateTime.day()))
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(selected ? MTheme.accent : MTheme.panelAlt)
                        )
                        .foregroundStyle(selected ? Color(hex: 0x0B0D12) : MTheme.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .mCard(padding: 12)
    }

    private func shiftWeek(_ delta: Int, from start: Date) {
        if let next = calendar.date(byAdding: .weekOfYear, value: delta, to: start) {
            selectedDate = next
        }
    }

    // MARK: - Day

    private var dayView: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(selectedDate.formatted(.dateTime.year().month().day().weekday(.wide)))
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(MTheme.text)
            Text("共 \(dayEvents.count) 项安排")
                .font(.mono(10))
                .foregroundStyle(MTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 14)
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
                Spacer()
                Text("\(String(year)) 年")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                Spacer()
                Button { visibleMonth = calendar.date(byAdding: .year, value: 1, to: visibleMonth) ?? visibleMonth }
                    label: { Image(systemName: "chevron.right") }
            }
            .foregroundStyle(MTheme.secondary)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(months, id: \.self) { month in
                    let count = state.events.filter {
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
                                .font(.system(size: 12, weight: .medium))
                            Text(count == 0 ? "无安排" : "\(count) 项")
                                .font(.mono(9))
                                .foregroundStyle(count == 0 ? MTheme.muted : MTheme.accent)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(MTheme.panelAlt)
                        )
                        .foregroundStyle(MTheme.text)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .mCard(padding: 12)
    }

    // MARK: - Events

    private var dayEvents: [WorkEvent] {
        state.events
            .filter { calendar.isDate($0.start, inSameDayAs: selectedDate) }
            .sorted { $0.start < $1.start }
    }

    private var eventList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("\(selectedDate.formatted(.dateTime.month().day().weekday(.wide))) 的安排")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                Spacer()
                Text("\(dayEvents.count) 项")
                    .font(.mono(9))
                    .foregroundStyle(MTheme.muted)
            }

            if dayEvents.isEmpty {
                Text("这一天没有安排")
                    .font(.system(size: 11))
                    .foregroundStyle(MTheme.muted)
                    .padding(.vertical, 10)
            } else {
                ForEach(dayEvents) { event in
                    Button {
                        selectedEvent = event
                    } label: {
                    HStack(alignment: .top, spacing: 9) {
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(event.start.formatted(date: .omitted, time: .shortened))
                                .font(.mono(10))
                                .foregroundStyle(MTheme.text)
                            Text(event.end.formatted(date: .omitted, time: .shortened))
                                .font(.mono(8))
                                .foregroundStyle(MTheme.muted)
                        }
                        .frame(width: 44, alignment: .trailing)

                        Rectangle()
                            .fill(eventTint(event.kind))
                            .frame(width: 2)
                            .cornerRadius(1)

                        VStack(alignment: .leading, spacing: 3) {
                            Text(event.title)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(MTheme.text)
                            if !event.detail.isEmpty {
                                Text(event.detail)
                                    .font(.system(size: 10))
                                    .foregroundStyle(MTheme.secondary)
                                    .lineLimit(2)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .mCard(padding: 12)
    }

    // MARK: - Reminders

    private func toggleReminder() {
        if reminderOn {
            reminderOn = false
            UserDefaults.standard.set(false, forKey: "calendar_reminder")
            ReminderScheduler.clear()
            state.toast = "已关闭铃声提醒"
            return
        }

        Task {
            let granted = await ReminderScheduler.requestPermission()
            if granted {
                reminderOn = true
                UserDefaults.standard.set(true, forKey: "calendar_reminder")
                ReminderScheduler.schedule(events: state.events)
                state.toast = "已开启铃声提醒 · 会前 15 分钟"
            } else {
                state.toast = "请在系统设置中允许通知"
            }
        }
    }
}

struct EventDetailSheet: View {
    let event: WorkEvent
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    private var assistant: Assistant? {
        state.assistants.first { $0.id == event.assistantId }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        Text(eventKindLabel(event.kind))
                            .font(.mono(9))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(eventTint(event.kind).opacity(0.14)))
                            .foregroundStyle(eventTint(event.kind))
                        Spacer()
                        Text(event.start.formatted(.dateTime.month().day().weekday(.wide)))
                            .font(.mono(9))
                            .foregroundStyle(MTheme.muted)
                    }

                    Text(event.title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(MTheme.text)
                        .textSelection(.enabled)

                    HStack(spacing: 6) {
                        Image(systemName: "clock")
                            .font(.system(size: 11))
                        Text("\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))")
                            .font(.mono(10))
                    }
                    .foregroundStyle(MTheme.secondary)

                    if !event.detail.isEmpty {
                        Text(event.detail)
                            .font(.system(size: 13))
                            .foregroundStyle(MTheme.secondary)
                            .lineSpacing(5)
                            .textSelection(.enabled)
                    }

                    Divider().overlay(MTheme.border)

                    if let assistant {
                        HStack(spacing: 10) {
                            MAvatar(assistant: assistant, size: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(assistant.name)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(MTheme.text)
                                Text("负责这件事的助理")
                                    .font(.system(size: 10))
                                    .foregroundStyle(MTheme.muted)
                            }
                            Spacer()
                            Button("和它对话") {
                                state.selectedAssistantID = assistant.id
                                state.tab = .chat
                                dismiss()
                            }
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(MTheme.accent)
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(MTheme.panel)
                        )
                    }
                }
                .padding(20)
            }
            .background(MTheme.bg)
            .navigationTitle("安排详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Add event

struct AddEventSheet: View {
    let date: Date
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var detail = ""
    @State private var kind = "schedule"
    @State private var startTime = Date()
    @State private var duration = 60

    private let kinds = ["schedule", "client", "document", "content", "intel"]
    private let durations = [30, 60, 90, 120]

    var body: some View {
        NavigationStack {
            Form {
                Section("安排") {
                    TextField("标题", text: $title)
                    TextField("说明", text: $detail, axis: .vertical)
                        .lineLimit(2...4)
                    Picker("类型", selection: $kind) {
                        ForEach(kinds, id: \.self) { Text(eventKindLabel($0)).tag($0) }
                    }
                }
                Section("时间") {
                    DatePicker("开始", selection: $startTime, displayedComponents: [.date, .hourAndMinute])
                    Picker("时长", selection: $duration) {
                        ForEach(durations, id: \.self) { Text("\($0) 分钟").tag($0) }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle("新增安排")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let start = startTime
                        let event = WorkEvent(
                            title: title,
                            detail: detail,
                            kind: kind,
                            assistantId: kind == "content" ? "content" : (kind == "client" ? "client" : "schedule"),
                            start: start,
                            end: start.addingTimeInterval(TimeInterval(duration * 60))
                        )
                        state.addEvent(event)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                startTime = combine(date: date, time: Date())
            }
        }
    }

    private func combine(date: Date, time: Date) -> Date {
        let calendar = Calendar.current
        let day = calendar.dateComponents([.year, .month, .day], from: date)
        let clock = calendar.dateComponents([.hour, .minute], from: time)
        var components = DateComponents()
        components.year = day.year
        components.month = day.month
        components.day = day.day
        components.hour = clock.hour
        components.minute = clock.minute
        return calendar.date(from: components) ?? date
    }
}

// MARK: - Reminder scheduler

enum ReminderScheduler {
    private static let prefix = "ol.event."

    static func requestPermission() async -> Bool {
        let center = UNUserNotificationCenter.current()
        return (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func schedule(events: [WorkEvent]) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: events.map { prefix + $0.id })

        for event in events {
            let fire = event.start.addingTimeInterval(-15 * 60)
            guard fire > Date() else { continue }

            let content = UNMutableNotificationContent()
            content.title = event.title
            content.body = "15 分钟后开始 · \(eventKindLabel(event.kind))"
            content.sound = .default

            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: fire
            )
            let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
            center.add(UNNotificationRequest(
                identifier: prefix + event.id,
                content: content,
                trigger: trigger
            ))
        }
    }

    static func clear() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }
}
