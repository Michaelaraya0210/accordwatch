import Foundation
import SwiftUI

// MARK: - Theme
enum Theme {
    static let background = Color(red: 0.07, green: 0.10, blue: 0.17)      // #12192B ZUS navy
    static let card = Color.white.opacity(0.06)
    static let cardBorder = Color.white.opacity(0.09)
    static let mint = Color(red: 0.62, green: 0.89, blue: 0.75)            // #9fe3c0
    static let blue = Color(red: 0.56, green: 0.79, blue: 1.0)
    static let amber = Color(red: 1.0, green: 0.82, blue: 0.54)
    static let pink = Color(red: 0.95, green: 0.65, blue: 0.76)            // #f2a7c3, critical only
    static let secondaryText = Color(red: 0.65, green: 0.69, blue: 0.73)
}

// MARK: - Sensors
struct Sensor: Identifiable, Hashable {
    let id: String
    let pid: UInt8
    let name: String
    let shortName: String
    let unit: String
    let icon: String
    let decimals: Int


    /// Per-sensor accent color (icon + label only, ZUS-style).
    var accent: Color {
        switch id {
        case "coolant": return Color(red: 1.0, green: 0.42, blue: 0.42)      // red
        case "catTemp": return Color(red: 1.0, green: 0.58, blue: 0.25)      // orange
        case "voltage": return Color(red: 1.0, green: 0.84, blue: 0.30)      // yellow
        case "ltft", "stft": return Theme.mint                                 // mint
        case "o2s2", "eqRatio": return Color(red: 0.45, green: 0.75, blue: 1.0) // blue
        case "rpm": return Color(red: 0.65, green: 0.55, blue: 1.0)           // purple
        case "speed": return Color(red: 0.35, green: 0.90, blue: 0.85)        // teal
        case "load", "throttle", "relThrottle": return Color(red: 1.0, green: 0.65, blue: 0.85) // pink-ish
        case "hybridLife": return Color(red: 0.45, green: 0.95, blue: 0.55)   // green
        case "fuelLevel", "fuelRate": return Color(red: 1.0, green: 0.75, blue: 0.35) // amber
        case "intakeTemp", "ambient": return Color(red: 0.55, green: 0.85, blue: 1.0) // sky
        case "timing": return Color(red: 0.85, green: 0.65, blue: 1.0)        // lavender
        default: return Theme.blue
        }
    }

    var pidHex: String { String(format: "%02X", pid) }
    var command: String { "01" + pidHex }

    func format(_ value: Double?) -> String {
        guard let value = value else { return "--" }
        return String(format: "%.\(decimals)f", value)
    }
    func formatWithUnit(_ value: Double?) -> String {
        guard value != nil else { return "--" }
        return format(value) + (unit.isEmpty ? "" : " " + unit)
    }
}

