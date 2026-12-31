import Foundation
import Testing
@testable import NotchDeck

// MARK: - Stickies

struct StickiesStoreTests {
    private func directory() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "stickies-\(UUID().uuidString)", directoryHint: .isDirectory)
    }

    @Test func notesAreSavedAndReloaded() async throws {
        let dir = directory()
        let store = StickiesStore(directory: dir)
        #expect(store.notes.isEmpty && store.current == nil)
        let first = store.add()
        store.setText("Buy oat milk", for: first.id)
        let second = store.add()
        #expect(second.color != first.color)              // neighbors get different colors
        #expect(store.currentID == second.id)
        store.setText("Call Sam\nabout the trip", for: second.id)
        store.setColor(.pink, for: second.id)
        store.flush()                                     // pending typing is written now

        let reloaded = StickiesStore(directory: dir)
        #expect(reloaded.notes.map(\.text) == ["Buy oat milk", "Call Sam\nabout the trip"])
        #expect(reloaded.notes.last?.color == .pink)
        #expect(reloaded.notes.last?.title == "Call Sam")
        #expect(reloaded.currentID == reloaded.notes.first?.id)
    }

    @Test func typingSavesAfterAPause() async throws {
        let dir = directory()
        let store = StickiesStore(directory: dir)
        let note = store.add()
        store.setText("draft", for: note.id)
        #expect(StickiesStore(directory: dir).notes.first?.text == "")   // not written yet
        // Saved ~0.6 s after the pause (later when the parallel test run keeps the main thread busy).
        for _ in 0..<50 where StickiesStore(directory: dir).notes.first?.text != "draft" {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect(StickiesStore(directory: dir).notes.first?.text == "draft")
        withExtendedLifetime(store) {}   // the app's store lives as long as the app
    }

    @Test func carouselMovesWithinTheEnds() {
        let store = StickiesStore(directory: directory())
        let a = store.add(), b = store.add(), c = store.add()
        store.select(a.id)
        #expect(!store.move(by: -1))                      // already at the start
        #expect(store.move(by: 1) && store.currentID == b.id)
        #expect(store.move(by: 5) && store.currentID == c.id)   // clamped to the end
        #expect(!store.move(by: 1))
        // New notes go right after the current one.
        store.select(a.id)
        let inserted = store.add()
        #expect(store.notes.map(\.id) == [a.id, inserted.id, b.id, c.id])
    }

    @Test func deleteAndUndo() {
        let store = StickiesStore(directory: directory())
        let a = store.add(), b = store.add()
        store.setText("keep me", for: b.id)
        store.delete(b.id)
        #expect(store.notes.map(\.id) == [a.id])
        #expect(store.currentID == a.id)
        store.undoDelete()
        #expect(store.notes.map(\.id) == [a.id, b.id])
        #expect(store.currentID == b.id)
        // Empty notes are just removed (nothing to undo).
        store.delete(a.id)
        #expect(store.recentlyDeleted == nil)
    }
}

// MARK: - Month grid

struct MonthGridTests {
    private func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    @Test func november2026StartsOnSunday() throws {
        let monday = calendar(firstWeekday: 2)
        let november = try #require(monday.date(from: DateComponents(year: 2026, month: 11, day: 15)))
        let cells = MonthGrid.days(in: november, calendar: monday)
        #expect(cells.prefix(6).allSatisfy { $0 == nil })  // Mon…Sat blank, the 1st is a Sunday
        #expect(cells[6].map { monday.component(.day, from: $0) } == 1)
        #expect(cells.count == 6 + 30)
        #expect(MonthGrid.weekdaySymbols(calendar: monday) == ["M", "T", "W", "T", "F", "S", "S"])

        #expect(MonthGrid.monthStart(of: november, calendar: monday) == monday.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let sunday = calendar(firstWeekday: 1)
        #expect(MonthGrid.days(in: november, calendar: sunday).first??.timeIntervalSince1970 != nil) // no blanks
        #expect(MonthGrid.weekdaySymbols(calendar: sunday).first == "S")
    }

