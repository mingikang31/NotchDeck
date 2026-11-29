import SwiftUI

/// Expanded Calendar: upcoming events with one-click Join.
struct CalendarModuleView: View {
    let tokens: ThemeTokens

    @Environment(CalendarStore.self) private var calendar
    @Environment(SettingsStore.self) private var settings
    @Environment(\.settingsOpener) private var settingsOpener

    var body: some View {
        switch calendar.access {
        case .notDetermined:
            prompt(
                title: "See your next meeting here",
                detail: "Shows upcoming events and a one-click Join button for Zoom, Meet, Teams and Webex.",
                button: "Connect Calendar"
            ) {
                Task { await calendar.requestAccess() }
            }
        case .denied:
            prompt(
                title: "Calendar access is off",
                detail: "Allow NotchDeck in System Settings → Privacy & Security → Calendars.",
                button: "Open Privacy Settings"
            ) {
                calendar.openPrivacySettings()
            }
        case .granted where settings.calendarLayout == .agendaWithMonth:
            AgendaWithMonthView(tokens: tokens)
        case .granted:
            VStack(alignment: .leading, spacing: 6) {
                toolbar
                if calendar.events.isEmpty {
                    HStack(spacing: 14) {
                        icon("calendar.badge.checkmark")
                        VStack(alignment: .leading, spacing: 3) {
                            Text(calendar.visibleCalendarCount == 0 ? "No calendars selected" : "You're free")
                                .font(.system(size: 14, weight: .semibold))
                            Text(calendar.visibleCalendarCount == 0
                                 ? "Choose calendars in Settings → Modules."
                                 : "Nothing in the \(settings.calendarRange.displayName.lowercased()).")
                                .font(.system(size: 11))
                                .foregroundStyle(tokens.secondaryText)
                        }
                        Spacer()
                    }
                } else {
                    TimelineView(.periodic(from: .now, by: 30)) { context in
                        let isScrollable = calendar.events.count > 3
                        ScrollView(.vertical) {
                            LazyVStack(alignment: .leading, spacing: 5) {
                                ForEach(calendar.eventDays(now: context.date)) { day in
                                    Section {
                                        ForEach(day.events) { event in
                                            EventRow(event: event, now: context.date, tokens: tokens)
                                        }
                                    } header: {
                                        Text(day.title.uppercased())
                                            .font(.system(size: 9, weight: .bold))
                                            .foregroundStyle(tokens.secondaryText)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                            .padding(.top, 2)
                                    }
                                }
                            }
                            .padding(.trailing, 8)
                            // Room to scroll the last event fully clear of the bottom fade.
                            .padding(.bottom, isScrollable ? 18 : 0)
                        }
                        .scrollIndicators(.visible)
                        // Fade the bottom edge when there's more below, so it reads as scrollable.
                        .mask {
                            LinearGradient(
                                stops: [
                                    .init(color: .black, location: 0),
                                    .init(color: .black, location: isScrollable ? 0.78 : 1),
                                    .init(color: .black.opacity(isScrollable ? 0 : 1), location: 1),
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        }
                    }
                }
            }
        }
    }

    private var toolbar: some View {
        HStack(spacing: 6) {
            Text(summary)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(tokens.secondaryText)
            Spacer()
            smallButton("arrow.clockwise", help: "Refresh calendars") { calendar.syncNow() }
            smallButton("slider.horizontal.3", help: "Choose calendars…") { settingsOpener.open(.modules) }
        }
    }

    private var summary: String {
        let count = calendar.events.count
        let scrollHint = count > 3 ? " · scroll for more" : ""
        let base = "\(count) event\(count == 1 ? "" : "s") · \(settings.calendarRange.displayName.lowercased())" + scrollHint
        guard let refreshed = calendar.lastRefreshed else { return base }
        return base + " · updated " + refreshed.formatted(date: .omitted, time: .shortened)
    }

    private func smallButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .bold))
                .frame(width: 20, height: 17)
                .background(tokens.controlFill, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(tokens.secondaryText)
        .help(help)
    }