enum SensorCatalog {
    static let all: [Sensor] = [
        Sensor(id: "coolant",    pid: 0x05, name: "Coolant Temperature", shortName: "Coolant", unit: "°F", icon: "thermometer.medium", decimals: 0),
        Sensor(id: "rpm",        pid: 0x0C, name: "Engine RPM", shortName: "RPM", unit: "rpm", icon: "gauge.with.dots.needle.50percent", decimals: 0),
        Sensor(id: "speed",      pid: 0x0D, name: "Vehicle Speed", shortName: "Speed", unit: "mph", icon: "speedometer", decimals: 0),
        Sensor(id: "load",       pid: 0x04, name: "Engine Load", shortName: "Load", unit: "%", icon: "engine.combustion", decimals: 0),
        Sensor(id: "stft",       pid: 0x06, name: "Fuel Trim Short Term B1", shortName: "Trim ST", unit: "%", icon: "fuelpump", decimals: 1),
        Sensor(id: "ltft",       pid: 0x07, name: "Fuel Trim Long Term B1", shortName: "Trim LT", unit: "%", icon: "fuelpump.fill", decimals: 1),
        Sensor(id: "map",        pid: 0x0B, name: "Intake Manifold Pressure", shortName: "MAP", unit: "kPa", icon: "wind", decimals: 0),
        Sensor(id: "timing",     pid: 0x0E, name: "Timing Advance", shortName: "Timing", unit: "°", icon: "timer", decimals: 1),
        Sensor(id: "intakeTemp", pid: 0x0F, name: "Intake Air Temperature", shortName: "Intake", unit: "°F", icon: "thermometer.low", decimals: 0),
        Sensor(id: "maf",        pid: 0x10, name: "Mass Air Flow", shortName: "MAF", unit: "g/s", icon: "aqi.medium", decimals: 1),
        Sensor(id: "throttle",   pid: 0x11, name: "Throttle Position", shortName: "Throttle", unit: "%", icon: "pedal.accelerator", decimals: 0),
        Sensor(id: "o2s2",       pid: 0x15, name: "O2 Sensor 2 Voltage", shortName: "O2 S2", unit: "V", icon: "waveform.path.ecg", decimals: 2),
        Sensor(id: "milDistance",pid: 0x21, name: "Distance With MIL On", shortName: "MIL Dist", unit: "mi", icon: "exclamationmark.triangle", decimals: 0),
        Sensor(id: "fuelLevel",  pid: 0x2F, name: "Fuel Level", shortName: "Fuel", unit: "%", icon: "fuelpump.circle", decimals: 0),
        Sensor(id: "warmups",    pid: 0x30, name: "Warmups Since Codes Cleared", shortName: "Warmups", unit: "", icon: "flame", decimals: 0),
        Sensor(id: "baro",       pid: 0x33, name: "Barometric Pressure", shortName: "Baro", unit: "kPa", icon: "barometer", decimals: 0),
        Sensor(id: "catTemp",    pid: 0x3C, name: "Catalyst Temp B1S1", shortName: "Cat Temp", unit: "°F", icon: "flame.fill", decimals: 0),
        Sensor(id: "voltage",    pid: 0x42, name: "Control Module Voltage", shortName: "Voltage", unit: "V", icon: "bolt.fill", decimals: 1),
        Sensor(id: "eqRatio",    pid: 0x44, name: "Fuel-Air Equivalence Ratio", shortName: "EQ Ratio", unit: "λ", icon: "scalemass", decimals: 2),
        Sensor(id: "relThrottle",pid: 0x45, name: "Relative Throttle Position", shortName: "Rel Throttle", unit: "%", icon: "pedal.accelerator.fill", decimals: 0),
        Sensor(id: "ambient",    pid: 0x46, name: "Ambient Air Temperature", shortName: "Ambient", unit: "°F", icon: "cloud.sun", decimals: 0),
        Sensor(id: "hybridLife", pid: 0x5B, name: "Hybrid Battery Remaining Life", shortName: "Hybrid Batt", unit: "%", icon: "battery.75percent", decimals: 0),
        Sensor(id: "fuelRate",   pid: 0x5E, name: "Engine Fuel Rate", shortName: "Fuel Rate", unit: "gal/h", icon: "drop.fill", decimals: 2)
    ]

    static func sensor(_ id: String) -> Sensor {
        all.first(where: { $0.id == id }) ?? all[0]
    }

    /// Decode Mode 01 data bytes (A, B, ...) into display units.
    static func decode(sensor: Sensor, bytes: [UInt8]) -> Double? {
        guard let a = bytes.first else { return nil }
        let A = Double(a)
        let B = bytes.count > 1 ? Double(bytes[1]) : 0
        func cToF(_ c: Double) -> Double { c * 9.0 / 5.0 + 32.0 }
        switch sensor.id {
        case "coolant", "intakeTemp", "ambient": return cToF(A - 40)
        case "rpm": return (A * 256 + B) / 4
        case "speed": return A * 0.621371
        case "load", "throttle", "fuelLevel", "relThrottle", "hybridLife": return A * 100 / 255
        case "stft", "ltft": return (A - 128) * 100 / 128
        case "map", "baro": return A
        case "timing": return A / 2 - 64
        case "maf": return (A * 256 + B) / 100
        case "o2s2": return A / 200
        case "milDistance": return (A * 256 + B) * 0.621371
        case "warmups": return A
        case "catTemp": return cToF((A * 256 + B) / 10 - 40)
        case "voltage": return (A * 256 + B) / 1000
        case "eqRatio": return (A * 256 + B) * 2 / 65536
        case "fuelRate": return (A * 256 + B) / 20 * 0.264172
        default: return A
        }
    }
}

// MARK: - Sensor groups
struct SensorGroup: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var sensorIds: [String]
    var isCustom: Bool

    static let premade: [SensorGroup] = [
        SensorGroup(id: "accordWatch", name: "My Accord", sensorIds: ["coolant", "ltft", "stft", "o2s2", "catTemp", "voltage"], isCustom: false),
        SensorGroup(id: "misfireHunt", name: "Misfire Hunt", sensorIds: ["rpm", "timing", "ltft", "stft", "map", "load"], isCustom: false),
        SensorGroup(id: "catCheck", name: "Cat Check", sensorIds: ["eqRatio", "o2s2", "catTemp", "ltft", "coolant", "load"], isCustom: false),
        SensorGroup(id: "vtecWatch", name: "VTEC Watch", sensorIds: ["rpm", "load", "coolant", "throttle", "timing", "voltage"], isCustom: false),
        SensorGroup(id: "hybrid", name: "Hybrid", sensorIds: ["hybridLife", "voltage", "coolant", "rpm", "speed", "load"], isCustom: false),
        SensorGroup(id: "roadTrip", name: "Road Trip", sensorIds: ["speed", "rpm", "coolant", "voltage", "throttle", "fuelLevel"], isCustom: false)
    ]
}

