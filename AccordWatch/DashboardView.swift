import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var state: AppState
    @State private var showPinPicker = false
    @State private var showConnectSheet = false
    @State private var alertFlash = false
    @State private var shareItems: [Any]? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                headerRow
                Group {
                    switch state.settings.dashboardStyle {
                    case .guardian: guardianPage
                    case .cluster: clusterPage
                    case .graph: graphPage
                    case .minimal: minimalPage
                    }
                }
                .animation(.easeInOut(duration: 0.25),
                           value: state.settings.dashboardStyle)
            }
            .background { GlassBackdrop() }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showPinPicker) { PinPickerView() }
            .sheet(isPresented: $showConnectSheet) { BluetoothScanSheet() }
            .sheet(isPresented: Binding(get: { shareItems != nil },
                                         set: { if !$0 { shareItems = nil } })) {
                if let items = shareItems { ActivityShareSheet(items: items) }
            }
        }
    }

    // MARK: Compact header
    private var statusText: String {
        state.settings.demoMode ? "Demo mode" :
        state.connected ? (state.deviceName.isEmpty ? "Connected" : state.deviceName) :
        state.connectionLabel
    }

    private var headerRow: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("2018 Honda Accord Hybrid EX")
                    .font(.headline)
                    .foregroundColor(.white)
                if state.isRecording {
                    HStack(spacing: 5) {
                        Circle().fill(Theme.pink).frame(width: 7, height: 7)
                        Text("Recording")
                            .font(.caption.bold()).foregroundColor(Theme.pink)
                    }
                }
            }
            Spacer()
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        if !state.connected && !state.settings.demoMode {
                            state.scanForDongles()
                        }
                        showConnectSheet = true
                    } label: {
                        Image(systemName: state.connected ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                            .font(.subheadline.bold())
                            .foregroundColor(state.connected ? Theme.mint : Theme.amber)
                            .frame(width: 36, height: 36)
                            .glassEffect(.regular.tint((state.connected ? Theme.mint : Theme.amber).opacity(0.30)).interactive(),
                                         in: Circle())
                    }
                    .accessibilityLabel(state.connected ? "Connected — view connection" : "Connect OBD2 dongle")
                    styleMenu
                    if let drive = state.drives.first {
                        Button { shareItems = [drive.summaryText(car: state.settings.carInfo)] } label: {
                            Image(systemName: "square.and.arrow.up")
                                .font(.subheadline.bold())
                                .foregroundColor(Theme.mint)
                                .frame(width: 36, height: 36)
                                .glassEffect(.regular.tint(Theme.mint.opacity(0.30)).interactive(),
                                             in: Circle())
                        }
                        .accessibilityLabel("Share last drive with AI")
                    }
                }
            }
        }
        .padding(.horizontal)
        .padding(.top, 6)
        .padding(.bottom, 12)
    }

    private var styleMenu: some View {
        Menu {
            ForEach(DashboardStyle.allCases) { style in
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        state.settings.dashboardStyle = style
                    }
                } label: {
                    if style == state.settings.dashboardStyle {
                        Label(style.title, systemImage: "checkmark")
                    } else {
                        Label(style.title, systemImage: style.icon)
                    }
                }
            }
        } label: {
            Image(systemName: "rectangle.3.group")
                .font(.subheadline.bold())
                .foregroundColor(Theme.mint)
                .frame(width: 36, height: 36)
                .glassEffect(.regular.tint(Theme.mint.opacity(0.30)).interactive(),
                             in: Circle())
        }
        .accessibilityLabel("Dashboard style")
    }

    // MARK: Shared pieces

    /// Alerts live inside the trouble-code bar instead of a banner at the
    /// top, so nothing on the dashboard shifts around when one fires.
    /// Warning flashes yellow, critical flashes red.
    private var alertColor: Color {
        switch state.bannerLevel {
        case .critical: return Color(red: 1.0, green: 0.32, blue: 0.32)
        case .warning: return Color(red: 1.0, green: 0.78, blue: 0.20)
        case .normal: return Theme.mint
        }
    }

    private var codesSummary: String {
        var parts: [String] = []
        if state.codes.isEmpty {
            parts.append("No stored codes")
        } else {
            parts.append("\(state.codes.count) code\(state.codes.count == 1 ? "" : "s"): \(state.codes.joined(separator: " · "))")
        }
        if !state.pendingCodes.isEmpty {
            parts.append("\(state.pendingCodes.joined(separator: " · ")) pending")
        }
        return parts.joined(separator: "  ·  ")
    }

    private var codesRow: some View {
        let alerting = state.bannerText != nil && state.bannerLevel != .normal
        return Button {
            if state.coolantAlarmActive { state.snoozeCoolantAlarm() }
            else { state.selectedTab = 2 }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: alerting ? "exclamationmark.triangle.fill" :
                      state.codes.isEmpty ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .foregroundColor(alerting ? alertColor :
                                     state.codes.isEmpty ? Theme.mint : Theme.amber)
                    .opacity(alerting && alertFlash ? 0.25 : 1.0)
                VStack(alignment: .leading, spacing: 2) {
                    Text(codesSummary)
                        .font(.headline.bold()).foregroundColor(.white)
                        .lineLimit(1).minimumScaleFactor(0.75)
                    if let banner = state.bannerText {
                        Text(banner)
                            .font(.footnote.bold())
                            .foregroundColor(alertColor)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
                Spacer()
                if state.coolantAlarmActive {
                    VStack(spacing: 2) {
                        Image(systemName: "bell.slash.fill").foregroundColor(alertColor)
                        Text("Snooze").font(.caption2.bold()).foregroundColor(alertColor)
                    }
                } else {
                    Image(systemName: "chevron.right").foregroundColor(Theme.secondaryText)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(alertColor.opacity(alerting ? (alertFlash ? 0.95 : 0.25) : 0),
                                  lineWidth: 2)
            }
            .background {
                RoundedRectangle(cornerRadius: 20)
                    .fill(alertColor.opacity(alerting ? (alertFlash ? 0.22 : 0.05) : 0))
            }
        }
        .buttonStyle(.plain)
        .onAppear { updateFlash() }
        .onChange(of: state.bannerLevel) { _, _ in updateFlash() }
        .onChange(of: state.bannerText) { _, _ in updateFlash() }
    }

    private func updateFlash() {
        if state.bannerText != nil && state.bannerLevel != .normal {
            alertFlash = false
            withAnimation(.easeInOut(duration: state.bannerLevel == .critical ? 0.45 : 0.8)
                .repeatForever(autoreverses: true)) {
                alertFlash = true
            }
        } else {
            withAnimation(.easeOut(duration: 0.2)) { alertFlash = false }
        }
    }

    @ViewBuilder
    private var shareHint: some View {
        if state.drives.isEmpty {
            Text(state.isLive ? "Recording starts automatically when the engine runs."
                              : "Connect ZUS in Tools, or try Demo Mode")
                .font(.subheadline).foregroundColor(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.vertical, 6)
        }
    }

    private func statusPill(level: AlertLevel) -> some View {
        Text(level == .normal ? "Normal" : level == .warning ? "Warning" : "Critical")
            .font(.caption.bold())
            .foregroundColor(level.color)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .glassEffect(.regular.tint(level.color.opacity(0.38)), in: Capsule())
    }

    private func secondaryTiles(_ ids: [String]) -> some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(ids, id: \.self) { id in
                SensorTile(sensor: SensorCatalog.sensor(id))
            }
        }
    }

    // MARK: 1. Guardian — arc gauge hero
    private var guardianPage: some View {
        ScrollView {
            VStack(spacing: 14) {
                guardianHero
                secondaryTiles(["ltft", "o2s2", "catTemp", "voltage"])
                codesRow
                shareHint
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
    }

    private var guardianHero: some View {
        let hero = state.pinnedSensor
        let level = state.level(for: hero.id)
        let fraction = hero.fraction(of: state.values[hero.id])
        return VStack(spacing: 8) {
            HStack {
                Image(systemName: "pin.fill").foregroundColor(Theme.mint).font(.caption)
                Text("PINNED · \(hero.shortName.uppercased())")
                    .font(.caption2).foregroundColor(Theme.secondaryText)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                Text("Long-press to change").font(.caption2).foregroundColor(Theme.secondaryText)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            ZStack {
                // Track
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(Color.white.opacity(0.10),
                            style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(135))
                // Value arc
                Circle()
                    .trim(from: 0, to: 0.75 * fraction)
                    .stroke(
                        AngularGradient(colors: [Theme.mint, Theme.blue],
                                        center: .center,
                                        startAngle: .degrees(135),
                                        endAngle: .degrees(405)),
                        style: StrokeStyle(lineWidth: 16, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .shadow(color: Theme.mint.opacity(0.55), radius: 10)
                    .animation(.easeOut(duration: 0.4), value: fraction)
                // Alert tick mark on the arc at the warn threshold
                if let rule = state.settings.alertRules.first(where: { $0.sensorId == hero.id }),
                   rule.enabled, let warn = rule.warnHigh {
                    GeometryReader { geo in
                        let r = min(geo.size.width, geo.size.height) / 2
                        let ang = (135.0 + 270.0 * hero.fraction(of: warn)) * Double.pi / 180.0
                        ZStack {
                            Capsule()
                                .fill(Theme.amber)
                                .frame(width: 4, height: 24)
                                .rotationEffect(.radians(ang + Double.pi / 2))
                                .offset(x: CGFloat(cos(ang)) * r, y: CGFloat(sin(ang)) * r)
                            Text(hero.format(warn))
                                .font(.caption2.bold())
                                .foregroundColor(Theme.amber)
                                .offset(x: CGFloat(cos(ang)) * (r - 26), y: CGFloat(sin(ang)) * (r - 26))
                        }
                        .frame(width: geo.size.width, height: geo.size.height)
                    }
                }
                VStack(spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(hero.format(state.values[hero.id]))
                            .font(.system(size: 54, weight: .heavy, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundColor(level == .normal ? .white : level.color)
                        Text(hero.unit).font(.title3).foregroundColor(Theme.secondaryText)
                    }
                    statusPill(level: level)
                }
            }
            .frame(height: 204)
            .padding(.horizontal, 38)
            HStack {
                Text(hero.format(hero.displayRange.lowerBound))
                Spacer()
                Text(hero.format(hero.displayRange.upperBound))
            }
            .font(.caption).foregroundColor(Theme.secondaryText)
            .lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .glassEffect(.regular.tint(Theme.blue.opacity(0.16)), in: RoundedRectangle(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.40),
                                                      Color.white.opacity(0.05),
                                                      Theme.mint.opacity(0.30)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing),
                              lineWidth: 1)
        }
        .onLongPressGesture { showPinPicker = true }
    }

    // MARK: 2. Cluster — RPM + speed dials
    private var clusterPage: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack(spacing: 12) {
                    dial(sensor: SensorCatalog.sensor("rpm"),
                         display: rpmDisplay, unit: "x1000 rpm",
                         maxLabel: "7")
                    dial(sensor: SensorCatalog.sensor("speed"),
                         display: SensorCatalog.sensor("speed").format(state.values["speed"]),
                         unit: "mph", maxLabel: "140")
                }
                barRow(sensor: SensorCatalog.sensor("coolant"))
                barRow(sensor: SensorCatalog.sensor("fuelLevel"))
                HStack(spacing: 10) {
                    SensorTile(sensor: SensorCatalog.sensor("voltage"))
                    SensorTile(sensor: SensorCatalog.sensor("load"))
                    SensorTile(sensor: SensorCatalog.sensor("intakeTemp"))
                }
                codesRow
                shareHint
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
    }

    private var rpmDisplay: String {
        guard let rpm = state.values["rpm"] else { return "--" }
        return String(format: "%.1f", rpm / 1000)
    }

    private func dial(sensor: Sensor, display: String, unit: String, maxLabel: String) -> some View {
        let fraction = sensor.fraction(of: state.values[sensor.id])
        return VStack(spacing: 4) {
            ZStack {
                Circle()
                    .trim(from: 0, to: 0.75)
                    .stroke(Color.white.opacity(0.10),
                            style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(135))
                Circle()
                    .trim(from: 0, to: 0.75 * fraction)
                    .stroke(
                        AngularGradient(colors: [Theme.blue, Theme.mint],
                                        center: .center,
                                        startAngle: .degrees(135),
                                        endAngle: .degrees(405)),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(135))
                    .shadow(color: Theme.blue.opacity(0.5), radius: 8)
                    .animation(.easeOut(duration: 0.35), value: fraction)
                // Needle
                Capsule()
                    .fill(Color.white)
                    .frame(width: 3, height: 36)
                    .offset(y: -36)
                    .rotationEffect(.degrees(-135 + 270 * fraction))
                    .animation(.easeOut(duration: 0.35), value: fraction)
                VStack(spacing: 0) {
                    Text(display)
                        .font(.system(size: 36, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                    Text(unit).font(.caption2).foregroundColor(Theme.secondaryText)
                }
                .offset(y: 22)
            }
            .frame(height: 158)
            HStack {
                Text("0")
                Spacer()
                Text(sensor.shortName.uppercased())
                Spacer()
                Text(maxLabel)
            }
            .font(.caption2).foregroundColor(Theme.secondaryText)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .card()
    }

    private func barRow(sensor: Sensor) -> some View {
        let level = state.level(for: sensor.id)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: sensor.icon).foregroundColor(Theme.blue)
                Text(sensor.shortName.uppercased())
                    .font(.caption).foregroundColor(Theme.secondaryText)
                Spacer()
                Text(sensor.formatWithUnit(state.values[sensor.id]))
                    .font(.headline)
                    .foregroundColor(level == .normal ? Theme.mint : level.color)
            }
            ProgressView(value: sensor.fraction(of: state.values[sensor.id]))
                .tint(level == .normal ? Theme.mint : level.color)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: 3. Graph — pinned sensor trend
    private var graphPage: some View {
        ScrollView {
            VStack(spacing: 14) {
                graphCard
                secondaryTiles(["load", "intakeTemp", "speed", "rpm"])
                codesRow
                shareHint
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
    }

    private var graphCard: some View {
        let hero = state.pinnedSensor
        let level = state.level(for: hero.id)
        let points = state.pinnedHistory
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(hero.shortName.uppercased())
                    .font(.caption).foregroundColor(Theme.secondaryText)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                Text("Long-press to change").font(.caption2).foregroundColor(Theme.secondaryText)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(hero.format(state.values[hero.id]))
                    .font(.system(size: 54, weight: .heavy, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .foregroundColor(level == .normal ? .white : level.color)
                Text(hero.unit).font(.title3).foregroundColor(Theme.secondaryText)
                Spacer()
                statusPill(level: level)
            }
            if points.count >= 2 {
                TrendChart(points: points)
                    .frame(height: 185)
                HStack {
                    statBlock("AVG", hero.format(points.reduce(0, +) / Double(points.count)))
                    Spacer()
                    statBlock("MIN", hero.format(points.min()))
                    Spacer()
                    statBlock("MAX", hero.format(points.max()))
                }
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.title).foregroundColor(Theme.secondaryText)
                    Text(state.isLive ? "Collecting data — the line builds as you drive."
                                      : "Connect the ZUS or turn on Demo Mode and the trend will draw here.")
                        .font(.subheadline).foregroundColor(Theme.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 185)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(Theme.blue.opacity(0.22)), in: RoundedRectangle(cornerRadius: 24))
        .overlay {
            RoundedRectangle(cornerRadius: 24)
                .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.40),
                                                      Color.white.opacity(0.05),
                                                      Theme.blue.opacity(0.30)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing),
                              lineWidth: 1)
        }
        .onLongPressGesture { showPinPicker = true }
    }

    private func statBlock(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(label).font(.caption2).foregroundColor(Theme.secondaryText)
            Text(value).font(.headline).foregroundColor(.white)
        }
    }

    // MARK: 4. Minimal — one giant number
    private var minimalPage: some View {
        let hero = state.pinnedSensor
        let level = state.level(for: hero.id)
        return VStack(spacing: 14) {
            Spacer()
            VStack(spacing: 14) {
            Image(systemName: hero.icon)
                .font(.title3).foregroundColor(Theme.mint)
            Text(hero.shortName.uppercased())
                .font(.caption).tracking(2).foregroundColor(Theme.secondaryText)
                .lineLimit(1).minimumScaleFactor(0.8)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(hero.format(state.values[hero.id]))
                    .font(.system(size: 100, weight: .thin, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.45)
                    .foregroundColor(level == .normal ? .white : level.color)
                Text(hero.unit).font(.title).foregroundColor(Theme.secondaryText)
            }
            statusPill(level: level)
            }
            .padding(.horizontal, 36)
            .padding(.vertical, 30)
            .glassEffect(.regular.tint(Theme.blue.opacity(0.16)),
                         in: RoundedRectangle(cornerRadius: 36))
            .overlay {
                RoundedRectangle(cornerRadius: 36)
                    .strokeBorder(LinearGradient(colors: [Color.white.opacity(0.40),
                                                          Color.white.opacity(0.05),
                                                          Theme.mint.opacity(0.30)],
                                                 startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: 1)
            }
            Spacer()
            codesRow
                .padding(.horizontal)
            Text(minimalStatusLine)
                .font(.caption).foregroundColor(Theme.secondaryText)
                .lineLimit(1).minimumScaleFactor(0.75)
                .padding(.horizontal)
                .padding(.bottom, 10)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Rectangle())
        .onLongPressGesture { showPinPicker = true }
    }

    private var minimalStatusLine: String {
        var parts: [String] = []
        parts.append(state.settings.demoMode ? "Demo mode" :
                     state.connected ? "Connected" : state.connectionLabel)
        if state.isRecording { parts.append("Recording") }
        if !state.codes.isEmpty { parts.append(state.codes.joined(separator: " · ")) }
        return parts.joined(separator: "  ·  ")
    }
}

// MARK: - Trend chart (custom Path, no Charts dependency)
struct TrendChart: View {
    let points: [Double]

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let lo = points.min() ?? 0
            let hi = points.max() ?? 1
            let span = max(hi - lo, 0.001)
            let pad = span * 0.15
            let minV = lo - pad
            let maxV = hi + pad
            let stepX = points.count > 1 ? w / CGFloat(points.count - 1) : w

            let line = Path { path in
                for (i, v) in points.enumerated() {
                    let x = CGFloat(i) * stepX
                    let y = h - CGFloat((v - minV) / (maxV - minV)) * h
                    if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                    else { path.addLine(to: CGPoint(x: x, y: y)) }
                }
            }
            let area = Path { path in
                path.addPath(line)
                path.addLine(to: CGPoint(x: w, y: h))
                path.addLine(to: CGPoint(x: 0, y: h))
                path.closeSubpath()
            }

            ZStack {
                area.fill(LinearGradient(colors: [Theme.mint.opacity(0.35),
                                                  Theme.blue.opacity(0.05)],
                                         startPoint: .top, endPoint: .bottom))
                line.stroke(LinearGradient(colors: [Theme.mint, Theme.blue],
                                           startPoint: .leading, endPoint: .trailing),
                            style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .shadow(color: Theme.mint.opacity(0.5), radius: 6)
                if let last = points.last {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 8, height: 8)
                        .shadow(color: Theme.mint, radius: 6)
                        .position(x: w - 4,
                                  y: h - CGFloat((last - minV) / (maxV - minV)) * h)
                }
            }
        }
    }
}