    @Test func eventsMarkEveryDayTheySpan() throws {
        let cal = calendar(firstWeekday: 2)
        let firstOfMonth = try #require(cal.date(from: DateComponents(year: 2026, month: 11, day: 1)))
        let month = try #require(cal.dateInterval(of: .month, for: firstOfMonth))
        func date(_ day: Int, _ hour: Int = 0) -> Date { cal.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour))! }

        // 10:00 → 11:00 on the 29th: one day.
        #expect(CalendarStore.days(spannedBy: date(29, 10), end: date(29, 11), isAllDay: false, within: month, calendar: cal) == [date(29)])
        // An all-day event on the 19th ends at midnight on the 20th: only the 19th.
        #expect(CalendarStore.days(spannedBy: date(19), end: date(20), isAllDay: true, within: month, calendar: cal) == [date(19)])
        // 22:00 on the 20th → 02:00 on the 22nd: three days.
        #expect(CalendarStore.days(spannedBy: date(20, 22), end: date(22, 2), isAllDay: false, within: month, calendar: cal).count == 3)
        // Starting in October: clipped to the month.
        let october = try #require(cal.date(from: DateComponents(year: 2026, month: 10, day: 30)))
        #expect(CalendarStore.days(spannedBy: october, end: date(2, 12), isAllDay: false, within: month, calendar: cal) == [date(1), date(2)])
    }
}

// MARK: - Layouts

struct NewLayoutTests {
    @Test func agentStylesAndCalendarMonthHeights() {
        let progress = ExpandedLayout.Options(agentStyle: .progress)
        #expect(ExpandedLayout.forModule(.agentHooks, hasPendingApproval: false, fittedHeight: 200, options: progress) == .fitted(200))
        // A waiting command fits the compact bubble; a diff / file preview gets the tall notch.
        #expect(ExpandedLayout.forModule(.agentHooks, hasPendingApproval: true, fittedHeight: 200, options: progress) == .fitted(200))
        let bigRequest = ExpandedLayout.Options(agentStyle: .progress, approvalNeedsRoom: true)
        #expect(ExpandedLayout.forModule(.agentHooks, hasPendingApproval: true, fittedHeight: 200, options: bigRequest) == .tall)
        #expect(ExpandedLayout.forModule(.agentHooks, hasPendingApproval: true, options: .init(agentStyle: .compact)) == .tall)
        #expect(ExpandedLayout.forModule(.agentHooks, hasPendingApproval: false, options: .init(agentStyle: .conversation)) == .tall)
        #expect(ExpandedLayout.forModule(.agentHooks, hasPendingApproval: false, options: .init(agentStyle: .compact)) == .standard)

        #expect(ExpandedLayout.forModule(.calendar, hasPendingApproval: false) == .standard)
        #expect(ExpandedLayout.forModule(.calendar, hasPendingApproval: false, fittedHeight: 230,
                                         options: .init(calendarShowsMonth: true)) == .fitted(230))
        #expect(ExpandedLayout.forModule(.stickies, hasPendingApproval: false, fittedHeight: 210) == .fitted(210))
        #expect(NotchModule.stickies.isAvailable)
        #expect(ExpandedLayout.fitsContent(.agentHooks, hasPendingApproval: false, options: progress))
        #expect(ExpandedLayout.fitsContent(.agentHooks, hasPendingApproval: true, options: progress))
        #expect(!ExpandedLayout.fitsContent(.agentHooks, hasPendingApproval: true, options: bigRequest))
        #expect(ToolPreview.make(toolName: "Edit", input: ["file_path": "/a", "old_string": "x", "new_string": "y"]).needsRoom)
        #expect(!ToolPreview.make(toolName: "Bash", input: ["command": "ls"]).needsRoom)
    }

    @Test func newSettingsPersist() {
        let name = "NotchDeckNewSettings.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SettingsStore(defaults: defaults)
        #expect(settings.agentDisplayStyle == .progress)
        #expect(settings.calendarLayout == .agenda)          // the current list stays the default
        settings.agentDisplayStyle = .conversation
        settings.calendarLayout = .agendaWithMonth
        let reloaded = SettingsStore(defaults: defaults)
        #expect(reloaded.agentDisplayStyle == .conversation)
        #expect(reloaded.calendarLayout == .agendaWithMonth)
    }
}