// MARK: - Alerts
enum AlertLevel: Int, Comparable {
    case normal = 0, warning = 1, critical = 2
    static func < (lhs: AlertLevel, rhs: AlertLevel) -> Bool { lhs.rawValue < rhs.rawValue }
    var color: Color {
        switch self {
        case .normal: return Theme.mint
        case .warning: return Theme.amber
        case .critical: return Theme.pink
        }
    }
}

struct AlertRule: Codable, Identifiable, Hashable {
    var id: String { sensorId }
    var sensorId: String
    var enabled: Bool
    var warnLow: Double?
    var warnHigh: Double?
    var critLow: Double?
    var critHigh: Double?

    func level(for value: Double) -> AlertLevel {
        guard enabled else { return .normal }
        if let c = critHigh, value >= c { return .critical }
        if let c = critLow, value <= c { return .critical }
        if let w = warnHigh, value >= w { return .warning }
        if let w = warnLow, value <= w { return .warning }
        return .normal
    }

    static let defaults: [AlertRule] = [
        AlertRule(sensorId: "coolant", enabled: true, warnLow: nil, warnHigh: 225, critLow: nil, critHigh: 230),
        AlertRule(sensorId: "ltft", enabled: true, warnLow: -10, warnHigh: 10, critLow: -18, critHigh: 18),
        AlertRule(sensorId: "voltage", enabled: true, warnLow: 12.4, warnHigh: 15.0, critLow: 11.8, critHigh: 15.5),
        AlertRule(sensorId: "catTemp", enabled: true, warnLow: nil, warnHigh: 1400, critLow: nil, critHigh: 1600),
        AlertRule(sensorId: "hybridLife", enabled: true, warnLow: 40, warnHigh: nil, critLow: 25, critHigh: nil),
        AlertRule(sensorId: "rpm", enabled: false, warnLow: nil, warnHigh: 5500, critLow: nil, critHigh: 6500),
        AlertRule(sensorId: "speed", enabled: false, warnLow: nil, warnHigh: 80, critLow: nil, critHigh: 95)
    ]
}

// MARK: - Car info / maintenance
struct CarInfo: Codable, Hashable {
    var vin: String = ""
    var year: String = "2018"
    var make: String = "Honda"
    var model: String = "Accord Hybrid EX"
    var engine: String = "2.0L hybrid"
    var odometer: String = ""
    var engineMiles: String = ""
    var registrationExpiry: String = ""
    var includeVinInShare: Bool = false
    var displayName: String { "\(year) \(make) \(model)" }
}

struct MaintenanceItem: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var title: String
    var dueMileage: String = ""
    var dueDate: String = ""
    var notes: String = ""
}

// MARK: - Drives
struct DriveSample: Codable, Hashable {
    var offset: Double            // seconds since drive start
    var values: [String: Double]
    var codes: [String]? = nil    // stored + pending at sample time
}

struct DriveEvent: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var date: Date
    var text: String
}

struct DriveRecord: Codable, Identifiable, Hashable {
    var id: UUID = UUID()
    var start: Date
    var end: Date?
    var samples: [DriveSample] = []
    var events: [DriveEvent] = []
    var codes: [String] = []

    var duration: TimeInterval { (end ?? Date()).timeIntervalSince(start) }
    var maxCoolant: Double? { samples.compactMap { $0.values["coolant"] }.max() }
    var minCoolant: Double? { samples.compactMap { $0.values["coolant"] }.min() }
    var ltftRange: (Double, Double)? {
        let v = samples.compactMap { $0.values["ltft"] }
        guard let lo = v.min(), let hi = v.max() else { return nil }
        return (lo, hi)
    }
    var maxRPM: Double? { samples.compactMap { $0.values["rpm"] }.max() }
    var maxSpeed: Double? { samples.compactMap { $0.values["speed"] }.max() }

