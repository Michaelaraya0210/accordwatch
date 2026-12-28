import Foundation
import SwiftUI
import CoreLocation
import UserNotifications

@MainActor
final class AppState: NSObject, ObservableObject {
    // Live data
    @Published var values: [String: Double] = [:]
    @Published var connected = false
    @Published var connectionLabel = "Not connected"
    @Published var deviceName = ""
    @Published var scanning = false
    @Published var discovered: [DiscoveredPeripheral] = []
    @Published var codes: [String] = []
    @Published var pendingCodes: [String] = []
    @Published var freezeFrame: [(String, String)] = []
    @Published var readiness: Readiness?
    @Published var bannerText: String?
    @Published var bannerLevel: AlertLevel = .normal
    @Published var isRecording = false
    @Published var drives: [DriveRecord] = []
    @Published var minVoltageSeen: Double?
    @Published var currentLocation: CLLocation?
    @Published var selectedTab: Int = 0
    @Published var pendingDriveID: UUID?
    /// Rolling in-memory history of the pinned sensor for the Graph
    /// dashboard (~1 point/sec, capped at 1800 = 30 min).
    @Published var pinnedHistory: [Double] = []
    private var historySensorId: String = ""
    private var lastHistoryDate = Date.distantPast

    @Published var settings: AppSettings {
        didSet { saveSettings() }
    }

    let ble = BLEManager()
    let liveActivity = LiveActivityManager()
    private let locationManager = CLLocationManager()
    private var pollTask: Task<Void, Never>?
    private var currentDrive: DriveRecord?
    private var lastSampleDate = Date.distantPast
    private var parkedSince: Date?
    private var lastAlertFired: [String: Date] = [:]
    private var demoTick: Double = 0
    private var demoStart = Date()

    override init() {
        self.settings = AppState.loadSettings()
        super.init()
        drives = AppState.loadDrives()
        ble.onStateChange = { [weak self] text in
            Task { @MainActor in self?.connectionLabel = text }
        }
        ble.onDiscovered = { [weak self] list in
            Task { @MainActor in self?.discovered = list }
        }
        ble.onConnected = { [weak self] ok, name in
            Task { @MainActor in
                guard let self = self else { return }
                self.connected = ok
                self.deviceName = name
                if ok {
                    self.startPolling()
                    self.requestLocation()
                    Task { await self.scanCodes() }
                } else if !self.settings.demoMode {
                    self.stopPolling()
                    self.finishDrive()
                }
            }
        }
        UNUserNotificationCenter.current().delegate = self
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyNearestTenMeters
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.pausesLocationUpdatesAutomatically = false
        if settings.demoMode {
            startDemo()
        }
    }

    // MARK: Persistence
    private static var documents: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    private static func loadSettings() -> AppSettings {
        let url = documents.appendingPathComponent("settings.json")
        if let data = try? Data(contentsOf: url),
           var decoded = try? JSONDecoder().decode(AppSettings.self, from: data) {
            if let i = decoded.alertRules.firstIndex(where: { $0.sensorId == "coolant" }),
               decoded.alertRules[i].warnHigh == 220, decoded.alertRules[i].critHigh == 235 {
                decoded.alertRules[i].warnHigh = 225
                decoded.alertRules[i].critHigh = 230
            }
            return decoded
        }
        return AppSettings()
    }
    private func saveSettings() {
        let url = AppState.documents.appendingPathComponent("settings.json")
        if let data = try? JSONEncoder().encode(settings) {
            try? data.write(to: url, options: .atomic)
        }
    }
    private static func loadDrives() -> [DriveRecord] {
        let url = documents.appendingPathComponent("drives.json")
        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode([DriveRecord].self, from: data) {
            return decoded.sorted { $0.start > $1.start }
        }
        return []
    }
    private func saveDrives() {
        let url = AppState.documents.appendingPathComponent("drives.json")
        if let data = try? JSONEncoder().encode(drives) {
            try? data.write(to: url, options: .atomic)
        }
    }

