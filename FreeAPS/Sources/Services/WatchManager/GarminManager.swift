import Combine
@preconcurrency import ConnectIQ
import CoreFoundation
import Foundation
import Swinject

// MARK: - Polar activity transport (display diagnostics only)
// The Garmin sends its daily step total and overlapping recent HR history, not dose commands.
// Keep data in memory, separate by device, and never use this feed as a therapy input.
struct PolarGarminActivity: Equatable, Sendable {
    struct HeartRateSample: Equatable, Sendable {
        let timestamp: Date
        let bpm: Int
    }

    let timestamp: Date
    let dailySteps: Int?
    let heartRates: [HeartRateSample]

    var latestHeartRate: Int? { heartRates.last?.bpm }

    static let freshness: TimeInterval = 12 * 60

    func isFresh(at now: Date) -> Bool {
        let age = now.timeIntervalSince(timestamp)
        return age >= -60 && age <= Self.freshness
    }

    private static func number(_ value: Any?) -> Double? {
        guard let n = value as? NSNumber, CFGetTypeID(n) != CFBooleanGetTypeID(),
              n.doubleValue.isFinite else { return nil }
        return n.doubleValue
    }

    static func decode(_ body: [String: Any], receivedAt now: Date) -> Self? {
        guard number(body["boostActivity"]) == 1,
              let seconds = number(body["t"]), seconds > 0,
              let count = number(body["cum"]), count.rounded() == count,
              count >= -1, count <= 1_000_000,
              let rows = body["hr"] as? [[NSNumber]], rows.count <= 20 else { return nil }
        let time = Date(timeIntervalSince1970: seconds)
        guard now.timeIntervalSince(time) >= -60,
              now.timeIntervalSince(time) <= freshness else { return nil }
        var samples: [TimeInterval: HeartRateSample] = [:]
        for row in rows {
            guard row.count == 2,
                  let t = number(row[0]), let hr = number(row[1]),
                  t > 0, t <= seconds, seconds - t <= 660,
                  hr.rounded() == hr, hr > 0, hr <= 300 else { return nil }
            samples[t] = HeartRateSample(timestamp: Date(timeIntervalSince1970: t), bpm: Int(hr))
        }
        let values = samples.values.sorted { $0.timestamp < $1.timestamp }
        return Self(timestamp: time, dailySteps: count < 0 ? nil : Int(count), heartRates: values)
    }
}
// A per-device, read-only activity history. A missing counter, a long gap,
// a reset or a day boundary starts a new step run; no missing interval is zero-filled.
struct PolarGarminActivityHistory: Sendable {
    private struct StepInterval: Sendable {
        let start: Date
        let end: Date
        let count: Int
    }

    private(set) var latest: PolarGarminActivity?
    private var hrByTime: [Date: PolarGarminActivity.HeartRateSample] = [:]
    private var steps: [StepInterval] = []
    private var runStart: Date?
    private static let maxGap: TimeInterval = 12 * 60
    private static let historyWindow: TimeInterval = 2 * 60 * 60

    @discardableResult
    mutating func ingest(_ packet: PolarGarminActivity, at now: Date, calendar: Calendar = .current) -> Bool {
        guard packet.isFresh(at: now), latest.map({ packet.timestamp > $0.timestamp }) ?? true else { return false }
        if let prior = latest, let old = prior.dailySteps, let new = packet.dailySteps,
           new >= old, packet.timestamp.timeIntervalSince(prior.timestamp) <= Self.maxGap,
           calendar.isDate(prior.timestamp, inSameDayAs: packet.timestamp)
        {
            if runStart == nil { runStart = prior.timestamp }
            steps.append(StepInterval(start: prior.timestamp, end: packet.timestamp, count: new - old))
        } else {
            steps.removeAll()
            runStart = packet.dailySteps == nil ? nil : packet.timestamp
        }
        for sample in packet.heartRates { hrByTime[sample.timestamp] = sample }
        let cutoff = now.addingTimeInterval(-Self.historyWindow)
        hrByTime = hrByTime.filter { $0.key >= cutoff }
        steps.removeAll { $0.end < cutoff }
        latest = packet
        return true
    }

    func freshActivity(at now: Date, calendar: Calendar = .current) -> PolarGarminActivity? {
        guard let latest, latest.isFresh(at: now) else { return nil }
        let freshHR = hrByTime.values.filter {
            let age = now.timeIntervalSince($0.timestamp)
            return age >= 0 && age <= PolarGarminActivity.freshness
        }.sorted { $0.timestamp < $1.timestamp }
        return PolarGarminActivity(
            timestamp: latest.timestamp,
            dailySteps: calendar.isDate(latest.timestamp, inSameDayAs: now) ? latest.dailySteps : nil,
            heartRates: freshHR
        )
    }