    func stats(for id: String, warmOnly: Bool = false) -> (min: Double, avg: Double, max: Double)? {
        let v = samples.compactMap { s -> Double? in
            if warmOnly && (s.values["coolant"] ?? 0) < 180 { return nil }
            return s.values[id]
        }
        guard let lo = v.min(), let hi = v.max(), !v.isEmpty else { return nil }
        return (lo, v.reduce(0, +) / Double(v.count), hi)
    }

    func summaryText(car: CarInfo) -> String {
        let df = DateFormatter()
        df.dateStyle = .medium; df.timeStyle = .short
        var lines: [String] = []
        lines.append("Drive log — \(car.displayName) (\(car.engine))")
        if car.includeVinInShare && !car.vin.isEmpty { lines.append("VIN: \(car.vin)") }
        lines.append("Started: \(df.string(from: start))")
        lines.append("Duration: \(Int(duration / 60)) min, \(samples.count) samples")
        let keyIds = ["coolant", "ltft", "stft", "o2s2", "catTemp", "voltage",
                      "rpm", "speed", "load", "timing", "hybridLife", "intakeTemp"]
        for id in keyIds {
            guard let s = stats(for: id) else { continue }
            let sensor = SensorCatalog.sensor(id)
            lines.append("\(sensor.name): min \(sensor.formatWithUnit(s.min)), avg \(sensor.formatWithUnit(s.avg)), max \(sensor.formatWithUnit(s.max))")
        }
        let warmIds = ["ltft", "stft", "o2s2", "catTemp"]
        let warmLines = warmIds.compactMap { id -> String? in
            guard let s = stats(for: id, warmOnly: true) else { return nil }
            let sensor = SensorCatalog.sensor(id)
            return "\(sensor.shortName) avg \(sensor.formatWithUnit(s.avg)) (min \(sensor.formatWithUnit(s.min)), max \(sensor.formatWithUnit(s.max)))"
        }
        if !warmLines.isEmpty {
            lines.append("Warm running (coolant 180°F+): " + warmLines.joined(separator: "; "))
        }
        let uniqueCodes = Array(Set(codes)).sorted()
        if uniqueCodes.isEmpty {
            lines.append("Codes: none")
        } else {
            lines.append("Codes:")
            for code in uniqueCodes {
                lines.append("- \(code): \(DTCInfo.description(for: code))")
            }
        }
        if !events.isEmpty {
            lines.append("Events:")
            let tf = DateFormatter(); tf.timeStyle = .medium
            for e in events { lines.append("- \(tf.string(from: e.date)): \(e.text)") }
        }
        return lines.joined(separator: "\n")
    }

    func csv() -> String { DriveRecord.mergedCSV(drives: [self]) }

    /// One payload for an AI: silent-logging instruction, known-issues
    /// backstory, then each drive's summary oldest → newest.
    static func bundleText(drives: [DriveRecord], car: CarInfo, label: String) -> String {
        let sorted = drives.sorted { $0.start < $1.start }
        var lines: [String] = []
        lines.append("INSTRUCTION FOR THE AI READING THIS: Log this data silently into the car's running history file (Google Drive). Do not summarize or comment unless something is worsening, new, or crosses a threshold — then flag only that. Compare against previous drives in the file to spot trends.")
        lines.append("")
        lines.append("Car: \(car.displayName) (\(car.engine))")
        if car.includeVinInShare && !car.vin.isEmpty { lines.append("VIN: \(car.vin)") }
        lines.append("Known issues: P0301 cylinder 1 misfire (plug/coil already tried, coolant slowly dropping, slight white smoke — suspected head gasket/cracked head), P0420 catalyst efficiency, P2647 VTEC oil pressure. Replacement engine ~50k mi, odometer ~150k. Coolant alert 225°F, critical 230°F.")
        lines.append("Bundle: \(label) — \(sorted.count) drive\(sorted.count == 1 ? "" : "s")")
        for drive in sorted {
            lines.append("")
            lines.append("---")
            lines.append(drive.summaryText(car: car))
        }
        return lines.joined(separator: "\n")
    }

