import Foundation
import CoreBluetooth

struct DiscoveredPeripheral: Identifiable, Hashable {
    var id: UUID
    var name: String
    var rssi: Int
}

/// ELM327-over-BLE client. All CoreBluetooth callbacks arrive on the main
/// queue (central created with queue: .main); results are forwarded to the
/// app state through closures.
final class BLEManager: NSObject {
    var onStateChange: ((String) -> Void)?
    var onDiscovered: (([DiscoveredPeripheral]) -> Void)?
    var onConnected: ((Bool, String) -> Void)?
    /// Live signal strength of the remembered dongle for car finder.
    var onFinderRSSI: ((Int) -> Void)?
    private var finderScanning = false

    func startFinderScan() {
        start()
        guard let central = central, central.state == .poweredOn else { return }
        finderScanning = true
        central.scanForPeripherals(withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }
    func stopFinderScan() {
        finderScanning = false
        if connectedPeripheral == nil { central?.stopScan() }
    }

    private var central: CBCentralManager?
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var discovered: [UUID: DiscoveredPeripheral] = [:]
    private var connectedPeripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var notifyChar: CBCharacteristic?
    private var writeType: CBCharacteristicWriteType = .withoutResponse
    private var buffer = ""
    private var pending: CheckedContinuation<String, Never>?
    private var pendingTimeout: DispatchWorkItem?
    private(set) var isReady = false
    /// Remembered dongle for auto-reconnect.
    private var rememberedId: UUID? {
        get { UserDefaults.standard.string(forKey: "lastDongleUUID").flatMap(UUID.init) }
        set { UserDefaults.standard.set(newValue?.uuidString, forKey: "lastDongleUUID") }
    }
    private var manualDisconnect = false
    private var autoConnecting = false

    /// Only OBD2 readers pass: known dongle names, or the serial-style
    /// Bluetooth services ELM327 dongles advertise. Everything else
    /// (headphones, TVs, random nearby devices) is ignored.
    private func isLikelyOBD(name: String, advertisementData: [String: Any]) -> Bool {
        let lowered = name.lowercased()
        let keywords = ["zus", "nonda", "obd", "elm", "vgate", "veepeak", "bafx",
                        "konnwei", "icar", "carista", "bluedriver", "fixd",
                        "scan", "dongle", "mini", "ios-vlink", "vlink"]
        if keywords.contains(where: { lowered.contains($0) }) { return true }
        if let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] {
            let fragments = ["FFF0", "FFE0", "6E400001", "18F0", "FFF5"]
            return services.contains { svc in
                fragments.contains(where: { svc.uuidString.uppercased().contains($0) })
            }
        }
        return false
    }

    // Common ELM327 BLE service/characteristic UUID fragments.
    private let preferredFragments = ["FFF1", "FFF2", "FFE1", "2AF0", "2AF1", "6E400002", "6E400003"]

    func start() {
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
        }
    }

    func scan() {
        start()
        guard let central = central, central.state == .poweredOn else {
            onStateChange?("Bluetooth not ready")
            return
        }
        discovered.removeAll()
        onDiscovered?([])
        onStateChange?("Scanning…")
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    func stopScan() { central?.stopScan() }

    func connect(id: UUID) {
        guard let central = central, let p = peripherals[id] else { return }
        stopScan()
        connectedPeripheral = p
        p.delegate = self
        onStateChange?("Connecting to \(p.name ?? "dongle")…")
        central.connect(p, options: nil)
    }

    func disconnect() {
        manualDisconnect = true
        autoConnecting = false
        if let p = connectedPeripheral { central?.cancelPeripheralConnection(p) }
        cleanupConnection()
    }

    /// Scan quietly for the remembered dongle and connect when it appears.
    func autoReconnect() {
        start()
        guard rememberedId != nil, connectedPeripheral == nil,
              let central = central, central.state == .poweredOn else { return }
        manualDisconnect = false
        onStateChange?("Looking for your dongle…")
        central.scanForPeripherals(withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
    }

    private func cleanupConnection() {
        isReady = false
        writeChar = nil
        notifyChar = nil
        connectedPeripheral = nil
        buffer = ""
        if let pending = pending {
            self.pending = nil
            pending.resume(returning: "")
        }
    }

    /// Send one ELM command and wait for the '>' prompt. Returns raw response
    /// text, or "" on timeout / not connected. One command at a time.
    func send(_ command: String, timeout: TimeInterval = 2.5) async -> String {
        guard isReady, let p = connectedPeripheral, let wc = writeChar else { return "" }
        // Wait briefly if another command is in flight.
        var waited = 0.0
        while pending != nil && waited < 3.0 {
            try? await Task.sleep(nanoseconds: 50_000_000)
            waited += 0.05
        }
        guard pending == nil else { return "" }
        buffer = ""
        let payload = command + "\r"
        guard let data = payload.data(using: .ascii) else { return "" }
        return await withCheckedContinuation { (cont: CheckedContinuation<String, Never>) in
            pending = cont
            let work = DispatchWorkItem { [weak self] in
                guard let self = self, let c = self.pending else { return }
                self.pending = nil
                c.resume(returning: self.buffer)
            }
            pendingTimeout = work
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: work)
            // Chunk writes for small MTUs.
            let mtu = max(20, p.maximumWriteValueLength(for: writeType))
            var offset = 0
            while offset < data.count {
                let end = min(offset + mtu, data.count)
                p.writeValue(data.subdata(in: offset..<end), for: wc, type: writeType)
                offset = end
            }
        }
    }

    private func handleIncoming(_ text: String) {
        buffer += text
        if buffer.contains(">") {
            pendingTimeout?.cancel()
            if let c = pending {
                pending = nil
                let response = buffer
                buffer = ""
                c.resume(returning: response)
            }
        }
    }

    private func finishSetup() {
        guard writeChar != nil, notifyChar != nil else { return }
        isReady = true
        Task { @MainActor [weak self] in
            guard let self = self else { return }
            self.onStateChange?("Initializing ELM327…")
            _ = await self.send("ATZ", timeout: 4)
            _ = await self.send("ATE0")
            _ = await self.send("ATL0")
            _ = await self.send("ATS0")
            _ = await self.send("ATH0")
            _ = await self.send("ATSP0", timeout: 4)
            self.onStateChange?("Connected")
            self.onConnected?(true, self.connectedPeripheral?.name ?? "OBD2 dongle")
        }
    }
}