    // Display estimate for a complete 60-minute interval ending at the last
    // counter reading. Require a fresh HR sample as evidence the watch is worn.
    func stepsLastHour(at now: Date, calendar: Calendar = .current) -> Int? {
        guard let activity = freshActivity(at: now, calendar: calendar),
              activity.dailySteps != nil, activity.latestHeartRate != nil,
              let runStart else { return nil }
        let end = activity.timestamp
        let start = end.addingTimeInterval(-3600)
        guard end <= now, runStart <= start else { return nil }
        let sum = steps.reduce(0.0) { total, interval in
            let duration = interval.end.timeIntervalSince(interval.start)
            let overlap = min(end, interval.end).timeIntervalSince(max(start, interval.start))
            return total + Double(interval.count) * max(0, overlap) / duration
        }
        return Int(sum.rounded())
    }
}
// END Polar activity transport

@MainActor protocol GarminManager: Sendable {
    func selectDevices() async -> [CodableDevice]
    func updateListDevices(devices: [CodableDevice])
    var devices: [CodableDevice] { get }
    var polarActivity: PolarGarminActivity? { get }
    var polarStepsLastHour: Int? { get }
    func sendState(_ data: Data)
    func sendBGTPState(_ data: Data)
    func setBGTPStateRequest(_ req: (@Sendable() async -> Data)?)

    var stateRequest: (@Sendable() async -> Data)? { get }
    func setStateRequest(_ req: (@Sendable() async -> Data)?)
}

extension GarminManager {
    var polarActivity: PolarGarminActivity? { nil }
    var polarStepsLastHour: Int? { nil }
    func sendBGTPState(_ data: Data) {}
    func setBGTPStateRequest(_ req: (@Sendable() async -> Data)?) {}
}

extension Notification.Name {
    static let openFromGarminConnect = Notification.Name("Notification.Name.openFromGarminConnect")
}

@MainActor
final class BaseGarminManager: NSObject, GarminManager {
    private enum Config {
        static let watchfaceUUID = UUID(uuidString: "EC3420F6-027D-49B3-B45F-D81D6D3ED90A")
        static let watchdataUUID = UUID(uuidString: "71CF0982-CA41-42A5-8441-EA81D36056C3")
        static let bgtpUUID = UUID(uuidString: "D9303D24-D79F-4620-B827-1A27138950B4")
    }

    private let connectIQ = ConnectIQ.sharedInstance()

    private let appCoordinator: AppCoordinator

    private let notificationCenter: NotificationCenter

    @Persisted(key: "BaseGarminManager.persistedDevices") private var persistedDevices: [CodableDevice] = []

    private var watchfaces: [IQApp] = []
    private var bgtpWatchfaces: [IQApp] = []
    private var polarActivityByDevice: [UUID: PolarGarminActivityHistory] = [:]
    private var lastPolarRequest: [UUID: Date] = [:]

    private func freshestPolarHistory(at now: Date) -> PolarGarminActivityHistory? {
        polarActivityByDevice.values.filter { $0.latest?.isFresh(at: now) == true }
            .max { ($0.latest?.timestamp ?? .distantPast) < ($1.latest?.timestamp ?? .distantPast) }
    }

    var polarActivity: PolarGarminActivity? {
        let now = Date()
        return freshestPolarHistory(at: now)?.freshActivity(at: now)
    }

    var polarStepsLastHour: Int? {
        let now = Date()
        return freshestPolarHistory(at: now)?.stepsLastHour(at: now)
    }
    private var bgtpStateRequest: (@Sendable() async -> Data)?

    func setBGTPStateRequest(_ req: (@Sendable() async -> Data)?) {
        bgtpStateRequest = req
    }

    private(set) var stateRequest: (@Sendable() async -> Data)?

    func setStateRequest(_ req: (@Sendable() async -> Data)?) {
        stateRequest = req
    }

    private let stateSubject = PassthroughSubject<NSDictionary, Never>()
    private let bgtpStateSubject = PassthroughSubject<NSDictionary, Never>()

