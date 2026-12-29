import SwiftUI
import CoreLocation

struct ToolsView: View {
    @EnvironmentObject var state: AppState
    @State private var showPinPicker = false
    @State private var showScanSheet = false
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section("Connection") {
                    HStack {
                        Circle().fill(state.isLive ? Theme.mint : Theme.secondaryText)
                            .frame(width: 9, height: 9)
                        Text(state.settings.demoMode ? "Demo mode" :
                             state.connected ? (state.deviceName.isEmpty ? "Connected" : state.deviceName) :
                             state.connectionLabel)
                        Spacer()
                        if state.connected {
                            Button("Disconnect") { state.disconnect() }
                        }
                    }
                    if !state.connected {
                        Button {
                            state.scanForDongles()
                            showScanSheet = true
                        } label: {
                            HStack {
                                Label(state.scanning ? "Scanning…" : "Scan for OBD2 dongle",
                                      systemImage: "antenna.radiowaves.left.and.right")
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundColor(Theme.secondaryText)
                            }
                        }
                    }
                    Toggle("Demo mode", isOn: Binding(
                        get: { state.settings.demoMode },
                        set: { state.setDemo($0) }))
                }
                .listRowBackground(Color.white.opacity(0.06))

                Section("Drive") {
                    NavigationLink(value: "drives") {
                        Label("Drives (\(state.drives.count))", systemImage: "road.lanes")
                    }
                    Picker("End drive after parked", selection: Binding(
                        get: { state.settings.driveEndDelayMinutes },
                        set: { state.settings.driveEndDelayMinutes = $0 })) {
                        Text("2 min").tag(2)
                        Text("5 min").tag(5)
                        Text("10 min").tag(10)
                        Text("15 min").tag(15)
                    }
                    if state.isRecording {
                        Button(role: .destructive) {
                            state.finishDrive()
                        } label: {
                            Label("End current drive now", systemImage: "stop.circle.fill")
                        }
                    }
                    Toggle("Share reminder after parking", isOn: Binding(
                        get: { state.settings.shareReminderEnabled },
                        set: { state.settings.shareReminderEnabled = $0 }))
                    if state.settings.shareReminderEnabled {
                        Picker("Remind me after", selection: Binding(
                            get: { state.settings.shareReminderDelayMinutes },
                            set: { state.settings.shareReminderDelayMinutes = $0 })) {
                            Text("1 min").tag(1)
                            Text("3 min").tag(3)
                            Text("5 min").tag(5)
                            Text("10 min").tag(10)
                        }
                    }
                    Button {
                        state.markEvent()
                    } label: {
                        Label("Mark event in drive log", systemImage: "mappin.and.ellipse")
                    }
                    .disabled(!state.isRecording)
                    NavigationLink {
                        CarFinderView()
                    } label: {
                        Label("Car finder", systemImage: "location.fill")
                    }
                }
                .listRowBackground(Color.white.opacity(0.06))

                Section("Car") {
                    NavigationLink {
                        CarInfoView()
                    } label: {
                        Label("Car info", systemImage: "car.fill")
                    }
                    NavigationLink {
                        BatteryView()
                    } label: {
                        Label("Battery check", systemImage: "bolt.fill")
                    }
                    NavigationLink {
                        MaintenanceView()
                    } label: {
                        Label("Maintenance", systemImage: "wrench.fill")
                    }
                }
                .listRowBackground(Color.white.opacity(0.06))