    private func prompt(title: String, detail: String, button: String, action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            icon("calendar")
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(tokens.secondaryText)
                Button(button, action: action).controlSize(.small)
            }
            Spacer()
        }
    }

    private func icon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 22, weight: .semibold))
            .frame(width: 56, height: 56)
            .background(tokens.controlFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

// MARK: - List + month layout

/// The upcoming list (or a clicked day's events) beside a month grid.
private struct AgendaWithMonthView: View {
    let tokens: ThemeTokens

    @Environment(CalendarStore.self) private var calendar
    @Environment(SettingsStore.self) private var settings
    @Environment(\.settingsOpener) private var settingsOpener
    /// The month the grid shows (here so the Today button can bring it back).
    @State private var month = MonthGrid.monthStart(of: Date())

    var body: some View {
        HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                header
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    list(now: context.date)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            MonthGridView(tokens: tokens, month: $month)
                .frame(width: MonthGridView.width)
        }
        .frame(height: MonthGridView.height, alignment: .top)
    }

    /// Today (nothing picked, this month on the grid): nothing for the Today button to do.
    private var isShowingToday: Bool {
        calendar.selectedDay == nil && month == MonthGrid.monthStart(of: Date())
    }

    /// "SAT NOV 28" for today, or the clicked day; a Today button brings both the list and the grid back.
    private var header: some View {
        let day = calendar.selectedDay ?? Date()
        let isToday = Calendar.current.isDateInToday(day)
        return HStack(spacing: 5) {
            Text(day.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                .foregroundStyle(isToday ? MonthGridView.todayColor : tokens.secondaryText)
            Text(day.formatted(.dateTime.month(.abbreviated).day()).uppercased())
            Spacer(minLength: 4)
            Button(action: goToToday) {
                Text("Today")
                    .font(.system(size: 10.5, weight: .semibold))
                    .padding(.horizontal, 9)
                    .frame(height: 18)
                    .background(isShowingToday ? tokens.controlFill : MonthGridView.todayColor.opacity(0.85), in: Capsule())
                    .foregroundStyle(isShowingToday ? tokens.secondaryText : Color.white)
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isShowingToday)
            .help("Back to today's events and this month")
            smallButton("arrow.clockwise", help: "Refresh calendars") { calendar.syncNow() }
            smallButton("slider.horizontal.3", help: "Choose calendars…") { settingsOpener.open(.modules) }
        }
        .font(.system(size: 13, weight: .heavy))
    }

    private func goToToday() {
        withAnimation(.smooth(duration: 0.25)) {
            calendar.selectDay(nil)
            month = MonthGrid.monthStart(of: Date())
        }
    }

    @ViewBuilder
    private func list(now: Date) -> some View {
        let days: [EventDay] = if let day = calendar.selectedDay {
            calendar.selectedDayEvents.isEmpty ? [] : [EventDay(day: day, title: "", events: calendar.selectedDayEvents)]
        } else {
            calendar.eventDays(now: now)
        }
        if days.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(calendar.selectedDay == nil ? "You're free" : "No events")
                    .font(.system(size: 13, weight: .semibold))
                Text(calendar.selectedDay == nil
                     ? "Nothing in the \(settings.calendarRange.displayName.lowercased())."
                     : "Nothing on this day in the calendars you show.")
                    .font(.system(size: 11))
                    .foregroundStyle(tokens.secondaryText)
            }
            .padding(.top, 4)
        } else {
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 6) {
                    ForEach(days) { day in
                        if !day.title.isEmpty, day.id != days.first?.id || !Calendar.current.isDateInToday(day.day) {
                            Text(day.title.uppercased())
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(tokens.secondaryText)
                                .padding(.top, 2)
                        }
                        ForEach(day.events) { event in
                            EventCard(event: event, now: now, tokens: tokens)
                        }
                    }
                }
                .padding(.trailing, 6)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.automatic)
        }
    }

    private func smallButton(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 9.5, weight: .bold))
                .frame(width: 20, height: 17)
                .background(tokens.controlFill, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .foregroundStyle(tokens.secondaryText)
        .help(help)
    }
}