extension BLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            onStateChange?("Bluetooth ready")
            autoReconnect()
        case .poweredOff: onStateChange?("Bluetooth is off")
        case .unauthorized: onStateChange?("Bluetooth permission denied")
        case .unsupported: onStateChange?("Bluetooth not supported")
        default: onStateChange?("Bluetooth unavailable")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? "Unknown device"
        let isRemembered = peripheral.identifier == rememberedId
        if finderScanning, isRemembered || rememberedId == nil {
            onFinderRSSI?(RSSI.intValue)
        }
        guard isRemembered || isLikelyOBD(name: name, advertisementData: advertisementData) else { return }
        peripherals[peripheral.identifier] = peripheral
        if isRemembered, connectedPeripheral == nil, !manualDisconnect, !autoConnecting, !finderScanning {
            autoConnecting = true
            connect(id: peripheral.identifier)
            return
        }
        discovered[peripheral.identifier] = DiscoveredPeripheral(id: peripheral.identifier, name: name, rssi: RSSI.intValue)
        let sorted = discovered.values.sorted { $0.rssi > $1.rssi }
        onDiscovered?(sorted)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        rememberedId = peripheral.identifier
        autoConnecting = false
        onStateChange?("Discovering services…")
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        onStateChange?("Connection failed")
        onConnected?(false, "")
        cleanupConnection()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        onStateChange?("Disconnected")
        onConnected?(false, "")
        cleanupConnection()
        autoConnecting = false
        if !manualDisconnect { autoReconnect() }
    }
}

extension BLEManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let chars = service.characteristics else { return }
        for ch in chars {
            let uuid = ch.uuid.uuidString.uppercased()
            let isPreferred = preferredFragments.contains(where: { uuid.contains($0) })
            if ch.properties.contains(.notify) || ch.properties.contains(.indicate) {
                if notifyChar == nil || isPreferred {
                    notifyChar = ch
                    peripheral.setNotifyValue(true, for: ch)
                }
            }
            if ch.properties.contains(.writeWithoutResponse) || ch.properties.contains(.write) {
                if writeChar == nil || isPreferred {
                    writeChar = ch
                    writeType = ch.properties.contains(.writeWithoutResponse) ? .withoutResponse : .withResponse
                }
            }
        }
        // Give discovery a beat to finish across services, then initialize.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self = self, !self.isReady else { return }
            self.finishSetup()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value,
              let text = String(data: data, encoding: .ascii) ?? String(data: data, encoding: .utf8) else { return }
        handleIncoming(text)
    }
}

// MARK: - ELM response parsing
enum ELMParser {
    /// Extract hex bytes from a raw ELM response, dropping prompts, echoes,
    /// SEARCHING / NO DATA / OK lines.
    static func hexBytes(from response: String) -> [UInt8] {
        var bytes: [UInt8] = []
        let cleaned = response
            .replacingOccurrences(of: ">", with: " ")
            .replacingOccurrences(of: "\r", with: "\n")
        for rawLine in cleaned.split(separator: "\n") {
            let line = rawLine.trimmingCharacters(in: .whitespaces).uppercased()
            if line.isEmpty || line.contains("SEARCHING") || line.contains("NO DATA") ||
               line.contains("OK") || line.contains("ELM") || line.contains("STOPPED") ||
               line.contains("ERROR") || line.contains("UNABLE") || line.contains("?") {
                continue
            }
            let hexOnly = line.filter { $0.isHexDigit }
            guard hexOnly.count >= 2, hexOnly.count % 2 == 0 else { continue }
            var idx = hexOnly.startIndex
            while idx < hexOnly.endIndex {
                let next = hexOnly.index(idx, offsetBy: 2)
                if let b = UInt8(hexOnly[idx..<next], radix: 16) { bytes.append(b) }
                idx = next
            }
        }
        return bytes
    }