                Section("Display & alerts") {
                    Picker(selection: Binding(
                        get: { state.settings.dashboardStyle },
                        set: { state.settings.dashboardStyle = $0 })) {
                        ForEach(DashboardStyle.allCases) { style in
                            Label(style.title, systemImage: style.icon).tag(style)
                        }
                    } label: {
                        Label("Dashboard style", systemImage: "rectangle.3.group")
                    }
                    Button {
                        showPinPicker = true
                    } label: {
                        HStack {
                            Label("Pin sensor", systemImage: "pin.fill")
                            Spacer()
                            Text(state.pinnedSensor.shortName).foregroundColor(Theme.secondaryText)
                        }
                    }
                    NavigationLink {
                        ThresholdsView()
                    } label: {
                        Label("Alert thresholds", systemImage: "bell.badge.fill")
                    }
                }
                .listRowBackground(Color.white.opacity(0.06))
            }
            .scrollContentBackground(.hidden)
            .background { GlassBackdrop() }
            .glassList()
            .navigationTitle("Tools")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: String.self) { route in
                if route == "drives" { DrivesView() }
            }
            .sheet(isPresented: $showPinPicker) { PinPickerView() }
            .sheet(isPresented: $showScanSheet) { BluetoothScanSheet() }
            .onAppear {
                state.requestLocation()
                openPendingDrive()
            }
            .onChange(of: state.pendingDriveID) { _, _ in openPendingDrive() }
        }
    }

    private func openPendingDrive() {
        if state.pendingDriveID != nil && path.last != "drives" {
            path = ["drives"]
        }
    }
}

// MARK: - Drives
struct DrivesView: View {
    @EnvironmentObject var state: AppState
    @State private var shareItems: [Any]? = nil
    @State private var pendingMarkSent = false

    private var bundles: [(label: String, drives: [DriveRecord])] {
        let now = Date()
        var out: [(String, [DriveRecord])] = []
        if let last = state.drives.first { out.append(("Last drive", [last])) }
        out.append(("Since last send", state.drivesSince(state.settings.lastBundleSentDate)))
        out.append(("Last 7 days", state.drives.filter { $0.start > now.addingTimeInterval(-7 * 86400) }))
        out.append(("Last 30 days", state.drives.filter { $0.start > now.addingTimeInterval(-30 * 86400) }))
        out.append(("All drives", state.drives))
        return out
    }