/// An event as a tinted card (calendar-colored bar, title, time range, Join).
private struct EventCard: View {
    let event: UpcomingEvent
    let now: Date
    let tokens: ThemeTokens

    @Environment(CalendarStore.self) private var calendar

    var body: some View {
        let rgb = event.calendarColor ?? ArtworkPalette.RGB(red: 0.25, green: 0.56, blue: 1.0)
        let color = rgb.color
        HStack(spacing: 9) {
            Capsule().fill(color).frame(width: 3, height: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Self.lightened(rgb, by: 0.35))
                    .lineLimit(1)
                Text(timeRange)
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(Self.lightened(rgb, by: 0.2).opacity(0.85))
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            if event.isOngoing(at: now), !event.isAllDay {
                Text("Now").font(.system(size: 10, weight: .bold)).foregroundStyle(.green)
            }
            if let link = event.meetingLink {
                Button {
                    calendar.join(event)
                } label: {
                    Text("Join")
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 11)
                        .frame(height: 22)
                        .background(Color.green.opacity(0.85), in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .help("Join on \(link.provider.displayName)")
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var timeRange: String {
        if event.isAllDay { return "All day" }
        return event.start.formatted(date: .omitted, time: .shortened) + " – " + event.end.formatted(date: .omitted, time: .shortened)
    }

    /// The calendar color mixed toward white, so text stays readable on the tinted card.
    static func lightened(_ rgb: ArtworkPalette.RGB, by amount: Double) -> Color {
        Color(red: rgb.red + (1 - rgb.red) * amount, green: rgb.green + (1 - rgb.green) * amount,
              blue: rgb.blue + (1 - rgb.blue) * amount)
    }
}

/// A month at a glance: today in red, dots under days with events, weekends dimmed. Click a day to list
/// its events; the arrows (or the month name) change month.
struct MonthGridView: View {
    let tokens: ThemeTokens
    @Binding var month: Date

    @Environment(CalendarStore.self) private var calendar

    static let width: CGFloat = 236
    static let cellHeight: CGFloat = 25
    static let height: CGFloat = 22 + 18 + 6 * cellHeight + 8
    static let todayColor = Color(red: 0.95, green: 0.38, blue: 0.33)

    var body: some View {
        let cal = Calendar.current
        let days = MonthGrid.days(in: month, calendar: cal)
        let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain).help("Previous month")
                Spacer()
                Button {
                    withAnimation(.smooth(duration: 0.2)) { month = MonthGrid.monthStart(of: Date(), calendar: cal) }
                } label: {
                    Text(monthTitle(cal))
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(Self.todayColor)
                }
                .buttonStyle(.plain)
                .help("Back to this month")
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.plain).help("Next month")
            }
            .font(.system(size: 10, weight: .bold))
            .foregroundStyle(tokens.secondaryText)
            .frame(height: 22)

            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(Array(MonthGrid.weekdaySymbols(calendar: cal).enumerated()), id: \.offset) { _, symbol in
                    Text(symbol)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(tokens.secondaryText)
                        .frame(height: 18)
                }
                ForEach(Array(days.enumerated()), id: \.offset) { _, day in
                    if let day {
                        dayCell(day, cal: cal)
                    } else {
                        Color.clear.frame(height: Self.cellHeight)
                    }
                }
            }
        }
        .task(id: month) { calendar.loadMonth(containing: month) }
    }

    private func dayCell(_ day: Date, cal: Calendar) -> some View {
        let isToday = cal.isDateInToday(day)
        let isSelected = calendar.selectedDay.map { cal.isDate($0, inSameDayAs: day) } ?? false
        let isWeekend = cal.isDateInWeekend(day)
        let hasEvents = calendar.daysWithEvents.contains(cal.startOfDay(for: day))
        return Button {
            withAnimation(.smooth(duration: 0.2)) { calendar.selectDay(isSelected ? nil : day) }
        } label: {
            VStack(spacing: 1) {
                Text("\(cal.component(.day, from: day))")
                    .font(.system(size: 12, weight: isToday ? .bold : .semibold).monospacedDigit())
                    .foregroundStyle(isToday ? Color.white : (isWeekend ? tokens.secondaryText : tokens.primaryText))
                    .frame(width: 22, height: 19)
                    .background {
                        if isToday {
                            Circle().fill(Self.todayColor)
                        } else if isSelected {
                            Circle().strokeBorder(tokens.primaryText.opacity(0.7), lineWidth: 1)
                        }
                    }
                Circle()
                    .fill(hasEvents ? tokens.secondaryText : .clear)
                    .frame(width: 3, height: 3)
            }
            .frame(maxWidth: .infinity)
            .frame(height: Self.cellHeight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(day.formatted(date: .complete, time: .omitted))
    }

    private func monthTitle(_ cal: Calendar) -> String {
        let sameYear = cal.component(.year, from: month) == cal.component(.year, from: Date())
        return (sameYear ? month.formatted(.dateTime.month(.abbreviated)) : month.formatted(.dateTime.month(.abbreviated).year()))
            .uppercased()
    }

    private func shift(_ months: Int) {
        guard let next = Calendar.current.date(byAdding: .month, value: months, to: month) else { return }
        withAnimation(.smooth(duration: 0.2)) { month = next }
    }
}

/// Month grid math (unit-tested).
nonisolated enum MonthGrid {
    static func monthStart(of date: Date, calendar: Calendar = .current) -> Date {
        calendar.dateInterval(of: .month, for: date)?.start ?? calendar.startOfDay(for: date)
    }

    /// The month's days in week rows starting on the calendar's first weekday; nil = blank cell before
    /// the 1st. Always 6 rows' worth of cells or fewer (no trailing blanks).
    static func days(in month: Date, calendar: Calendar) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let count = calendar.range(of: .day, in: .month, for: interval.start)?.count else { return [] }
        let weekday = calendar.component(.weekday, from: interval.start)
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        var cells: [Date?] = Array(repeating: nil, count: leading)
        for offset in 0..<count {
            cells.append(calendar.date(byAdding: .day, value: offset, to: interval.start))
        }
        return cells
    }

    /// "M T W T F S S" in the calendar's week order.
    static func weekdaySymbols(calendar: Calendar) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }
}

