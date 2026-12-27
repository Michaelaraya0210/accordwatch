import SwiftUI

struct SensorsView: View {
    @EnvironmentObject var state: AppState
    @State private var showEditor = false
    @State private var showSaveAlert = false
    @State private var newGroupName = ""

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                VStack(spacing: 12) {
                    chips
                    grid(height: gridHeight(in: geo.size.height))
                    buttons
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
                .frame(width: geo.size.width, height: geo.size.height)
            }
            .background { GlassBackdrop() }
            .navigationTitle("Sensors")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showEditor) { SensorEditorView() }
            .alert("Save group", isPresented: $showSaveAlert) {
                TextField("Group name", text: $newGroupName)
                Button("Cancel", role: .cancel) {}
                Button("Save") {
                    let name = newGroupName.trimmingCharacters(in: .whitespaces)
                    guard !name.isEmpty else { return }
                    let group = SensorGroup(id: "custom-" + UUID().uuidString,
                                            name: name,
                                            sensorIds: state.gridSensorIds,
                                            isCustom: true)
                    state.settings.customGroups.append(group)
                    state.settings.selectedGroupId = group.id
                }
            } message: {
                Text("Saves the current 6 sensors as a group.")
            }
        }
    }

    // Chips (~38) + buttons (~44) + spacing/padding (~44) reserved; grid takes the rest.
    private func gridHeight(in total: CGFloat) -> CGFloat {
        max(240, total - 140)
    }

    private func grid(height: CGFloat) -> some View {
        let ids = state.gridSensorIds
        let rows = max(1, Int(ceil(Double(ids.count) / 2.0)))
        let spacing: CGFloat = 10
        let tileHeight = (height - spacing * CGFloat(rows - 1)) / CGFloat(rows)
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: spacing),
                                   GridItem(.flexible(), spacing: spacing)],
                         spacing: spacing) {
            ForEach(ids, id: \.self) { id in
                BigSensorTile(sensor: SensorCatalog.sensor(id))
                    .frame(height: tileHeight)
            }
        }
        .frame(height: height)
    }

    private var buttons: some View {
        HStack(spacing: 12) {
            Button {
                showEditor = true
            } label: {
                Label("Edit sensors", systemImage: "slider.horizontal.3")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            Button {
                newGroupName = ""
                showSaveAlert = true
            } label: {
                Label("Save group", systemImage: "plus.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .disabled(state.gridSensorIds.count != 6)
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(state.allGroups) { group in
                    Button {
                        state.settings.selectedGroupId = group.id
                    } label: {
                        Text(group.name)
                            .font(.subheadline.bold())
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .foregroundColor(.white)
                            .glassEffect(state.settings.selectedGroupId == group.id
                                         ? .regular.tint(Theme.mint.opacity(0.55)).interactive()
                                         : .regular.tint(Theme.blue.opacity(0.18)).interactive(),
                                         in: Capsule())
                    }
                    .contextMenu {
                        if group.isCustom {
                            Button(role: .destructive) {
                                state.settings.customGroups.removeAll { $0.id == group.id }
                                if state.settings.selectedGroupId == group.id {
                                    state.settings.selectedGroupId = "accordWatch"
                                }
                            } label: {
                                Label("Delete group", systemImage: "trash")
                            }
                        }
                    }
                }
                Button {
                    state.settings.selectedGroupId = "custom"
                } label: {
                    Text("My 6")
                        .font(.subheadline.bold())
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .foregroundColor(.white)
                        .glassEffect(state.settings.selectedGroupId == "custom"
                                     ? .regular.tint(Theme.blue.opacity(0.55)).interactive()
                                     : .regular.tint(Theme.blue.opacity(0.18)).interactive(),
                                     in: Capsule())
                }
            }
        }
    }
}


struct BigSensorTile: View {
    @EnvironmentObject var state: AppState
    let sensor: Sensor
    var body: some View {
        let level = state.level(for: sensor.id)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: sensor.icon)
                    .font(.title3)
                    .foregroundColor(sensor.accent)
                Text(sensor.shortName.uppercased())
                    .font(.subheadline.bold())
                    .foregroundColor(sensor.accent)
                    .lineLimit(1)
                Spacer()
                if level != .normal {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(level.color)
                        .font(.title3)
                }
            }
            Spacer(minLength: 0)
            Text(sensor.formatWithUnit(state.values[sensor.id]))
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .minimumScaleFactor(0.45)
                .lineLimit(1)
                .foregroundColor(level == .normal ? .white : level.color)
        }
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .card()
    }
}

struct SensorEditorView: View {
    @EnvironmentObject var state: AppState
    @Environment(\.dismiss) var dismiss
    @State private var picked: [String] = []

    var body: some View {
        NavigationStack {
            List {
                Section("Pick 6 sensors (\(picked.count)/6)") {
                    ForEach(SensorCatalog.all) { sensor in
                        Button {
                            toggle(sensor.id)
                        } label: {
                            HStack {
                                Image(systemName: sensor.icon).foregroundColor(sensor.accent)
                                VStack(alignment: .leading) {
                                    Text(sensor.name).foregroundColor(.white)
                                    Text(sensor.formatWithUnit(state.values[sensor.id]))
                                        .font(.caption).foregroundColor(Theme.secondaryText)
                                }
                                Spacer()
                                if let idx = picked.firstIndex(of: sensor.id) {
                                    Text("\(idx + 1)")
                                        .font(.caption.bold())
                                        .frame(width: 24, height: 24)
                                        .background(Theme.mint).foregroundColor(.black)
                                        .clipShape(Circle())
                                }
                            }
                        }
                    }
                }
                .listRowBackground(Color.white.opacity(0.06))
            }
            .scrollContentBackground(.hidden)
            .background { GlassBackdrop() }
            .navigationTitle("Edit Sensors")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Use these 6") {
                        state.settings.customSelection = picked
                        state.settings.selectedGroupId = "custom"
                        dismiss()
                    }
                    .disabled(picked.count != 6)
                }
            }
            .onAppear { picked = state.gridSensorIds }
        }
    }

    private func toggle(_ id: String) {
        if let idx = picked.firstIndex(of: id) {
            picked.remove(at: idx)
        } else if picked.count < 6 {
            picked.append(id)
        }
    }
}