    /// ZUS-style CSV: `Time` + one `Name(unit)` column per sensor that
    /// actually reported, alphabetical, local timestamps, 1 row per
    /// sample. Multiple drives are separated by a blank line, the way
    /// separate ZUS session exports would read back to back.
    static func mergedCSV(drives: [DriveRecord]) -> String {
        let sorted = drives.sorted { $0.start < $1.start }
        let reported = Set(sorted.flatMap { $0.samples.flatMap { $0.values.keys } })
        var columns: [(id: String, header: String, decimals: Int)] =
            SensorCatalog.all.filter { reported.contains($0.id) }
                .map { ($0.id, csvHeader(for: $0), $0.decimals) }
        if reported.contains("gpsSpeed") {
            columns.append(("gpsSpeed", "GPS Speed(mph)", 0))
        }
        columns.sort { $0.header < $1.header }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss"
        var out = (["Time"] + columns.map { $0.header } + ["Codes"]).joined(separator: ",") + "\n"
        for (index, drive) in sorted.enumerated() {
            if index > 0 { out += "\n" }
            for sample in drive.samples {
                var row = [df.string(from: drive.start.addingTimeInterval(sample.offset))]
                for column in columns {
                    if let v = sample.values[column.id] {
                        row.append(String(format: "%.\(column.decimals)f", v))
                    } else {
                        row.append("")
                    }
                }
                row.append((sample.codes ?? []).joined(separator: ";"))
                out += row.joined(separator: ",") + "\n"
            }
        }
        return out
    }

    /// Header names matching ZUS exports where they have an equivalent.
    private static func csvHeader(for sensor: Sensor) -> String {
        let name: String
        switch sensor.id {
        case "coolant": name = "Coolant"
        case "rpm": name = "Revs"
        case "speed": name = "Speed"
        case "ltft": name = "Long Term Fuel Trim Bank 1"
        case "stft": name = "Short Term Fuel Trim Bank 1"
        case "eqRatio": name = "Fuel–Air Commanded Equivalence Ratio"
        case "catTemp": name = "Catalyst Temp"
        default: name = sensor.name
        }
        return sensor.unit.isEmpty ? name : "\(name)(\(sensor.unit))"
    }
}

// MARK: - Dashboard styles
enum DashboardStyle: String, Codable, CaseIterable, Identifiable {
    case guardian, cluster, graph, minimal
    var id: String { rawValue }
    var title: String {
        switch self {
        case .guardian: return "Guardian"
        case .cluster: return "Cluster"
        case .graph: return "Graph"
        case .minimal: return "Minimal"
        }
    }
    var icon: String {
        switch self {
        case .guardian: return "shield.lefthalf.filled"
        case .cluster: return "gauge.with.dots.needle.50percent"
        case .graph: return "chart.xyaxis.line"
        case .minimal: return "circle.dotted"
        }
    }
}

extension Sensor {
    /// Sensible gauge range for arc displays.
    var displayRange: ClosedRange<Double> {
        switch id {
        case "coolant": return 100...260
        case "rpm": return 0...7000
        case "speed": return 0...140
        case "load", "throttle", "fuelLevel", "relThrottle", "hybridLife": return 0...100
        case "stft", "ltft": return -25...25
        case "map", "baro": return 0...120
        case "timing": return -10...40
        case "intakeTemp", "ambient": return 0...160
        case "maf": return 0...40
        case "o2s2": return 0...1
        case "catTemp": return 0...1800
        case "voltage": return 10...16
        case "eqRatio": return 0.8...1.2
        case "fuelRate": return 0...5
        case "milDistance": return 0...1000
        case "warmups": return 0...50
        default: return 0...100
        }
    }
    func fraction(of value: Double?) -> Double {
        guard let value = value else { return 0 }
        let r = displayRange
        return min(max((value - r.lowerBound) / (r.upperBound - r.lowerBound), 0), 1)
    }
}

// MARK: - Settings (persisted as one JSON blob)
struct AppSettings: Codable {
    var pinnedSensorId: String = "coolant"
    var secondaryIds: [String] = ["ltft", "o2s2"]
    var selectedGroupId: String = "accordWatch"
    var customGroups: [SensorGroup] = []
    var customSelection: [String] = SensorGroup.premade[0].sensorIds
    var alertRules: [AlertRule] = AlertRule.defaults
    var carInfo: CarInfo = CarInfo()
    var maintenance: [MaintenanceItem] = []
    var demoMode: Bool = false
    var parkedLatitude: Double?
    var parkedLongitude: Double?
    var parkedDate: Date?
    var shareReminderEnabled: Bool = true
    var shareReminderDelayMinutes: Int = 3
    /// Minutes parked with engine off before a drive auto-ends. Hybrid
    /// engines shut off constantly, so this is minutes, not seconds.
    var driveEndDelayMinutes: Int = 5
    var dashboardStyle: DashboardStyle = .guardian
    var lastBundleSentDate: Date?

    init() {}