// MARK: - Usage

struct UsageLivePlanTests {
    @Test func livePlanSurvivesARelaunch() throws {
        let name = "NotchDeckUsageLive.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defer { defaults.removePersistentDomain(forName: name) }
        let dir = FileManager.default.temporaryDirectory.appending(path: "usage-\(UUID().uuidString)", directoryHint: .isDirectory)
        let home = dir.appending(path: "home", directoryHint: .isDirectory)
        let store = UsageStore(settings: SettingsStore(defaults: defaults), directory: dir, home: home)
        #expect(store.claudePlan == nil)
        let reset = Date().addingTimeInterval(3600).timeIntervalSince1970.rounded()
        store.updateClaudeStatusLine(["rate_limits": [
            "five_hour": ["used_percentage": 85.4, "resets_at": reset],
            "seven_day": ["used_percentage": 38, "resets_at": reset + 86_400],
        ]])
        #expect(store.claudePlan?.windows.first?.usedPercent == 85.4)

        let relaunched = UsageStore(settings: SettingsStore(defaults: defaults), directory: dir, home: home)
        let plan = try #require(relaunched.claudePlan)
        #expect(plan.isLive)
        #expect(plan.windows.map(\.usedPercent) == [85.4, 38])
        #expect(plan.windows.first?.resetsAt?.timeIntervalSince1970 == reset)
    }
}

// MARK: - Live Claude usage (Claude Code's sign-in)