    private var devicesRaw: [IQDevice] = [] {
        didSet {
            persistedDevices = devicesRaw.map(CodableDevice.init)
            let selected = Set(persistedDevices.map(\.id))
            polarActivityByDevice = polarActivityByDevice.filter { selected.contains($0.key) }
            lastPolarRequest = lastPolarRequest.filter { selected.contains($0.key) }
            watchfaces = []
            bgtpWatchfaces = []
            devicesRaw.forEach { device in
                connectIQ?.register(forDeviceEvents: device, delegate: self)
                let watchfaceApp = IQApp(
                    uuid: Config.watchfaceUUID,
                    store: UUID(),
                    device: device
                )
                let watchDataFieldApp = IQApp(
                    uuid: Config.watchdataUUID,
                    store: UUID(),
                    device: device
                )
                watchfaces.append(watchfaceApp!)
                watchfaces.append(watchDataFieldApp!)
                connectIQ?.register(forAppMessages: watchfaceApp, delegate: self)
                if let bgtp = IQApp(uuid: Config.bgtpUUID, store: UUID(), device: device) {
                    bgtpWatchfaces.append(bgtp)
                    connectIQ?.register(forAppMessages: bgtp, delegate: self)
                }
            }
        }
    }

    var devices: [CodableDevice] {
        persistedDevices
    }

    private let lifetime = Lifetime()

    private var selectContinuation: CheckedContinuation<[CodableDevice], Never>?
    private var selectTimeoutTask: Task<Void, Never>?

    init(
        notificationCenter: NotificationCenter,
        appCoordinator: AppCoordinator
    ) {
        self.notificationCenter = notificationCenter
        self.appCoordinator = appCoordinator
        super.init()

        connectIQ?.initialize(withUrlScheme: "freeaps-x", uiOverrideDelegate: self)

        restoreDevices()

        subscribeToOpenFromGarminConnect()
        setupApplications()
        subscribeState()
    }

    private func restoreDevices() {
        devicesRaw = persistedDevices.map(\.iqDevice)
    }

    private func subscribeToOpenFromGarminConnect() {
        notificationCenter
            .publisher(for: .openFromGarminConnect)
            .sink { notification in
                guard let url = notification.object as? URL else { return }
                self.parseDevicesFor(url: url)
            }
            .store(in: lifetime)
    }

    private func sendToWatchface(state: NSDictionary, apps: [IQApp]) {
        let connectIQ = self.connectIQ
        // NSDictionary is non-Sendable Foundation type;
        // if ConnectIQ delivers these callbacks on main and doesn't share `state` concurrently, capturing it into the @Sendable callback is safe.
        nonisolated(unsafe) let state = state
        apps.forEach { app in
            connectIQ?.getAppStatus(app) { status in
                guard status?.isInstalled ?? false else {
                    debug(.service, "Garmin: watchface app not installed")
                    return
                }
                debug(.service, "Garmin: sending message to watchface")

                connectIQ?.sendMessage(state, to: app, progress: { _, _ in
                    // debug(.service, "Garmin: sending progress: \(Int(Double(sent) / Double(all) * 100)) %")
                }, completion: { result in
                    if result == .success {
                        debug(.service, "Garmin: message sent")
                    } else {
                        debug(.service, "Garmin: message failed")
                    }
                })
            }
        }
    }

    private func subscribeState() {
        stateSubject
            .throttle(for: .seconds(10), scheduler: DispatchQueue.main, latest: true)
            .sink { state in
                self.sendToWatchface(state: state, apps: self.watchfaces)
            }
            .store(in: lifetime)

        bgtpStateSubject
            .throttle(for: .seconds(10), scheduler: DispatchQueue.main, latest: true)
            .sink { state in
                self.sendToWatchface(state: state, apps: self.bgtpWatchfaces)
            }
            .store(in: lifetime)
    }

    // Reply only to the requesting/connected Polar device, not all watches.
    private func requestPolarState(for deviceID: UUID) async {
        guard persistedDevices.contains(where: { $0.id == deviceID }), let request = bgtpStateRequest else { return }
        let now = Date()
        if let last = lastPolarRequest[deviceID], now.timeIntervalSince(last) < 10 { return }
        lastPolarRequest[deviceID] = now
        let data = await request()
        guard let object = try? JSONSerialization.jsonObject(with: data) as? NSDictionary else { return }
        let apps = bgtpWatchfaces.filter { $0.device?.uuid == deviceID }
        sendToWatchface(state: object, apps: apps)
    }

    private func parseDevicesFor(url: URL) {
        let parsed = connectIQ?.parseDeviceSelectionResponse(from: url) as? [IQDevice] ?? []
        devicesRaw = parsed
        finishSelection(with: parsed.map(CodableDevice.init))
    }