    // Tolerant decoding so settings saved by older builds still load
    // when new fields are added.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        pinnedSensorId = try c.decodeIfPresent(String.self, forKey: .pinnedSensorId) ?? "coolant"
        secondaryIds = try c.decodeIfPresent([String].self, forKey: .secondaryIds) ?? ["ltft", "o2s2"]
        selectedGroupId = try c.decodeIfPresent(String.self, forKey: .selectedGroupId) ?? "accordWatch"
        customGroups = try c.decodeIfPresent([SensorGroup].self, forKey: .customGroups) ?? []
        customSelection = try c.decodeIfPresent([String].self, forKey: .customSelection) ?? SensorGroup.premade[0].sensorIds
        alertRules = try c.decodeIfPresent([AlertRule].self, forKey: .alertRules) ?? AlertRule.defaults
        carInfo = try c.decodeIfPresent(CarInfo.self, forKey: .carInfo) ?? CarInfo()
        maintenance = try c.decodeIfPresent([MaintenanceItem].self, forKey: .maintenance) ?? []
        demoMode = try c.decodeIfPresent(Bool.self, forKey: .demoMode) ?? false
        parkedLatitude = try c.decodeIfPresent(Double.self, forKey: .parkedLatitude)
        parkedLongitude = try c.decodeIfPresent(Double.self, forKey: .parkedLongitude)
        parkedDate = try c.decodeIfPresent(Date.self, forKey: .parkedDate)
        shareReminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .shareReminderEnabled) ?? true
        shareReminderDelayMinutes = try c.decodeIfPresent(Int.self, forKey: .shareReminderDelayMinutes) ?? 3
        driveEndDelayMinutes = try c.decodeIfPresent(Int.self, forKey: .driveEndDelayMinutes) ?? 5
        dashboardStyle = try c.decodeIfPresent(DashboardStyle.self, forKey: .dashboardStyle) ?? .guardian
        lastBundleSentDate = try c.decodeIfPresent(Date.self, forKey: .lastBundleSentDate)
    }
}

// MARK: - DTC descriptions
struct DTCDetail {
    var title: String
    var system: String
    var meaning: String
    var symptoms: [String]
    var causes: [String]
    var checkNext: [String]
    var watchSensors: [String]
    var severity: String
}

enum DTCInfo {
    static func description(for code: String) -> String {
        detail(for: code).meaning
    }