    var body: some View {
        List {
            if !state.drives.isEmpty {
                Section("Send to AI") {
                    ForEach(bundles, id: \.label) { bundle in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(bundle.label).bold()
                                Text("\(bundle.drives.count) drive\(bundle.drives.count == 1 ? "" : "s")")
                                    .font(.caption).foregroundColor(Theme.secondaryText)
                            }
                            Spacer()
                            Button {
                                shareItems = [DriveRecord.bundleText(drives: bundle.drives,
                                                                    car: state.settings.carInfo,
                                                                    label: bundle.label)]
                                pendingMarkSent = true
                            } label: {
                                Label("AI", systemImage: "square.and.arrow.up")
                                    .font(.subheadline.bold()).foregroundColor(.white)
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .glassEffect(.regular.tint(Theme.mint.opacity(0.40)).interactive(),
                                                 in: Capsule())
                            }
                            .buttonStyle(.plain)
                            Button { shareItems = [state.bundleCSVFileURL(drives: bundle.drives, label: bundle.label)] } label: {
                                Label("CSV", systemImage: "doc.text")
                                    .font(.subheadline).foregroundColor(.white)
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .glassEffect(.regular.tint(Theme.blue.opacity(0.30)).interactive(),
                                                 in: Capsule())
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(bundle.drives.isEmpty)
                        .opacity(bundle.drives.isEmpty ? 0.4 : 1)
                    }
                    if let sent = state.settings.lastBundleSentDate {
                        Text("Last sent \(sent.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption).foregroundColor(Theme.secondaryText)
                    }
                }
                .listRowBackground(Color.white.opacity(0.06))
            }
            if state.drives.isEmpty {
                Text("No drives recorded yet. Recording starts automatically when the engine runs.")
                    .foregroundColor(Theme.secondaryText)
            }
            ForEach(state.drives) { drive in
                VStack(alignment: .leading, spacing: 6) {
                    Text(drive.start, style: .date).bold()
                    Text("\(Int(drive.duration / 60)) min · \(drive.samples.count) samples" +
                         (drive.maxCoolant.map { " · max coolant \(Int($0))°F" } ?? "") +
                         (drive.codes.isEmpty ? " · no codes" : " · \(drive.codes.joined(separator: ", "))"))
                        .font(.caption).foregroundColor(Theme.secondaryText)
                    HStack(spacing: 14) {
                        Button { shareItems = [drive.summaryText(car: state.settings.carInfo)] } label: {
                            Label("Share with AI", systemImage: "square.and.arrow.up")
                                .font(.subheadline.bold())
                                .foregroundColor(.white)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .glassEffect(.regular.tint(Theme.mint.opacity(0.40)).interactive(),
                                             in: Capsule())
                        }
                        Button { shareItems = [state.csvFileURL(for: drive)] } label: {
                            Label("CSV", systemImage: "doc.text")
                                .font(.subheadline)
                                .foregroundColor(.white)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .glassEffect(.regular.tint(Theme.blue.opacity(0.30)).interactive(),
                                             in: Capsule())
                        }
                    }
                }
                .padding(.vertical, 4)
                .listRowBackground(state.pendingDriveID == drive.id
                                   ? Theme.mint.opacity(0.18) : Color.white.opacity(0.06))
                .swipeActions {
                    Button(role: .destructive) { state.deleteDrive(drive) } label: {
                        Label("Delete", systemImage: "trash")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background { GlassBackdrop() }
        .glassList()
        .navigationTitle("Drives")
        .sheet(isPresented: Binding(get: { shareItems != nil },
                                     set: { if !$0 { shareItems = nil } })) {
            if let items = shareItems {
                ActivityShareSheet(items: items) { completed in
                    if completed && pendingMarkSent { state.markBundleSent() }
                    pendingMarkSent = false
                }
            }
        }
    }
}

struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    var onComplete: ((Bool) -> Void)? = nil
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        vc.completionWithItemsHandler = { _, completed, _, _ in onComplete?(completed) }
        return vc
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - Car finder
struct CarFinderView: View {
    @EnvironmentObject var state: AppState
    @State private var rssiHistory: [Int] = []

    private var signalBars: Int {
        guard let rssi = state.finderRSSI else { return 0 }
        switch rssi {
        case (-52)...: return 5
        case (-64)...: return 4
        case (-76)...: return 3
        case (-88)...: return 2
        default: return 1
        }
    }
    private var trendText: String {
        guard rssiHistory.count >= 14 else { return "Walk a few steps…" }
        let recent = rssiHistory.suffix(5).reduce(0, +) / 5
        let earlier = rssiHistory.prefix(5).reduce(0, +) / 5
        if recent > earlier + 6 { return "Getting warmer 🔥" }
        if recent < earlier - 6 { return "Getting colder ❄️" }
        return "About the same"
    }
    private var proximityText: String {
        switch signalBars {
        case 5: return "Right here — look around"
        case 4: return "Very close"
        case 3: return "Close"
        case 2: return "In Bluetooth range"
        case 1: return "Barely in range"
        default: return "Dongle not in Bluetooth range yet — follow the arrow"
        }
    }

    var body: some View {
        List {
            Section("Find my car") {
                VStack(spacing: 14) {
                    if let bearing = state.bearingToParked {
                        Image(systemName: "location.north.fill")
                            .font(.system(size: 72))
                            .foregroundColor(Theme.mint)
                            .rotationEffect(.degrees(bearing - state.heading))
                            .animation(.easeInOut(duration: 0.3), value: state.heading)
                        Text(state.parkedDistanceText ?? "")
                            .font(.title2.bold()).foregroundColor(.white)
                        Text("Arrow points at your parked spot")
                            .font(.footnote).foregroundColor(Theme.secondaryText)
                    } else {
                        Text("No parked spot saved yet. It saves automatically when a drive ends.")
                            .foregroundColor(Theme.secondaryText)
                            .multilineTextAlignment(.center)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .listRowBackground(Color.white.opacity(0.06))

            Section("Bluetooth signal") {
                HStack(spacing: 4) {
                    ForEach(1...5, id: \.self) { bar in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(bar <= signalBars ? Theme.mint : Color.white.opacity(0.15))
                            .frame(width: 14, height: CGFloat(8 + bar * 5))
                    }
                    Spacer()
                    if let rssi = state.finderRSSI {
                        Text("\(rssi) dBm").font(.headline.bold()).foregroundColor(.white)
                    }
                }
                Text(proximityText).foregroundColor(.white)
                    .contentTransition(.identity)
                if state.finderRSSI != nil {
                    Text(trendText).foregroundColor(Theme.secondaryText)
                        .contentTransition(.identity)
                }
            }
            .listRowBackground(Color.white.opacity(0.06))

            Section("Parked spot") {
                if let date = state.settings.parkedDate {
                    LabeledContent("Saved", value: date.formatted(date: .abbreviated, time: .shortened))
                    if let parked = state.parkedLocation {
                        Link(destination: URL(string:
                            "https://maps.apple.com/?q=\(parked.coordinate.latitude),\(parked.coordinate.longitude)")!) {
                            Label("Open in Maps", systemImage: "map.fill")
                        }
                    }
                }
                Button("Save current spot") {
                    state.requestLocation()
                    state.saveParkedSpot()
                }
            }
            .listRowBackground(Color.white.opacity(0.06))
        }
        .glassList()
        .navigationTitle("Car Finder")
        .transaction { $0.animation = nil }
        .onAppear { state.startCarFinder() }
        .onDisappear { state.stopCarFinder() }
        .onChange(of: state.finderRSSI) { _, rssi in
            if let rssi {
                rssiHistory.append(rssi)
                if rssiHistory.count > 20 { rssiHistory.removeFirst() }
            }
        }
    }
}

// MARK: - Battery
struct BatteryView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        List {
            Section("12V battery") {
                LabeledContent("Running voltage",
                               value: SensorCatalog.sensor("voltage").formatWithUnit(state.values["voltage"]))
                LabeledContent("Lowest seen this session",
                               value: state.minVoltageSeen.map { String(format: "%.1f V", $0) } ?? "--")
                Text("Healthy: ~12.4–12.7V resting, 13.5–14.7V running. A crank dip under ~10V means the 12V battery is getting weak — hybrids hide this until they won't start.")
                    .font(.subheadline).foregroundColor(Theme.secondaryText)
            }
            .listRowBackground(Color.white.opacity(0.06))
        }
        .glassList()
        .navigationTitle("Battery Check")
    }
}

// MARK: - Maintenance
struct MaintenanceView: View {
    @EnvironmentObject var state: AppState
    @State private var showAdd = false
    @State private var title = ""
    @State private var dueMileage = ""
    @State private var dueDate = ""

    var body: some View {
        List {
            if state.settings.maintenance.isEmpty {
                Text("No reminders. Add oil changes, registration, tires…")
                    .foregroundColor(Theme.secondaryText)
            }
            ForEach(state.settings.maintenance) { item in
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title).bold()
                    if !item.dueMileage.isEmpty {
                        Text("Due at \(item.dueMileage) mi").font(.caption)
                            .foregroundColor(Theme.secondaryText)
                    }
                    if !item.dueDate.isEmpty {
                        Text("Due \(item.dueDate)").font(.caption)
                            .foregroundColor(Theme.secondaryText)
                    }
                }
                .swipeActions {
                    Button(role: .destructive) {
                        state.settings.maintenance.removeAll { $0.id == item.id }
                    } label: { Label("Delete", systemImage: "trash") }
                }
            }
            Button {
                title = ""; dueMileage = ""; dueDate = ""
                showAdd = true
            } label: {
                Label("Add reminder", systemImage: "plus.circle.fill")
            }
        }
        .glassList()
        .navigationTitle("Maintenance")
        .alert("New reminder", isPresented: $showAdd) {
            TextField("Title (e.g. Oil change)", text: $title)
            TextField("Due mileage", text: $dueMileage)
                .keyboardType(.numberPad)
            TextField("Due date (e.g. Mar 2027)", text: $dueDate)
            Button("Cancel", role: .cancel) {}
            Button("Add") {
                let t = title.trimmingCharacters(in: .whitespaces)
                guard !t.isEmpty else { return }
                state.settings.maintenance.append(
                    MaintenanceItem(title: t, dueMileage: dueMileage, dueDate: dueDate))
            }
        }
    }
}

// MARK: - Car info
struct CarInfoView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        Form {
            Section("Vehicle") {
                TextField("Year", text: binding(\.year))
                TextField("Make", text: binding(\.make))
                TextField("Model", text: binding(\.model))
                TextField("Engine", text: binding(\.engine))
            }
            .listRowBackground(Color.white.opacity(0.06))
            Section("VIN") {
                TextField("VIN", text: binding(\.vin))
                    .font(.system(.body, design: .monospaced))
                    .autocorrectionDisabled()
                Button {
                    Task { await state.readVIN() }
                } label: {
                    Label("Read VIN from car", systemImage: "barcode.viewfinder")
                }
                Toggle("Include VIN when sharing drives", isOn: Binding(
                    get: { state.settings.carInfo.includeVinInShare },
                    set: { state.settings.carInfo.includeVinInShare = $0 }))
                Text("Off by default — an AI only gets year/make/model unless you flip this on.")
                    .font(.caption).foregroundColor(Theme.secondaryText)
            }
            .listRowBackground(Color.white.opacity(0.06))
            Section("Ownership") {
                TextField("Odometer (mi)", text: binding(\.odometer))
                    .keyboardType(.numberPad)
                TextField("Engine miles (if replaced)", text: binding(\.engineMiles))
                    .keyboardType(.numberPad)
                TextField("Registration expires", text: binding(\.registrationExpiry))
            }
            .listRowBackground(Color.white.opacity(0.06))
        }
        .glassList()
        .navigationTitle("Car Info")
    }
    private func binding(_ keyPath: WritableKeyPath<CarInfo, String>) -> Binding<String> {
        Binding(get: { state.settings.carInfo[keyPath: keyPath] },
                set: { state.settings.carInfo[keyPath: keyPath] = $0 })
    }
}

// MARK: - Alert thresholds
struct ThresholdsView: View {
    @EnvironmentObject var state: AppState
    var body: some View {
        List {
            Section {
                Text("Amber = warning. Pink = critical + buzz + Live Activity takeover. Same alert won't re-buzz for 10 minutes.")
                    .font(.subheadline).foregroundColor(Theme.secondaryText)
            }
            .listRowBackground(Color.white.opacity(0.06))
            ForEach(state.settings.alertRules) { rule in
                ruleEditor(rule)
            }
            Section("Test sounds") {
                Button("Test 225°F chime") { state.testChime() }
                Button("Test 230°F alarm") { state.testAlarm() }
            }
            .listRowBackground(Color.white.opacity(0.06))
            Section {
                Button("Reset to Accord defaults") {
                    state.settings.alertRules = AlertRule.defaults
                }
            }
            .listRowBackground(Color.white.opacity(0.06))
        }
        .glassList()
        .navigationTitle("Alert Thresholds")
    }

    private func ruleEditor(_ rule: AlertRule) -> some View {
        let sensor = SensorCatalog.sensor(rule.sensorId)
        let step: Double = sensor.id == "voltage" ? 0.1 : (sensor.id == "coolant" ? 5 : 1)
        return Section {
            Toggle(isOn: binding(rule.sensorId, \.enabled)) {
                HStack {
                    Image(systemName: sensor.icon).foregroundColor(Theme.blue)
                    Text(sensor.name)
                    Spacer()
                    Text(sensor.formatWithUnit(state.values[sensor.id]))
                        .foregroundColor(Theme.secondaryText)
                }
            }
            if rule.warnHigh != nil {
                stepperRow("Warn above", rule: rule, keyPath: \.warnHigh, step: step, unit: sensor.unit)
            }
            if rule.critHigh != nil {
                stepperRow("Critical above", rule: rule, keyPath: \.critHigh, step: step, unit: sensor.unit)
            }
            if rule.warnLow != nil {
                stepperRow("Warn below", rule: rule, keyPath: \.warnLow, step: step, unit: sensor.unit)
            }
            if rule.critLow != nil {
                stepperRow("Critical below", rule: rule, keyPath: \.critLow, step: step, unit: sensor.unit)
            }
        }
        .listRowBackground(Color.white.opacity(0.06))
    }

    private func stepperRow(_ label: String, rule: AlertRule,
                            keyPath: WritableKeyPath<AlertRule, Double?>,
                            step: Double, unit: String) -> some View {
        Stepper(value: Binding(
            get: { rule[keyPath: keyPath] ?? 0 },
            set: { newValue in
                if let idx = state.settings.alertRules.firstIndex(where: { $0.sensorId == rule.sensorId }) {
                    state.settings.alertRules[idx][keyPath: keyPath] = newValue
                }
            }), step: step) {
            HStack {
                Text(label)
                Spacer()
                Text(String(format: step < 1 ? "%.1f" : "%.0f", rule[keyPath: keyPath] ?? 0) + " " + unit)
                    .foregroundColor(Theme.secondaryText)
            }
        }
    }

    private func binding(_ sensorId: String, _ keyPath: WritableKeyPath<AlertRule, Bool>) -> Binding<Bool> {
        Binding(get: {
            state.settings.alertRules.first(where: { $0.sensorId == sensorId })?[keyPath: keyPath] ?? false
        }, set: { newValue in
            if let idx = state.settings.alertRules.firstIndex(where: { $0.sensorId == sensorId }) {
                state.settings.alertRules[idx][keyPath: keyPath] = newValue
            }
        })
    }
}


// MARK: - Bluetooth scan popup
struct BluetoothScanSheet: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) var dismiss