    private func setupApplications() {
        devices.forEach { _ in
        }
    }

    func selectDevices() async -> [CodableDevice] {
        let selected: [CodableDevice] = await withCheckedContinuation { continuation in
            // abandon any in-flight selection
            finishSelection(with: [])

            selectContinuation = continuation
            connectIQ?.showDeviceSelection()

            // replaces .timeout(120).replaceEmpty(with: [])
            selectTimeoutTask = Task { @MainActor in
                try? await Task.sleep(for: .seconds(120))
                guard !Task.isCancelled else { return }
                finishSelection(with: [])
            }
        }
        return selected // .map(\.iqDevice)
    }

    private func finishSelection(with result: [CodableDevice]) {
        selectTimeoutTask?.cancel()
        selectTimeoutTask = nil
        selectContinuation?.resume(returning: result)
        selectContinuation = nil
    }

    func updateListDevices(devices: [CodableDevice]) {
        devicesRaw = devices.map(\.iqDevice)
    }

    func sendState(_ data: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: data, options: []) as? NSDictionary else {
            return
        }
        stateSubject.send(object)
    }

    func sendBGTPState(_ data: Data) {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? NSDictionary else { return }
        bgtpStateSubject.send(object)
    }
}

extension BaseGarminManager: IQUIOverrideDelegate {
    nonisolated func needsToInstallConnectMobile() {
        debug(.apsManager, NSLocalizedString("Garmin is not available", comment: ""))
        Task { @MainActor in
            let messageCont = MessageContent(
                content: NSLocalizedString(
                    "The app Garmin Connect must be installed to use for iAPS.\n Go to App Store to download it",
                    comment: ""
                ),
                type: .warning
            )
            appCoordinator.sendAlertMessage(messageCont)
        }
    }
}

extension BaseGarminManager: IQDeviceEventDelegate {
    nonisolated func deviceStatusChanged(_ device: IQDevice, status: IQDeviceStatus) {
        let deviceID: UUID? = device.uuid
        let uuidForLog = String(describing: deviceID)
        Task { @MainActor in
            switch status {
            case .invalidDevice:
                debug(.service, "Garmin: invalidDevice, Device: \(uuidForLog)")
            case .bluetoothNotReady:
                debug(.service, "Garmin: bluetoothNotReady, Device: \(uuidForLog)")
            case .notFound:
                debug(.service, "Garmin: notFound, Device: \(uuidForLog)")
            case .notConnected:
                debug(.service, "Garmin: notConnected, Device: \(uuidForLog)")
            case .connected:
                debug(.service, "Garmin: connected, Device: \(uuidForLog)")
                if let deviceID { await requestPolarState(for: deviceID) }
            @unknown default:
                debug(.service, "Garmin: unknown state, Device: \(uuidForLog)")
            }
        }
    }
}

extension BaseGarminManager: IQAppMessageDelegate {
    nonisolated func receivedMessage(_ message: Any, from app: IQApp) {
        guard let appID = app.uuid else { return }
        let deviceID = app.device?.uuid
        let isStatus = message as? String == "status"
        let activity = (message as? [String: Any]).flatMap {
            PolarGarminActivity.decode($0, receivedAt: Date())
        }
        // Never log raw messages: packets may contain personal health data.
        guard isStatus || activity != nil else { return }
        Task { @MainActor in
            if appID == Config.bgtpUUID {
                guard let deviceID, persistedDevices.contains(where: { $0.id == deviceID }) else { return }
                if let activity {
                    // Reject stale/out-of-order and duplicate packets, but still answer the status request.
                    var history = polarActivityByDevice[deviceID] ?? PolarGarminActivityHistory()
                    if history.ingest(activity, at: Date()) {
                        polarActivityByDevice[deviceID] = history
                        debug(.service, "Garmin Polar: activity packet received")
                    }
                }
                // A v1.0.2 activity packet is also a state request. Older v1.0.1 status messages still work.
                await requestPolarState(for: deviceID)
            } else if isStatus, let watchState = await stateRequest?() {
                sendState(watchState)
            }
        }
    }
}

struct CodableDevice: Codable, Equatable {
    let id: UUID
    let modelName: String
    let friendlyName: String

    init(iqDevice: IQDevice) {
        id = iqDevice.uuid
        modelName = iqDevice.modelName
        friendlyName = iqDevice.modelName
    }

    var iqDevice: IQDevice {
        IQDevice(id: id, modelName: modelName, friendlyName: friendlyName)
    }
}