    static func detail(for code: String) -> DTCDetail {
        switch code {
        case "P0301", "P0302", "P0303", "P0304":
            let cyl = String(code.suffix(1))
            return DTCDetail(
                title: "Cylinder \(cyl) misfire",
                system: "Powertrain · Ignition / fuel / compression",
                meaning: "The computer detected cylinder \(cyl) misfiring enough to set a code. On this car the plug was changed and the coil was swapped and the misfire stayed on cylinder 1, so think past spark: fuel, compression, or coolant getting in.",
                symptoms: ["Shaking or rough idle, worst on cold start", "Flashing check-engine light while it misfires", "Loss of power, hesitation", "Coolant level slowly dropping, slight white smoke"],
                causes: ["Spark plug or ignition coil", "Fuel injector dirty, leaking, or weak", "Low compression on that cylinder", "Coolant seeping in — head gasket or cracked head", "Vacuum leak or wiring to the coil/injector"],
                checkNext: ["Note if it only shakes cold, then smooths out warm", "Check coolant level cold and watch if it keeps dropping", "Pull the cylinder \(cyl) plug and compare it to the others — a steam-cleaned plug points at coolant", "Compression test, then a cooling-system pressure test"],
                watchSensors: ["Long-term fuel trim", "Short-term fuel trim", "Coolant temp", "RPM", "Timing advance"],
                severity: "Don't drive on a flashing check-engine light — unburned fuel cooks the catalytic converter. A steady light with a smooth engine is less urgent, but don't ignore it.")
        case "P0300":
            return DTCDetail(
                title: "Random / multiple cylinder misfire",
                system: "Powertrain · Ignition / fuel / compression",
                meaning: "More than one cylinder is misfiring, or the computer can't pin it to one cylinder. Usually a shared cause — fuel delivery, air metering, or ignition power — rather than one bad plug.",
                symptoms: ["Rough idle and shaking", "Flashing check-engine light", "Stalling or hard starting", "Poor acceleration"],
                causes: ["Weak fuel pump or clogged filter", "Vacuum leak", "Dirty or failing mass airflow sensor", "Low fuel pressure", "Multiple worn plugs/coils", "Low compression across cylinders"],
                checkNext: ["Check fuel trims — big positive trim points at lean/air or fuel delivery", "Inspect intake and vacuum hoses", "Check plug condition across all cylinders"],
                watchSensors: ["Long-term fuel trim", "Short-term fuel trim", "RPM", "Engine load", "Control module voltage"],
                severity: "Flashing light = stop driving it hard and get it checked. Misfires dump raw fuel into the exhaust and can kill the cat fast.")
        case "P0420":
            return DTCDetail(
                title: "Catalyst efficiency below threshold",
                system: "Powertrain · Emissions / exhaust",
                meaning: "The catalytic converter isn't cleaning the exhaust as well as it should (Bank 1). The computer compares the oxygen sensors before and after the cat — when the downstream sensor starts mirroring the upstream one, the cat is losing efficiency. A misfire or coolant burning can poison a cat, so fix the cause first.",
                symptoms: ["Check-engine light, often no drivability change", "Rotten-egg smell in some cases", "Failed smog / readiness monitor", "Slight power loss if the cat is clogging"],
                causes: ["Worn-out or poisoned catalytic converter", "Misfire sending raw fuel into the cat", "Coolant or oil burning through the exhaust", "Exhaust leak ahead of the downstream O2 sensor", "Failing downstream oxygen sensor"],
                checkNext: ["Watch downstream O2 at warm cruise — healthy is fairly steady around 0.6–0.8V; swinging up and down like the upstream sensor means the cat isn't working", "Fix any misfire/coolant issue before replacing the cat", "Check for exhaust leaks around the manifold and flanges"],
                watchSensors: ["Downstream O2 (S2)", "Catalyst temp", "Long-term fuel trim", "Coolant temp"],
                severity: "Safe to drive short-term in most cases, but it won't pass smog and the root cause (misfire/coolant) can make it worse.")
        case "P2647":
            return DTCDetail(
                title: "VTEC oil pressure switch circuit high",
                system: "Powertrain · VTEC / oil pressure",
                meaning: "The rocker arm actuator (VTEC) oil pressure switch is reading high when it shouldn't. Honda uses oil pressure to engage VTEC, so this is often oil level/condition, a clogged VTEC solenoid screen, or the switch itself. There's no live oil-pressure reading over standard OBD2, so context matters.",
                symptoms: ["Check-engine light, sometimes with a flashing oil-pressure warning", "Limp mode or RPM limited around 3,000–4,000", "Loss of power at higher RPM", "VTEC not engaging"],
                causes: ["Low or dirty oil", "Clogged VTEC solenoid screen/filter", "Failing oil pressure switch", "Wiring or connector issue at the switch", "Low actual oil pressure"],
                checkNext: ["Check oil level on the dipstick first — level and condition", "Fresh oil and filter if it's due", "Clean or replace the VTEC solenoid screen/gasket", "If the oil-pressure light ever stays on solid, shut the engine off — that's real low pressure until proven otherwise"],
                watchSensors: ["RPM", "Engine load", "Coolant temp", "Throttle position", "Control module voltage"],
                severity: "A brief oil-light flash that clears is a warning sign, not a death sentence. A solid oil-pressure light means stop the engine immediately.")
        case "P0171":
            return DTCDetail(
                title: "System too lean (Bank 1)",
                system: "Powertrain · Fuel / air",
                meaning: "Too much air or not enough fuel. The computer is adding extra fuel (positive fuel trim) and still can't get the mixture right.",
                symptoms: ["Rough idle", "Hesitation or surging", "Hard starting", "Misfires at idle"],
                causes: ["Vacuum/intake leak", "Dirty mass airflow sensor", "Weak fuel pump or clogged filter", "Exhaust leak ahead of the O2 sensor"],
                checkNext: ["Watch long-term fuel trim at idle vs. cruise — high at idle, better at cruise points at a vacuum leak", "Inspect intake boot and vacuum hoses", "Clean the MAF sensor"],
                watchSensors: ["Long-term fuel trim", "Short-term fuel trim", "Intake air temp", "Engine load"],
                severity: "Driveable short-term, but lean running can cause misfires and overheating if it gets worse.")
        case "P0172":
            return DTCDetail(
                title: "System too rich (Bank 1)",
                system: "Powertrain · Fuel / air",
                meaning: "Too much fuel or not enough air. The computer is pulling fuel out (negative fuel trim) and still can't lean it enough.",
                symptoms: ["Fuel smell", "Black smoke", "Rough idle, fouled plugs", "Poor gas mileage"],
                causes: ["Leaking fuel injector", "High fuel pressure", "Dirty air filter or restricted intake", "Faulty coolant temp sensor reading cold", "EVAP purge valve stuck open"],
                checkNext: ["Watch fuel trims — strongly negative confirms rich", "Check air filter and intake restriction", "Check coolant temp reading matches reality when warm"],
                watchSensors: ["Long-term fuel trim", "Short-term fuel trim", "Coolant temp", "Downstream O2 (S2)"],
                severity: "Driveable short-term; rich running fouls plugs and can damage the catalytic converter over time.")
        case "P0128":
            return DTCDetail(
                title: "Coolant below regulating temperature",
                system: "Powertrain · Cooling",
                meaning: "The engine is taking too long to warm up, or never reaching full operating temperature. Usually a thermostat stuck open.",
                symptoms: ["Temp gauge reads low", "Heater blows lukewarm", "Poor gas mileage", "Long warm-up time"],
                causes: ["Thermostat stuck open", "Coolant temp sensor reading low", "Low coolant level"],
                checkNext: ["Watch coolant temp on a drive — should reach roughly 190–205°F and hold", "Check coolant level cold", "Feel the upper radiator hose during warm-up — hot too early means the thermostat is open"],
                watchSensors: ["Coolant temp", "Intake air temp", "RPM"],
                severity: "Low urgency. Running cold wastes fuel and adds engine wear, but it won't strand you.")
        case "P0442", "P0455":
            let size = code == "P0442" ? "small" : "large"
            return DTCDetail(
                title: "EVAP leak detected (\(size))",
                system: "Powertrain · Emissions / fuel vapor",
                meaning: "The evaporative emissions system, which traps fuel vapors from the tank, has a \(size) leak. The most common cause by far is the gas cap.",
                symptoms: ["Check-engine light only, usually no drivability change", "Fuel smell near the rear in some cases"],
                causes: ["Loose, damaged, or wrong gas cap", "Cracked EVAP hose", "Purge or vent valve fault", "Fuel filler neck leak"],
                checkNext: ["Tighten the gas cap until it clicks, then drive a few days — the light may clear itself", "Inspect the cap seal for cracks", "Smoke test if the cap isn't it"],
                watchSensors: ["Fuel level", "Long-term fuel trim"],
                severity: "Safe to drive. It will fail smog readiness until fixed, but it won't hurt the engine.")
        default:
            return genericDetail(for: code)
        }
    }

