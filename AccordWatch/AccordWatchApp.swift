import SwiftUI

@main
struct AccordWatchApp: App {
    @StateObject private var state = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(state)
                .preferredColorScheme(.dark)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        TabView(selection: $state.selectedTab) {
            DashboardView()
                .tabItem { Label("Dashboard", systemImage: "gauge.with.dots.needle.50percent") }
                .tag(0)
            SensorsView()
                .tabItem { Label("Sensors", systemImage: "square.grid.2x2") }
                .tag(1)
            ScannerView()
                .tabItem { Label("Diagnostic", systemImage: "waveform.path.ecg") }
                .tag(2)
            ToolsView()
                .tabItem { Label("Tools", systemImage: "wrench.and.screwdriver") }
                .tag(3)
        }
        .tint(Theme.mint)
    }
}

// MARK: - Shared bits
struct CardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .glassEffect(.regular.tint(Theme.blue.opacity(0.16)),
                         in: RoundedRectangle(cornerRadius: 20))
            .overlay {
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.35),
                                                Color.white.opacity(0.06),
                                                Theme.mint.opacity(0.22)],
                                       startPoint: .topLeading,
                                       endPoint: .bottomTrailing),
                        lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.35), radius: 10, y: 4)
    }
}

/// Deep navy backdrop (#12192B, sampled from ZUS app) with a faint
/// blue glow so the Liquid Glass cards still refract a little.
struct GlassBackdrop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.11, green: 0.14, blue: 0.20),
                                    Theme.background,
                                    Color(red: 0.06, green: 0.09, blue: 0.16)],
                           startPoint: .top, endPoint: .bottom)
            Circle()
                .fill(Theme.blue.opacity(0.16))
                .frame(width: 380, height: 380)
                .blur(radius: 90)
                .offset(x: 150, y: -320)
            Circle()
                .fill(Theme.blue.opacity(0.10))
                .frame(width: 340, height: 340)
                .blur(radius: 90)
                .offset(x: -160, y: 380)
        }
        .ignoresSafeArea()
    }
}
extension View {
    func card() -> some View { modifier(CardModifier()) }
}

struct SensorTile: View {
    @EnvironmentObject var state: AppState
    let sensor: Sensor
    var body: some View {
        let level = state.level(for: sensor.id)
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: sensor.icon).foregroundColor(sensor.accent)
                Text(sensor.shortName.uppercased())
                    .font(.caption.bold()).foregroundColor(sensor.accent)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Spacer()
                if level != .normal {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(level.color).font(.caption)
                }
            }
            Text(sensor.formatWithUnit(state.values[sensor.id]))
                .font(.title.bold())
                .lineLimit(1).minimumScaleFactor(0.6)
                .foregroundColor(level == .normal ? .white : level.color)
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 98, alignment: .leading)
        .card()
    }
}

struct PinPickerView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("Pinned hero sensor") {
                    ForEach(SensorCatalog.all) { sensor in
                        Button {
                            state.settings.pinnedSensorId = sensor.id
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: sensor.icon).foregroundColor(sensor.accent)
                                VStack(alignment: .leading) {
                                    Text(sensor.name).foregroundColor(.white)
                                    Text(sensor.formatWithUnit(state.values[sensor.id]))
                                        .font(.caption).foregroundColor(Theme.secondaryText)
                                }
                                Spacer()
                                if state.settings.pinnedSensorId == sensor.id {
                                    Image(systemName: "pin.fill").foregroundColor(Theme.mint)
                                }
                            }
                        }
                    }
                }
                .listRowBackground(Color.white.opacity(0.06))
                Section("Live Activity secondaries (pick 2)") {
                    ForEach(SensorCatalog.all) { sensor in
                        Button {
                            toggleSecondary(sensor.id)
                        } label: {
                            HStack {
                                Text(sensor.name).foregroundColor(.white)
                                Spacer()
                                if state.settings.secondaryIds.contains(sensor.id) {
                                    Image(systemName: "checkmark.circle.fill").foregroundColor(Theme.mint)
                                }
                            }
                        }
                    }
                }
                .listRowBackground(Color.white.opacity(0.06))
            }
            .scrollContentBackground(.hidden)
            .background { GlassBackdrop() }
            .navigationTitle("Pin Sensor")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
    private func toggleSecondary(_ id: String) {
        var ids = state.settings.secondaryIds
        if let idx = ids.firstIndex(of: id) {
            ids.remove(at: idx)
        } else {
            ids.append(id)
            if ids.count > 2 { ids.removeFirst(ids.count - 2) }
        }
        state.settings.secondaryIds = ids
    }
}
