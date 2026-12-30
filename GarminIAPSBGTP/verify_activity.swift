// Standalone parser checks. The production declaration is prepended by CI.
let now = Date(timeIntervalSince1970: 1_800_000_000)
let ts = now.timeIntervalSince1970
func packet(_ t: Double = ts, _ steps: Any = 9122, _ hr: Any = [[NSNumber(value: ts - 40), NSNumber(value: 80)]]) -> [String: Any] {
    ["boostActivity": 1, "t": t, "cum": steps, "hr": hr]
}
func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    precondition(condition(), message)
}
let good = PolarGarminActivity.decode(packet(), receivedAt: now)
expect(good?.dailySteps == 9122 && good?.latestHeartRate == 80, "Valid Trio-format packet")
expect(good?.isFresh(at: now.addingTimeInterval(721)) == false, "Packet expires")
expect(PolarGarminActivity.decode(packet(ts - 721), receivedAt: now) == nil, "Expired timestamps")
expect(PolarGarminActivity.decode(packet(ts + 61), receivedAt: now) == nil, "Future timestamps")
let unread = PolarGarminActivity.decode(packet(ts, -1, [] as [[NSNumber]]), receivedAt: now)
expect(unread != nil && unread?.dailySteps == nil && unread?.latestHeartRate == nil, "Unread counter is unknown")
expect(PolarGarminActivity.decode(packet(ts, true), receivedAt: now) == nil, "Boolean is not a step counter")
expect(PolarGarminActivity.decode(packet(ts, 3.2), receivedAt: now) == nil, "Fractional counter rejected")
expect(PolarGarminActivity.decode(packet(ts, 500, [[NSNumber(value: ts+1), NSNumber(value: 80)]]), receivedAt: now) == nil, "Future HR rejected")
expect(PolarGarminActivity.decode(packet(ts, 500, [[NSNumber(value: ts-30), NSNumber(value: 0)]]), receivedAt: now) == nil, "Invalid HR rejected")
expect(PolarGarminActivity.decode(packet(ts, 500, Array(repeating: [NSNumber(value: ts), NSNumber(value: 80)], count: 21)), receivedAt: now) == nil, "Sample limit")
let history = [[NSNumber(value: ts-15), NSNumber(value: 85)], [NSNumber(value: ts-20), NSNumber(value: 80)], [NSNumber(value: ts-15), NSNumber(value: 85)]]
let sorted = PolarGarminActivity.decode(packet(ts, 500, history), receivedAt: now)
expect(sorted?.heartRates.count == 2 && sorted?.latestHeartRate == 85, "Sort and de-duplicate")
var badMarker = packet()
badMarker["boostActivity"] = true
expect(PolarGarminActivity.decode(badMarker, receivedAt: now) == nil, "Reject false protocol marker types")
print("Polar Garmin packet validation passed")

// Per-device rolling history and freshness: gap/reset/unread are unknown, not zero.
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(secondsFromGMT: 0)!
let noon = calendar.startOfDay(for: now).addingTimeInterval(12 * 3600)
let start = noon.addingTimeInterval(-3600)
func reading(_ time: Date, _ count: Int, worn: Bool = true) -> PolarGarminActivity {
    let epoch = time.timeIntervalSince1970
    let rows: [[NSNumber]] = worn ? [[NSNumber(value: epoch - 20), NSNumber(value: 80)]] : []
    return PolarGarminActivity.decode(packet(epoch, count, rows), receivedAt: time)!
}
var store = PolarGarminActivityHistory()
for index in 0...12 {
    let time = start.addingTimeInterval(Double(index * 300))
    expect(store.ingest(reading(time, 1000 + index * 100), at: time, calendar: calendar), "Ordered activity")
    if index < 12 {
        expect(store.stepsLastHour(at: time, calendar: calendar) == nil, "Partial interval unknown")
    }
}
expect(store.stepsLastHour(at: noon, calendar: calendar) == 1200, "Complete hour")
expect(store.freshActivity(at: noon, calendar: calendar)?.latestHeartRate == 80, "Fresh HR")
expect(!store.ingest(reading(noon, 9999), at: noon, calendar: calendar), "Duplicate rejected")
expect(store.freshActivity(at: noon, calendar: calendar)?.dailySteps == 2200, "Duplicate does not replace")
var other = PolarGarminActivityHistory()
expect(other.stepsLastHour(at: noon, calendar: calendar) == nil, "Devices independent")
let gap = noon.addingTimeInterval(13 * 60)
expect(store.freshActivity(at: gap, calendar: calendar) == nil, "Stale packet hidden")
expect(store.ingest(reading(gap, 2400, worn: false), at: gap, calendar: calendar), "Gap accepted as new run")
expect(store.stepsLastHour(at: gap, calendar: calendar) == nil, "Gap not zero-filled")
expect(store.freshActivity(at: gap, calendar: calendar)?.latestHeartRate == nil, "Stale HR hidden")
let reset = gap.addingTimeInterval(300)
expect(store.ingest(reading(reset, 10), at: reset, calendar: calendar), "Counter reset accepted")
expect(store.stepsLastHour(at: reset, calendar: calendar) == nil, "Reset starts new run")
let midnight = calendar.startOfDay(for: noon).addingTimeInterval(86400)
expect(other.ingest(reading(midnight.addingTimeInterval(-60), 10000), at: midnight.addingTimeInterval(-60), calendar: calendar), "Prior day")
expect(other.freshActivity(at: midnight, calendar: calendar)?.dailySteps == nil, "Yesterday is not today's steps")
expect(other.ingest(reading(midnight, 0), at: midnight, calendar: calendar), "New day")
expect(other.stepsLastHour(at: midnight, calendar: calendar) == nil, "Midnight resets interval coverage")
print("Polar Garmin activity history passed")