    // MARK: Derived
    var pinnedSensor: Sensor { SensorCatalog.sensor(settings.pinnedSensorId) }
    var allGroups: [SensorGroup] { SensorGroup.premade + settings.customGroups }
    var selectedGroup: SensorGroup {
        allGroups.first(where: { $0.id == settings.selectedGroupId }) ?? SensorGroup.premade[0]
    }
    var gridSensorIds: [String] {
        if settings.selectedGroupId == "custom" { return settings.customSelection }
        return selectedGroup.sensorIds
    }
    var activeSensorIds: [String] {
        var ids = Set<String>()
        ids.insert(settings.pinnedSensorId)
        ids.formUnion(settings.secondaryIds)
        ids.formUnion(gridSensorIds)
        ids.formUnion(["coolant", "ltft", "o2s2", "catTemp", "voltage", "rpm", "speed",
                       "fuelLevel", "load", "intakeTemp"])
        return SensorCatalog.all.map { $0.id }.filter { ids.contains($0) }
    }
    func level(for sensorId: String) -> AlertLevel {
        guard let v = values[sensorId],
              let rule = settings.alertRules.first(where: { $0.sensorId == sensorId }) else { return .normal }
        return rule.level(for: v)
    }
    var worstLevel: AlertLevel {
        settings.alertRules.map { level(for: $0.sensorId) }.max() ?? .normal
    }

    // MARK: Connection / demo
    func scanForDongles() {
        scanning = true
        ble.scan()
        Task {
            try? await Task.sleep(nanoseconds: 12_000_000_000)
            scanning = false
            ble.stopScan()
            // No banner when nothing found — header connect icon shows status.
        }
    }
    func connect(_ id: UUID) {
        scanning = false
        ble.connect(id: id)
    }
    func disconnect() {
        ble.disconnect()
        connected = false
        connectionLabel = "Not connected"
        if !settings.demoMode { stopPolling(); finishDrive() }
        if !settings.demoMode { endLiveActivity() }
    }
    func setDemo(_ on: Bool) {
        settings.demoMode = on
        if on { startDemo() } else {
            connectionLabel = connected ? "Connected" : "Not connected"
            if !connected { stopPolling(); finishDrive(); values = [:] }
            if !isRecording { endLiveActivity() }
        }
    }
    private func startDemo() {
        demoStart = Date()
        demoTick = 0
        connectionLabel = "Demo mode"
        deviceName = "Simulated Accord"
        codes = ["P0301", "P0420", "P2647"]
        pendingCodes = []
        readiness = Readiness(milOn: true, dtcCount: 3, monitors: [
            ("Misfire", true), ("Fuel System", true), ("Components", true),
            ("Catalyst", false), ("Evaporative", false), ("Oxygen Sensor", true),
            ("O2 Sensor Heater", true), ("EGR System", true)
        ])
        startPolling()
    }
    var isLive: Bool { connected || settings.demoMode }

