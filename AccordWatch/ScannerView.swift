import SwiftUI

struct ScannerView: View {
    @EnvironmentObject var state: AppState
    @State private var confirmClear = false
    @State private var busy = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    if !state.isLive {
                        Text("Connect the ZUS in Tools, or turn on Demo Mode, to scan.")
                            .font(.subheadline).foregroundColor(Theme.secondaryText)
                            .padding(14).frame(maxWidth: .infinity).card()
                    }
                    codeSection(title: "Stored codes", codes: state.codes)
                    if !state.pendingCodes.isEmpty {
                        codeSection(title: "Pending codes", codes: state.pendingCodes)
                    }
                    if !state.freezeFrame.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("FREEZE FRAME").font(.caption2.bold()).foregroundColor(Color(red: 0.55, green: 0.85, blue: 1.0))
                            ForEach(Array(state.freezeFrame.enumerated()), id: \.offset) { pair in
                                let row = pair.element
                                HStack {
                                    Text(row.0).foregroundColor(Color(red: 0.55, green: 0.85, blue: 1.0))
                                    Spacer()
                                    Text(row.1).bold()
                                }
                                .font(.subheadline)
                            }
                        }
                        .padding(14).frame(maxWidth: .infinity, alignment: .leading).card()
                    }
                    readinessCard
                    HStack(spacing: 10) {
                        Button {
                            Task { busy = true; await state.scanCodes(); busy = false }
                        } label: {
                            Label(busy ? "Scanning…" : "Scan again", systemImage: "arrow.clockwise")
                                .frame(maxWidth: .infinity).padding(12)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(Theme.mint)
                        .disabled(busy || !state.isLive)
                        Button(role: .destructive) {
                            confirmClear = true
                        } label: {
                            Label("Clear codes", systemImage: "trash")
                                .frame(maxWidth: .infinity).padding(12)
                        }
                        .buttonStyle(.glass)
                        .disabled(busy || !state.isLive || state.codes.isEmpty)
                    }
                }
                .padding()
            }
            .background { GlassBackdrop() }
            .navigationTitle("Diagnostic")
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog("Clear all trouble codes?",
                                isPresented: $confirmClear, titleVisibility: .visible) {
                Button("Clear codes", role: .destructive) {
                    Task { busy = true; await state.clearCodes(); busy = false }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This also resets smog readiness monitors. The check-engine light will come back if the problem is still there.")
            }
        }
    }

    private func codeAccent(_ code: String) -> Color {
        switch code {
        case "P0301": return Color(red: 1.0, green: 0.42, blue: 0.42)   // red, misfire
        case "P0420": return Color(red: 1.0, green: 0.58, blue: 0.25)   // orange, cat
        case "P2647": return Color(red: 0.70, green: 0.55, blue: 1.0)   // purple, VTEC
        default:
            switch code.first {
            case "P": return Color(red: 1.0, green: 0.50, blue: 0.45)
            case "C": return Color(red: 1.0, green: 0.84, blue: 0.30)   // yellow, chassis
            case "B": return Color(red: 0.45, green: 0.75, blue: 1.0)   // blue, body
            case "U": return Color(red: 0.35, green: 0.90, blue: 0.85)  // teal, network
            default: return Theme.amber
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(state.codes.isEmpty ? "No codes." : "\(state.codes.count) code\(state.codes.count == 1 ? "" : "s").")
                .font(.largeTitle.bold()).foregroundColor(state.codes.isEmpty ? Theme.mint : Color(red: 1.0, green: 0.50, blue: 0.45))
            Text(state.pendingCodes.isEmpty ? "Nothing pending." : "\(state.pendingCodes.count) pending.")
                .foregroundColor(Theme.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func codeSection(title: String, codes: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased()).font(.caption2.bold()).foregroundColor(title.contains("Pending") ? Theme.amber : Color(red: 1.0, green: 0.50, blue: 0.45))
            if codes.isEmpty {
                Text("None").foregroundColor(Theme.mint).padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading).card()
            } else {
                ForEach(codes, id: \.self) { code in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Circle().fill(codeAccent(code)).frame(width: 9, height: 9)
                            Text(code).font(.headline).foregroundColor(codeAccent(code))
                            Spacer()
                            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(codeAccent(code))
                        }
                        Text(DTCInfo.description(for: code))
                            .font(.subheadline).foregroundColor(Theme.secondaryText)
                    }
                    .padding(14).frame(maxWidth: .infinity, alignment: .leading).card()
                }
            }
        }
    }

    private var readinessCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SMOG READINESS").font(.caption2.bold()).foregroundColor(Theme.mint)
            if let r = state.readiness {
                HStack {
                    Text("Check-engine light").foregroundColor(Theme.secondaryText)
                    Spacer()
                    Text(r.milOn ? "ON" : "Off").bold()
                        .foregroundColor(r.milOn ? Theme.amber : Theme.mint)
                }
                .font(.subheadline)
                ForEach(Array(r.monitors.enumerated()), id: \.offset) { pair in
                    let monitor = pair.element
                    HStack {
                        Image(systemName: monitor.1 ? "checkmark.circle.fill" : "clock.fill")
                            .foregroundColor(monitor.1 ? Theme.mint : Theme.amber)
                        Text(monitor.0)
                        Spacer()
                        Text(monitor.1 ? "Ready" : "Not ready").foregroundColor(Theme.secondaryText)
                    }
                    .font(.subheadline)
                }
            } else {
                Text("Scan to read readiness monitors.")
                    .font(.subheadline).foregroundColor(Theme.secondaryText)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).card()
    }
}