    private func isLikelyOBD(_ name: String) -> Bool {
        let n = name.lowercased()
        return ["obd", "zus", "elm", "vgate", "vlink", "carista",
                "obdlink", "veepeak", "ios-vlink", "konnwei", "autophix"]
            .contains { n.contains($0) }
    }

    private var sortedDevices: [DiscoveredPeripheral] {
        state.discovered.sorted {
            let a = isLikelyOBD($0.name), b = isLikelyOBD($1.name)
            if a != b { return a }
            return $0.rssi > $1.rssi
        }
    }

    private func signalIcon(_ rssi: Int) -> String {
        rssi >= -60 ? "wifi" : rssi >= -75 ? "wifi" : "wifi.exclamationmark"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Connection") {
                    HStack(spacing: 10) {
                        Circle()
                            .fill(state.isLive ? Theme.mint : Theme.amber)
                            .frame(width: 9, height: 9)
                        Text(state.settings.demoMode ? "Demo mode" :
                             state.connected ? "Connected\(state.deviceName.isEmpty ? "" : " · \(state.deviceName)")" :
                             state.connectionLabel)
                            .foregroundColor(.white)
                        Spacer()
                        if state.connected {
                            Button("Disconnect", role: .destructive) {
                                state.disconnect()
                            }
                        }
                    }
                }
                .listRowBackground(Color.white.opacity(0.06))
                Section {
                    if state.scanning {
                        HStack(spacing: 10) {
                            ProgressView()
                            Text("Scanning for Bluetooth devices…")
                                .foregroundColor(Theme.secondaryText)
                        }
                    }
                    if sortedDevices.isEmpty && !state.scanning {
                        Text("Nothing found. Make sure the dongle is plugged in and the car is on, then rescan.")
                            .foregroundColor(Theme.secondaryText)
                    }
                    ForEach(sortedDevices) { device in
                        Button {
                            state.connect(device.id)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "dot.radiowaves.left.and.right")
                                    .foregroundColor(isLikelyOBD(device.name) ? Theme.mint : Theme.blue)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name).foregroundColor(.white)
                                        .lineLimit(1)
                                    if isLikelyOBD(device.name) {
                                        Text("Likely OBD2 dongle")
                                            .font(.caption.bold())
                                            .foregroundColor(Theme.mint)
                                    }
                                }
                                Spacer()
                                Image(systemName: signalIcon(device.rssi))
                                    .font(.caption)
                                    .foregroundColor(Theme.secondaryText)
                                Text("\(device.rssi) dBm").font(.caption)
                                    .foregroundColor(Theme.secondaryText)
                            }
                            .contentShape(Rectangle())
                        }
                    }
                } footer: {
                    Text("Close the ZUS / Car Scanner app first — only one app can hold the dongle. Likely OBD2 devices are listed first.")
                }
                .listRowBackground(Color.white.opacity(0.06))
            }
            .glassList()
            .navigationTitle("OBD2 Dongle")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        state.scanForDongles()
                    } label: {
                        Label("Rescan", systemImage: "arrow.clockwise")
                    }
                    .disabled(state.scanning)
                }
            }
            .onChange(of: state.connected) { _, connected in
                if connected { dismiss() }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Glass list styling
extension View {
    /// Translucent rows over the glow backdrop so lists read as glass
    /// without a glassEffect on every row.
    func glassList() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background { GlassBackdrop() }
    }
}