    // MARK: Polling
    private func startPolling() {
        pollTask?.cancel()
        pollTask = Task { @MainActor [weak self] in
            guard let self = self else { return }
            while !Task.isCancelled {
                if self.settings.demoMode {
                    self.demoTick += 1
                    for id in self.activeSensorIds {
                        self.values[id] = self.demoValue(for: id)
                    }
                    self.afterValuesUpdated()
                    try? await Task.sleep(nanoseconds: 1_000_000_000)
                } else if self.connected {
                    for id in self.activeSensorIds {
                        if Task.isCancelled || !self.connected { break }
                        let sensor = SensorCatalog.sensor(id)
                        let response = await self.ble.send(sensor.command)
                        if let data = ELMParser.mode01Data(from: response, pid: sensor.pid),
                           let v = SensorCatalog.decode(sensor: sensor, bytes: data) {
                            self.values[id] = v
                        }
                    }
                    self.afterValuesUpdated()
                    try? await Task.sleep(nanoseconds: 200_000_000)
                } else {
                    break
                }
            }
        }
    }
    private func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
    }

    private func demoValue(for id: String) -> Double {
        let t = demoTick
        let warm = min(1.0, t / 180.0)               // warm up over ~3 min
        let wave = sin(t / 9.0)
        switch id {
        case "coolant": return 95 + warm * 108 + wave * 3
        case "rpm": return 750 + max(0, sin(t / 14.0)) * 1600 + wave * 40
        case "speed": return max(0, sin(t / 14.0)) * 48
        case "load": return 22 + max(0, sin(t / 14.0)) * 45
        case "stft": return sin(t / 5.0) * 3
        case "ltft": return 5 + sin(t / 40.0) * 2.5
        case "map": return 32 + max(0, sin(t / 14.0)) * 55
        case "timing": return 12 + wave * 4
        case "intakeTemp": return 88 + wave * 2
        case "maf": return 3.2 + max(0, sin(t / 14.0)) * 14
        case "throttle": return 14 + max(0, sin(t / 14.0)) * 30
        case "o2s2": return 0.70 + sin(t / 23.0) * 0.06
        case "milDistance": return 412
        case "fuelLevel": return 63 - t / 3600
        case "warmups": return 4
        case "baro": return 98
        case "catTemp": return 400 + warm * 720 + wave * 25
        case "voltage": return 13.9 + sin(t / 31.0) * 0.15
        case "eqRatio": return 1.0 + sin(t / 7.0) * 0.02
        case "relThrottle": return 8 + max(0, sin(t / 14.0)) * 28
        case "ambient": return 76
        case "hybridLife": return 81
        case "fuelRate": return 0.4 + max(0, sin(t / 14.0)) * 1.6
        default: return 0
        }
    }

    private func afterValuesUpdated() {
        // Feed the Graph dashboard history (demo data included).
        if historySensorId != settings.pinnedSensorId {
            historySensorId = settings.pinnedSensorId
            pinnedHistory = []
        }
        if let v = values[settings.pinnedSensorId],
           Date().timeIntervalSince(lastHistoryDate) >= 1 {
            lastHistoryDate = Date()
            pinnedHistory.append(v)
            if pinnedHistory.count > 1800 {
                pinnedHistory.removeFirst(pinnedHistory.count - 1800)
            }
        }
        if let v = values["voltage"] {
            if minVoltageSeen == nil || v < minVoltageSeen! { minVoltageSeen = v }
        }
        checkAlerts()
        updateRecording()
        updateLiveActivity()
    }

    // MARK: Recording
    private func updateRecording() {
        // Demo data never becomes a recorded drive (no save, no share
        // reminder, no REC). Live Activity still previews in demo.
        if settings.demoMode {
            if currentDrive != nil { currentDrive = nil; isRecording = false }
            return
        }
        // Hybrid-aware trip detection, ZUS-style: a drive is a connected
        // session with movement, not "engine running." The Accord Hybrid
        // shuts its engine off constantly, so RPM 0 alone never ends a
        // drive. It ends on disconnect, or after being parked with the
        // engine off for driveEndDelayMinutes.
        let rpm = values["rpm"] ?? 0
        let speed = values["speed"] ?? 0
        let active = isLive && (rpm > 0 || speed > 1)
        if active {
            parkedSince = nil
            if currentDrive == nil {
                UNUserNotificationCenter.current()
                    .removePendingNotificationRequests(withIdentifiers: ["share-reminder"])
                currentDrive = DriveRecord(start: Date(), codes: codes)
                isRecording = true
                requestNotificationPermission()
                startLiveActivity()
            }
        } else if currentDrive != nil {
            if parkedSince == nil { parkedSince = Date() }
            if let since = parkedSince,
               Date().timeIntervalSince(since) > TimeInterval(max(1, settings.driveEndDelayMinutes) * 60) {
                // Trip really ended when he parked, not 5 minutes later.
                finishDrive(endedAt: since)
                return
            }
        }
        guard currentDrive != nil else { return }
        // Sample every second while active; while parked engine-off,
        // every 10 seconds is plenty (coolant soak) and keeps logs lean.
        let parkedFor = parkedSince.map { Date().timeIntervalSince($0) } ?? 0
        let sampleInterval: TimeInterval = parkedFor > 30 ? 10 : 1
        if Date().timeIntervalSince(lastSampleDate) >= sampleInterval {
            lastSampleDate = Date()
            let offset = Date().timeIntervalSince(currentDrive!.start)
            var sampleValues = values
            // GPS speed alongside OBD speed, ZUS-style. Only when the
            // fix is fresh and CoreLocation reports a valid speed.
            if let loc = currentLocation, loc.speed >= 0,
               Date().timeIntervalSince(loc.timestamp) < 10 {
                sampleValues["gpsSpeed"] = loc.speed * 2.23694
            }
            currentDrive?.samples.append(DriveSample(offset: offset, values: sampleValues))
            if currentDrive!.samples.count % 30 == 0 { persistCurrentDrive() }
        }
    }
    private func persistCurrentDrive() {
        guard let drive = currentDrive else { return }
        if let idx = drives.firstIndex(where: { $0.id == drive.id }) {
            drives[idx] = drive
        } else {
            drives.insert(drive, at: 0)
        }
        saveDrives()
    }
    func finishDrive(endedAt: Date? = nil) {
        guard var drive = currentDrive else { return }
        drive.end = endedAt ?? Date()
        drive.codes = codes
        currentDrive = nil
        isRecording = false
        parkedSince = nil
        if drive.samples.count >= 5 {
            if let idx = drives.firstIndex(where: { $0.id == drive.id }) {
                drives[idx] = drive
            } else {
                drives.insert(drive, at: 0)
            }
            saveDrives()
            scheduleShareReminder(for: drive)
        }
        saveParkedSpot()
        if !isLive { endLiveActivity() }
    }

    /// A few minutes after parking, nudge Michael to share the drive
    /// with his AI. Tapping opens Tools > Drives with that drive highlighted.
    private func scheduleShareReminder(for drive: DriveRecord) {
        guard settings.shareReminderEnabled else { return }
        requestNotificationPermission()
        let minutes = max(1, Int(drive.duration / 60))
        var parts = ["\(minutes) min"]
        if let mc = drive.maxCoolant { parts.append("max coolant \(Int(mc))°F") }
        parts.append(drive.codes.isEmpty ? "no codes"
                     : "\(drive.codes.count) code\(drive.codes.count == 1 ? "" : "s")")
        let content = UNMutableNotificationContent()
        content.title = "Drive saved"
        content.body = parts.joined(separator: " · ") + ". Tap to share with your AI."
        content.sound = .default
        content.userInfo = ["driveID": drive.id.uuidString]
        let delay = TimeInterval(max(1, settings.shareReminderDelayMinutes) * 60)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        let request = UNNotificationRequest(identifier: "share-reminder",
                                            content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }
    func markEvent(_ text: String = "Marked by driver") {
        let event = DriveEvent(date: Date(), text: text)
        if currentDrive != nil {
            currentDrive?.events.append(event)
            persistCurrentDrive()
            bannerText = "Event marked in drive log"
            bannerLevel = .normal
        } else {
            bannerText = "No drive recording right now — event not saved"
            bannerLevel = .warning
        }
    }
    func deleteDrive(_ drive: DriveRecord) {
        drives.removeAll { $0.id == drive.id }
        saveDrives()
    }
    func drivesSince(_ date: Date?) -> [DriveRecord] {
        guard let date else { return drives }
        return drives.filter { $0.start > date }
    }
    func bundleCSVFileURL(drives: [DriveRecord], label: String) -> URL {
        let slug = label.lowercased().replacingOccurrences(of: " ", with: "-")
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("accord-drives-\(slug).csv")
        try? DriveRecord.mergedCSV(drives: drives).write(to: url, atomically: true, encoding: .utf8)
        return url
    }
    func markBundleSent() {
        settings.lastBundleSentDate = Date()
        saveSettings()
    }
    func csvFileURL(for drive: DriveRecord) -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("accord-drive-\(drive.id.uuidString.prefix(8)).csv")
        try? drive.csv().write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    // MARK: Alerts
    private func checkAlerts() {
        var worst: (AlertRule, AlertLevel, Double)?
        for rule in settings.alertRules where rule.enabled {
            guard let v = values[rule.sensorId] else { continue }
            let lvl = rule.level(for: v)
            if lvl > .normal, worst == nil || lvl > worst!.1 {
                worst = (rule, lvl, v)
            }
            if lvl == .critical {
                let last = lastAlertFired[rule.sensorId] ?? .distantPast
                if Date().timeIntervalSince(last) > 600 {   // quiet repeat: 10 min
                    lastAlertFired[rule.sensorId] = Date()
                    let sensor = SensorCatalog.sensor(rule.sensorId)
                    fireNotification(title: "\(sensor.shortName) critical",
                                     body: "\(sensor.name) is \(sensor.formatWithUnit(v)).")
                    currentDrive?.events.append(DriveEvent(date: Date(),
                        text: "\(sensor.shortName) critical at \(sensor.formatWithUnit(v))"))
                }
            }
        }
        if let (rule, lvl, v) = worst {
            let sensor = SensorCatalog.sensor(rule.sensorId)
            bannerText = "\(sensor.shortName) \(lvl == .critical ? "critical" : "warning"): \(sensor.formatWithUnit(v))"
            bannerLevel = lvl
        } else if bannerLevel != .normal {
            bannerText = nil
            bannerLevel = .normal
        }
    }
    private func requestNotificationPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }
    private func fireNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    // MARK: Live Activity
    private func activityState() -> DriveActivityAttributes.ContentState {
        let hero = pinnedSensor
        let secondaryItems = settings.secondaryIds.prefix(3).map { id in
            let s = SensorCatalog.sensor(id)
            return DriveActivityAttributes.ContentState.Secondary(
                label: s.shortName,
                value: s.formatWithUnit(values[id]),
                icon: s.icon)
        }
        let secondaries = secondaryItems.prefix(2)
            .map { "\($0.label) \($0.value)" }
            .joined(separator: " · ")
        let alert = worstLevel == .critical
        let heroLevel = level(for: hero.id)
        let rule = settings.alertRules.first(where: { $0.sensorId == hero.id && $0.enabled })
        let warnHigh = rule?.warnHigh
        let allCodes = codes + pendingCodes.filter { !codes.contains($0) }
        return DriveActivityAttributes.ContentState(
            heroName: hero.shortName,
            heroValue: hero.format(values[hero.id]),
            heroUnit: hero.unit,
            heroIcon: hero.icon,
            secondaryText: secondaries,
            isRecording: isRecording,
            isAlert: alert,
            alertText: alert ? (bannerText ?? "Alert") : "",
            heroFraction: activityFraction(hero: hero, value: values[hero.id]),
            warnFraction: warnHigh.map { activityFraction(hero: hero, value: $0) },
            warnText: warnHigh.map { "Alert \(hero.format($0))\(hero.unit)" },
            statusText: heroLevel == .critical ? "Critical"
                : heroLevel == .warning ? "Warning" : "Normal",
            secondaries: secondaryItems,
            codeText: allCodes.isEmpty ? "No codes"
                : "\(allCodes.count) code\(allCodes.count == 1 ? "" : "s")",
            codeDetail: allCodes.prefix(3).joined(separator: " · ")
        )
    }
    /// Live Activity bar mapping. Coolant uses a 70...260°F window so a
    /// cold/warming engine still shows meaningful fill (104°F ≈ 18%,
    /// alert tick 225°F ≈ 82%); the dashboard gauge keeps its own
    /// 100...260 displayRange via Sensor.fraction(of:).
    private func activityFraction(hero: Sensor, value: Double?) -> Double {
        guard let value else { return 0 }
        if hero.id == "coolant" {
            return min(max((value - 70) / (260 - 70), 0), 1)
        }
        return hero.fraction(of: value)
    }
    private func startLiveActivity() {
        liveActivity.start(carName: settings.carInfo.displayName, state: activityState())
    }
    private func updateLiveActivity() {
        if isLive && !liveActivity.isRunning { startLiveActivity() }
        liveActivity.update(state: activityState())
    }
    private func endLiveActivity() {
        liveActivity.end(state: activityState())
    }

    // MARK: Scanner
    func scanCodes() async {
        if settings.demoMode {
            codes = ["P0301", "P0420", "P2647"]
            pendingCodes = []
            freezeFrame = [("Coolant", "203 °F"), ("RPM", "812 rpm"), ("Load", "18 %"), ("Speed", "0 mph")]
            return
        }
        guard connected else { return }
        let stored = await ble.send("03", timeout: 4)
        codes = ELMParser.dtcs(from: stored, mode: 0x43)
        let pending = await ble.send("07", timeout: 4)
        pendingCodes = ELMParser.dtcs(from: pending, mode: 0x47)
        await readFreezeFrame()
        await readReadiness()
        currentDrive?.codes = codes
    }
    func clearCodes() async {
        if settings.demoMode {
            codes = []
            pendingCodes = []
            bannerText = "Codes cleared (demo)"
            bannerLevel = .normal
            return
        }
        guard connected else { return }
        _ = await ble.send("04", timeout: 4)
        await scanCodes()
        bannerText = codes.isEmpty ? "Codes cleared" : "Clear sent — codes still present"
        bannerLevel = codes.isEmpty ? .normal : .warning
    }
    private func readFreezeFrame() async {
        var rows: [(String, String)] = []
        for id in ["coolant", "rpm", "load", "speed"] {
            let sensor = SensorCatalog.sensor(id)
            let response = await ble.send("02" + sensor.pidHex + "00", timeout: 3)
            let bytes = ELMParser.hexBytes(from: response)
            // 42 <pid> <frame> <data...>
            if let idx = bytes.firstIndex(of: 0x42), bytes.count > idx + 3 {
                let data = Array(bytes.dropFirst(idx + 3))
                if let v = SensorCatalog.decode(sensor: sensor, bytes: data) {
                    rows.append((sensor.shortName, sensor.formatWithUnit(v)))
                }
            }
        }
        freezeFrame = rows
    }
    func readReadiness() async {
        if settings.demoMode { return }
        guard connected else { return }
        let response = await ble.send("0101", timeout: 3)
        if let data = ELMParser.mode01Data(from: response, pid: 0x01) {
            readiness = ELMParser.readiness(from: data)
        }
    }
    func readVIN() async {
        if settings.demoMode {
            bannerText = "Demo mode — VIN not read"
            bannerLevel = .warning
            return
        }
        guard connected else {
            bannerText = "Connect the dongle first, then read VIN"
            bannerLevel = .warning
            return
        }
        let response = await ble.send("0902", timeout: 5)
        if let vin = ELMParser.vin(from: response) {
            settings.carInfo.vin = vin
            bannerText = "VIN read from car"
            bannerLevel = .normal
        } else {
            bannerText = "Car did not report a VIN"
            bannerLevel = .warning
        }
    }

    // MARK: Location / car finder
    func requestLocation() {
        locationManager.requestWhenInUseAuthorization()
        locationManager.startUpdatingLocation()
    }
    func saveParkedSpot() {
        guard let loc = currentLocation else { return }
        settings.parkedLatitude = loc.coordinate.latitude
        settings.parkedLongitude = loc.coordinate.longitude
        settings.parkedDate = Date()
    }
    var parkedLocation: CLLocation? {
        guard let lat = settings.parkedLatitude, let lon = settings.parkedLongitude else { return nil }
        return CLLocation(latitude: lat, longitude: lon)
    }
    var parkedDistanceText: String? {
        guard let parked = parkedLocation, let here = currentLocation else { return nil }
        let meters = here.distance(from: parked)
        if meters < 1609 { return "\(Int(meters * 3.28084)) ft away" }
        return String(format: "%.1f mi away", meters / 1609.34)
    }
}

extension AppState: CLLocationManagerDelegate {
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        Task { @MainActor in self.currentLocation = loc }
    }
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedWhenInUse ||
           manager.authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }
}


extension AppState: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse,
                                            withCompletionHandler completionHandler: @escaping () -> Void) {
        let driveID = response.notification.request.content.userInfo["driveID"] as? String
        Task { @MainActor in
            if let driveID = driveID, let uuid = UUID(uuidString: driveID) {
                self.pendingDriveID = uuid
                self.selectedTab = 3
            }
        }
        completionHandler()
    }
}
