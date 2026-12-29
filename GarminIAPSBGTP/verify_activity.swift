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