struct ClaudeLiveUsageTests {
    @Test func parsesCredentialsAndUsage() throws {
        let credentials = ClaudeUsageAPI.parseCredentials(Data(#"{"claudeAiOauth":{"accessToken":"tok","refreshToken":"r","expiresAt":1795800000000,"subscriptionType":"max"}}"#.utf8))
        #expect(credentials?.accessToken == "tok")
        #expect(credentials?.expiresAt == Date(timeIntervalSince1970: 1_795_800_000))
        #expect(ClaudeUsageAPI.parseCredentials(Data(#"{"other":{}}"#.utf8)) == nil)

        let body = #"{"five_hour":{"utilization":12.0,"resets_at":"2026-11-29T08:50:00.402+00:00"},"seven_day":{"utilization":79.0,"resets_at":"2026-11-30T01:00:00+00:00"},"seven_day_opus":null,"extra_usage":{"is_enabled":false}}"#
        let plan = try #require(ClaudeUsageAPI.parseUsage(Data(body.utf8), at: Date()))
        #expect(plan.isLive)
        #expect(plan.windows.map(\.key) == ["five_hour", "seven_day"])
        #expect(plan.windows.map(\.usedPercent) == [12, 79])
        #expect(plan.windows.first?.resetsAt == ClaudePlanStatus.parseResetDate("2026-11-29T08:50:00+00:00"))
    }

    @Test func keychainToolResultsAreUnderstood() throws {
        let item = Data((#"{"claudeAiOauth":{"accessToken":"tok"}}"# + "\n").utf8)
        #expect(try ClaudeUsageAPI.credentials(toolStatus: 0, output: item).accessToken == "tok")
        #expect(throws: ClaudeUsageAPI.Failure.unreadableCredentials) { try ClaudeUsageAPI.credentials(toolStatus: 0, output: Data()) }
        #expect(throws: ClaudeUsageAPI.Failure.notSignedIn) { try ClaudeUsageAPI.credentials(toolStatus: 44, output: Data()) }
        #expect(throws: ClaudeUsageAPI.Failure.keychainDenied) { try ClaudeUsageAPI.credentials(toolStatus: 128, output: Data()) }
        #expect(throws: ClaudeUsageAPI.Failure.keychain(1)) { try ClaudeUsageAPI.credentials(toolStatus: 1, output: Data()) }
    }

    @Test func requestLooksLikeClaudeCodes() {
        let request = ClaudeUsageAPI.request(with: .init(accessToken: "tok", expiresAt: nil))
        #expect(request.url?.absoluteString == "https://api.anthropic.com/api/oauth/usage")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer tok")
        #expect(request.value(forHTTPHeaderField: "anthropic-beta") == "oauth-2025-04-20")
    }

    /// Counts keychain reads and requests; answers with a fixed plan.
    private nonisolated final class FakeAPI: @unchecked Sendable {
        private let lock = NSLock()
        private var _reads = 0
        private var _fetches = 0
        private var _failNext = false

        var reads: Int { lock.withLock { _reads } }
        var fetches: Int { lock.withLock { _fetches } }
        func failNextFetchUnauthorized() { lock.withLock { _failNext = true } }

        var client: ClaudeLiveUsageClient {
            ClaudeLiveUsageClient(
                readCredentials: { [self] in
                    lock.withLock { _reads += 1 }
                    return .init(accessToken: "t1", expiresAt: Date().addingTimeInterval(3600))
                },
                fetch: { [self] _ in
                    let fail = lock.withLock { () -> Bool in
                        _fetches += 1
                        defer { _failNext = false }
                        return _failNext
                    }
                    if fail { throw ClaudeUsageAPI.Failure.unauthorized }
                    return ClaudePlanStatus(windows: [.init(key: "five_hour", usedPercent: 12, resetsAt: nil),
                                                      .init(key: "seven_day", usedPercent: 79, resetsAt: nil)],
                                            fetchedAt: Date(), isLive: true)
                }
            )
        }
    }

    private func makeStore(enabled: Bool) -> (UsageStore, FakeAPI, String) {
        let name = "NotchDeckLiveUsage.\(UUID().uuidString)"
        let settings = SettingsStore(defaults: UserDefaults(suiteName: name)!)
        settings.claudeLiveUsageEnabled = enabled
        let dir = FileManager.default.temporaryDirectory.appending(path: "live-\(UUID().uuidString)", directoryHint: .isDirectory)
        let store = UsageStore(settings: settings, directory: dir, home: dir.appending(path: "home"))
        let fake = FakeAPI()
        store.liveClient = fake.client
        return (store, fake, name)
    }

    @Test func offMeansNoKeychainAndNoRequest() async {
        let (store, fake, name) = makeStore(enabled: false)
        defer { UserDefaults().removePersistentDomain(forName: name) }
        await store.refresh()
        #expect(fake.reads == 0 && fake.fetches == 0)
    }

    @Test func tokenIsReadOnceAndRequestsAreSpaced() async {
        let (store, fake, name) = makeStore(enabled: true)
        defer { UserDefaults().removePersistentDomain(forName: name) }
        let start = Date()
        await store.refreshClaudeLive(now: start)
        #expect(store.claudePlan?.windows.map(\.usedPercent) == [12, 79])
        #expect(store.liveUsageError == nil)
        await store.refreshClaudeLive(now: start.addingTimeInterval(10))      // clicked again: too soon
        #expect(fake.fetches == 1)
        await store.refreshClaudeLive(now: start.addingTimeInterval(61))
        #expect(fake.fetches == 2)
        #expect(fake.reads == 1)                                               // the token stays in memory
    }

    @Test func aRefusedTokenIsReadAgainOnce() async {
        let (store, fake, name) = makeStore(enabled: true)
        defer { UserDefaults().removePersistentDomain(forName: name) }
        await store.refreshClaudeLive(now: Date())
        fake.failNextFetchUnauthorized()                                       // Claude Code renewed it
        await store.refreshClaudeLive(force: true, now: Date())
        #expect(fake.reads == 2)
        #expect(fake.fetches == 3)
        #expect(store.liveUsageError == nil)
    }
}

struct ResetTimeRoundingTests {
    @Test func resetsRoundToTheMinuteLikeClaudeCode() {
        let calendar = Calendar.current
        let base = calendar.date(bySettingHour: 23, minute: 49, second: 59, of: Date())!
        let rounded = calendar.date(bySettingHour: 23, minute: 50, second: 0, of: Date())!
        #expect(ClaudeWindowRow.resetText(base) == rounded.formatted(date: .omitted, time: .shortened))
    }
}