private struct EventRow: View {
    let event: UpcomingEvent
    let now: Date
    let tokens: ThemeTokens

    @Environment(CalendarStore.self) private var calendar

    var body: some View {
        HStack(spacing: 10) {
            Capsule()
                .fill(event.calendarColor?.color ?? .accentColor)
                .frame(width: 3, height: 24)
            VStack(alignment: .leading, spacing: 1) {
                Text(event.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Text(timeRange)
                    .font(.system(size: 10.5).monospacedDigit())
                    .foregroundStyle(tokens.secondaryText)
            }
            Spacer(minLength: 8)
            if !event.isAllDay {
                Text(event.countdown(from: now))
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(event.isOngoing(at: now) ? Color.green : tokens.secondaryText)
            }
            if let link = event.meetingLink {
                Button {
                    calendar.join(event)
                } label: {
                    Label("Join", systemImage: "video.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Color.green.opacity(0.85), in: Capsule())
                        .foregroundStyle(.white)
                }
                .buttonStyle(.plain)
                .help("Join on \(link.provider.displayName)")
            }
        }
    }

    private var timeRange: String {
        let calendarName = event.calendarTitle.map { " · \($0)" } ?? ""
        if event.isAllDay { return "All day" + calendarName }
        return event.start.formatted(date: .omitted, time: .shortened) + " – "
            + event.end.formatted(date: .omitted, time: .shortened) + calendarName
    }
}