    /// Data bytes following the 0x41 + PID header for a Mode 01 response.
    static func mode01Data(from response: String, pid: UInt8) -> [UInt8]? {
        let bytes = hexBytes(from: response)
        for i in 0..<max(0, bytes.count - 1) {
            if bytes[i] == 0x41 && bytes[i + 1] == pid {
                return Array(bytes.dropFirst(i + 2))
            }
        }
        return nil
    }

    /// Parse DTCs from a Mode 03 (0x43) or Mode 07 (0x47) response.
    ///
    /// A car can answer with several ECU frames in one response, e.g.
    /// `47 01 26 47` (one pending P2647) followed by `47 00` from another
    /// module (none pending). The byte after the mode is the DTC count.
    /// Treating the whole response as one flat list of code pairs turns
    /// those `47 00` / `43 00` frames into fake C0700 / C0300 codes, so
    /// walk frame by frame using the count, and dedupe the result.
    static func dtcs(from response: String, mode: UInt8) -> [String] {
        let bytes = hexBytes(from: response)
        var codes: [String] = []
        var i = 0
        while i < bytes.count {
            guard bytes[i] == mode else { i += 1; continue }
            let rest = Array(bytes.dropFirst(i + 1))
            // Count-byte framing: mode, count, then count code pairs,
            // optionally followed by zero padding or the next ECU frame.
            if let countByte = rest.first {
                let count = Int(countByte)
                let pairsEnd = 1 + count * 2
                if count <= 32, rest.count >= pairsEnd {
                    let tail = Array(rest.dropFirst(pairsEnd))
                    if tail.isEmpty || tail.allSatisfy({ $0 == 0 }) || tail.first == mode {
                        for pair in 0..<count {
                            let a = rest[1 + pair * 2], b = rest[2 + pair * 2]
                            if a == 0 && b == 0 { continue }
                            codes.append(codeString(a, b))
                        }
                        i += 1 + pairsEnd
                        continue
                    }
                }
            }
            // No count byte (older protocols): pairs until padding or
            // the next frame's mode byte.
            var j = i + 1
            while j + 1 < bytes.count {
                let a = bytes[j], b = bytes[j + 1]
                if a == 0 && b == 0 { break }
                codes.append(codeString(a, b))
                j += 2
                if j < bytes.count && bytes[j] == mode { break }
            }
            i = max(j, i + 1)
        }
        var seen = Set<String>()
        return codes.filter { seen.insert($0).inserted }
    }

    private static func codeString(_ a: UInt8, _ b: UInt8) -> String {
        let letters: [Character] = ["P", "C", "B", "U"]
        let letter = letters[Int(a >> 6) & 0x03]
        let d1 = (a >> 4) & 0x03
        let d2 = a & 0x0F
        let d3 = (b >> 4) & 0x0F
        let d4 = b & 0x0F
        return "\(letter)\(d1)\(String(d2, radix: 16).uppercased())\(String(d3, radix: 16).uppercased())\(String(d4, radix: 16).uppercased())"
    }

    /// VIN from Mode 09 PID 02: 49 02 <count> <ascii bytes...>
    static func vin(from response: String) -> String? {
        let bytes = hexBytes(from: response)
        guard let start = bytes.firstIndex(of: 0x49), bytes.count > start + 2 else { return nil }
        var rest = Array(bytes.dropFirst(start + 2))
        if let first = rest.first, first < 0x20 { rest.removeFirst() } // message count
        let ascii = rest.filter { $0 >= 0x20 && $0 < 0x7F }
        guard ascii.count >= 11 else { return nil }
        return String(bytes: ascii, encoding: .ascii)
    }

    /// Readiness from Mode 01 PID 01 data bytes A B C D.
    static func readiness(from data: [UInt8]) -> Readiness? {
        guard data.count >= 4 else { return nil }
        let a = data[0], b = data[1], c = data[2], d = data[3]
        var r = Readiness()
        r.milOn = (a & 0x80) != 0
        r.dtcCount = Int(a & 0x7F)
        // Byte B: continuous monitors (misfire, fuel, components) —
        // low nibble = supported, high nibble = not complete.
        let continuous: [(String, Int)] = [("Misfire", 0), ("Fuel System", 1), ("Components", 2)]
        for (name, bit) in continuous {
            if (b >> bit) & 1 == 1 {
                r.monitors.append((name, (b >> (bit + 4)) & 1 == 0))
            }
        }
        // Bytes C/D: non-continuous monitors (spark ignition set).
        let names = ["Catalyst", "Heated Catalyst", "Evaporative", "Secondary Air",
                     "A/C Refrigerant", "Oxygen Sensor", "O2 Sensor Heater", "EGR System"]
        for bit in 0..<8 {
            if (c >> bit) & 1 == 1 {
                r.monitors.append((names[bit], (d >> bit) & 1 == 0))
            }
        }
        return r
    }
}