    private static func genericDetail(for code: String) -> DTCDetail {
        let system: String
        let meaning: String
        switch code.first {
        case "P":
            system = "Powertrain · Engine / transmission"
            meaning = "A powertrain code the app doesn't have a plain-English write-up for yet. The first digit after P tells the area: 0 is a generic SAE code, 1–3 are manufacturer-specific, so look it up for this exact car before buying parts."
        case "C":
            system = "Chassis · ABS / brakes / steering / suspension"
            meaning = "A chassis code — ABS, traction control, steering, or suspension. A basic OBD2 dongle often can't read the module that set it, so the exact meaning needs a Honda-capable scanner."
        case "B":
            system = "Body · Airbags / climate / lighting / seats"
            meaning = "A body code — airbags, climate control, lighting, or other cabin systems. A basic OBD2 dongle often can't read the module that set it, so the exact meaning needs a Honda-capable scanner."
        case "U":
            system = "Network · Module communication"
            meaning = "A communication code — one computer in the car isn't talking to another properly. Often a weak battery, bad ground, or a module that lost power, rather than a failed part."
        default:
            system = "Unknown system"
            meaning = "The app doesn't recognize this code format. Look it up for this exact car before buying parts."
        }
        return DTCDetail(
            title: "Trouble code \(code)",
            system: system,
            meaning: meaning,
            symptoms: ["Depends on the system — note any warning lights and when they appear"],
            causes: ["See the lookup for this exact code and car"],
            checkNext: ["Screenshot this code and when it appeared", "Share a drive log with an AI, or look the code up for a 2018 Accord Hybrid", "Don't clear it until you've written it down — the freeze frame data goes with it"],
            watchSensors: ["Control module voltage", "Coolant temp", "RPM"],
            severity: "Unknown until identified. If a red warning light (oil, temperature, brakes) is on solid, treat that as the priority, not the code.")
    }
}

// MARK: - Smog readiness
struct Readiness: Hashable {
    var milOn: Bool = false
    var dtcCount: Int = 0
    var monitors: [(String, Bool)] = []   // name, ready
    static func == (lhs: Readiness, rhs: Readiness) -> Bool {
        lhs.milOn == rhs.milOn && lhs.dtcCount == rhs.dtcCount &&
        lhs.monitors.map { $0.0 + "\($0.1)" } == rhs.monitors.map { $0.0 + "\($0.1)" }
    }
    func hash(into hasher: inout Hasher) { hasher.combine(milOn); hasher.combine(dtcCount) }
}
