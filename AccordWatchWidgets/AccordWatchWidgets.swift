import SwiftUI
import WidgetKit
import ActivityKit

@main
struct AccordWatchWidgets: WidgetBundle {
    var body: some Widget {
        DriveLiveActivity()
    }
}

struct DriveLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DriveActivityAttributes.self) { context in
            // .medium = full-size Lock Screen layout.
            // .small  = compact layout for Apple Watch Smart Stack / CarPlay.
            DriveActivityContent(context: context)
                .activityBackgroundTint(Color(red: 0.05, green: 0.06, blue: 0.09))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Image(systemName: context.state.isAlert
                              ? "exclamationmark.triangle.fill" : context.state.heroIcon)
                            .font(.title3)
                            .foregroundColor(statusColor(context.state))
                        Text(context.state.heroName)
                            .font(.caption2).foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 3) {
                        statusPill(context.state)
                        if context.state.isRecording { recBadge() }
                    }
                }
                DynamicIslandExpandedRegion(.center) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(context.state.heroValue)
                            .font(.system(size: 40, weight: .heavy, design: .rounded))
                            .foregroundColor(context.state.isAlert ? pink : .white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(context.state.heroUnit)
                            .font(.headline).foregroundColor(.secondary)
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 5) {
                        progressBarWithLabel(context.state)
                        HStack(spacing: 6) {
                            Text(context.state.isAlert
                                 ? context.state.alertText
                                 : context.state.secondaryText)
                                .font(.caption).foregroundColor(.secondary)
                                .lineLimit(1)
                            Spacer()
                            if let codeText = context.state.codeText {
                                Text(codeText)
                                    .font(.caption.bold())
                                    .foregroundColor((context.state.codeDetail?.isEmpty ?? true)
                                                     ? mint : amber)
                            }
                        }
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.isAlert ? "exclamationmark.triangle.fill" : context.state.heroIcon)
                    .foregroundColor(statusColor(context.state))
            } compactTrailing: {
                Text(context.state.heroValue + context.state.heroUnit)
                    .font(.caption.bold())
                    .foregroundColor(context.state.isAlert ? pink : .white)
            } minimal: {
                Image(systemName: context.state.isAlert ? "exclamationmark.triangle.fill" : context.state.heroIcon)
                    .foregroundColor(statusColor(context.state))
            }
            .keylineTint(mint)
        }
        .supplementalActivityFamilies([.medium, .small])
    }
}

// MARK: - Lock Screen / Smart Stack / CarPlay content

private struct DriveActivityContent: View {
    @Environment(\.activityFamily) private var activityFamily
    let context: ActivityViewContext<DriveActivityAttributes>

    var body: some View {
        if activityFamily == .small {
            smallContent
        } else {
            mediumContent
        }
    }

    /// Full-size Lock Screen layout (~160pt tall): big hero, threshold
    /// progress bar, secondary sensors + codes row.
    private var mediumContent: some View {
        let state = context.state
        return VStack(alignment: .leading, spacing: 4) {
            // Car name + recording
            HStack(spacing: 6) {
                Image(systemName: state.isAlert
                      ? "exclamationmark.triangle.fill" : state.heroIcon)
                    .font(.caption.bold())
                    .foregroundColor(statusColor(state))
                Text(state.isAlert && !state.alertText.isEmpty
                     ? state.alertText : context.attributes.carName)
                    .font(.caption.bold())
                    .foregroundColor(state.isAlert ? pink : .white)
                    .lineLimit(1)
                Spacer()
                if state.isRecording { recBadge() }
            }

            // Hero value + status
            HStack(alignment: .center, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(state.heroValue)
                        .font(.system(size: 38, weight: .heavy, design: .rounded))
                        .foregroundColor(state.isAlert ? pink : .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.55)
                    Text(state.heroUnit)
                        .font(.title3.bold()).foregroundColor(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    statusPill(state)
                    Text(state.heroName)
                        .font(.caption).foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }

            // Progress toward the warning threshold; the alert label
            // sits centered under the amber tick.
            progressBarWithLabel(state)

            // Secondary sensors + codes
            HStack(spacing: 6) {
                ForEach(Array(secondaryItems(state).prefix(3).enumerated()), id: \.offset) { _, item in
                    tile(label: item.label, value: item.value, icon: item.icon, color: .white)
                }
                if let codeText = state.codeText {
                    tile(label: "Codes", value: codeText,
                         icon: (state.codeDetail?.isEmpty ?? true)
                            ? "checkmark.circle.fill" : "exclamationmark.triangle.fill",
                         color: (state.codeDetail?.isEmpty ?? true) ? mint : amber,
                         detail: (state.codeDetail?.isEmpty ?? true) ? nil
                            : state.codeDetail?.replacingOccurrences(of: " · ", with: "·"))
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    /// Compact layout for Apple Watch Smart Stack / CarPlay. The CarPlay
    /// dashboard card is much wider than the Watch stack, so offer a wide
    /// layout first and let ViewThatFits fall back on narrow surfaces.
    /// Wide layout uses the full card: hero left, secondaries + codes
    /// right, threshold bar along the bottom — no truncated text.
    private var smallContent: some View {
        ViewThatFits(in: .horizontal) {
            wideSmallContent
            compactSmallContent
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var wideSmallContent: some View {
        let state = context.state
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Image(systemName: state.isAlert
                              ? "exclamationmark.triangle.fill" : state.heroIcon)
                            .font(.caption.bold())
                            .foregroundColor(statusColor(state))
                        Text(state.heroName.uppercased())
                            .font(.caption2.bold()).foregroundColor(.secondary)
                            .lineLimit(1)
                        statusPill(state)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(state.heroValue)
                            .font(.system(size: 40, weight: .heavy, design: .rounded))
                            .foregroundColor(state.isAlert ? pink : .white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text(state.heroUnit)
                            .font(.title3.bold()).foregroundColor(.secondary)
                    }
                }
                Spacer(minLength: 12)
                VStack(alignment: .trailing, spacing: 4) {
                    if state.isRecording { recBadge() }
                    if state.isAlert {
                        Text(state.alertText)
                            .font(.caption.bold()).foregroundColor(pink)
                            .lineLimit(2)
                            .multilineTextAlignment(.trailing)
                    } else {
                        ForEach(Array(secondaryItems(state).prefix(2).enumerated()), id: \.offset) { _, item in
                            HStack(spacing: 6) {
                                Text(item.label.uppercased())
                                    .font(.caption2.bold()).foregroundColor(.secondary)
                                    .lineLimit(1)
                                Text(item.value)
                                    .font(.subheadline.bold()).foregroundColor(.white)
                                    .lineLimit(1)
                            }
                        }
                        if let codeText = state.codeText {
                            HStack(spacing: 6) {
                                Text("CODES")
                                    .font(.caption2.bold()).foregroundColor(.secondary)
                                Text((state.codeDetail?.isEmpty ?? true)
                                     ? codeText
                                     : "\(codeText) · \(state.codeDetail ?? "")")
                                    .font(.subheadline.bold())
                                    .foregroundColor((state.codeDetail?.isEmpty ?? true) ? mint : amber)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
            progressBar(state)
        }
        .frame(minWidth: 320)
    }

    private var compactSmallContent: some View {
        let state = context.state
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: state.isAlert
                      ? "exclamationmark.triangle.fill" : state.heroIcon)
                    .font(.title3)
                    .foregroundColor(statusColor(state))
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(state.heroValue)
                        .font(.system(size: 28, weight: .heavy, design: .rounded))
                        .foregroundColor(state.isAlert ? pink : .white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(state.heroUnit)
                        .font(.caption.bold()).foregroundColor(.secondary)
                }
                Spacer()
                if state.isRecording { recBadge() }
            }
            Text(state.isAlert ? state.alertText
                 : "\(state.heroName) · \(state.secondaryText)")
                .font(.caption2).foregroundColor(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            progressBar(state)
        }
    }

    private func tile(label: String, value: String, icon: String, color: Color,
                      detail: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.caption2).foregroundColor(blue)
                Text(label.uppercased())
                    .font(.caption2.bold()).foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.subheadline.bold()).foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let detail {
                Text(detail)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(amber)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 38, maxHeight: 38, alignment: .topLeading)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Color.white.opacity(0.07),
                    in: RoundedRectangle(cornerRadius: 10))
    }

    /// Structured secondaries when present; falls back to splitting the
    /// legacy "Label value · Label value" string for older activities.
    private func secondaryItems(
        _ state: DriveActivityAttributes.ContentState
    ) -> [DriveActivityAttributes.ContentState.Secondary] {
        if let items = state.secondaries, !items.isEmpty { return items }
        return state.secondaryText
            .components(separatedBy: " · ")
            .filter { !$0.isEmpty }
            .map { part in
                let pieces = part.split(separator: " ", maxSplits: 1).map(String.init)
                return .init(label: pieces.first ?? part,
                             value: pieces.count > 1 ? pieces[1] : "",
                             icon: "gauge.with.dots.needle.50percent")
            }
    }
}

// MARK: - Shared pieces

private var mint: Color { Color(red: 0.62, green: 0.89, blue: 0.75) }
private var blue: Color { Color(red: 0.45, green: 0.70, blue: 1.00) }
private var amber: Color { Color(red: 0.98, green: 0.75, blue: 0.35) }
private var pink: Color { Color(red: 0.95, green: 0.65, blue: 0.76) }

private func statusColor(_ state: DriveActivityAttributes.ContentState) -> Color {
    if state.isAlert || state.statusText == "Critical" { return pink }
    if state.statusText == "Warning" { return amber }
    return mint
}

private func statusPill(_ state: DriveActivityAttributes.ContentState) -> some View {
    let text = state.statusText ?? (state.isAlert ? "Critical" : "Normal")
    let color = statusColor(state)
    return Text(text)
        .font(.caption.bold())
        .foregroundColor(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 3)
        .background(color.opacity(0.18), in: Capsule())
}

/// Recording badge: standard red dot, white text. Pink is reserved
/// for critical alerts only.
private func recBadge() -> some View {
    HStack(spacing: 4) {
        Circle().fill(Color.red).frame(width: 8, height: 8)
        Text("REC").font(.caption2.bold()).foregroundColor(.white.opacity(0.85))
    }
}

/// Progress bar with the "Alert …" label centered under the amber
/// warning tick, clamped so it never clips at either end.
private func progressBarWithLabel(_ state: DriveActivityAttributes.ContentState) -> some View {
    VStack(spacing: 5) {
        progressBar(state)
        if let warnText = state.warnText, let warn = state.warnFraction {
            GeometryReader { geo in
                // ~68pt wide at caption2; clamp center so edges stay in.
                let half: CGFloat = 36
                let tickX = geo.size.width * min(max(warn, 0), 1)
                Text(warnText)
                    .font(.caption2).foregroundColor(amber)
                    .lineLimit(1)
                    .fixedSize()
                    .position(x: min(max(tickX, half), geo.size.width - half),
                              y: 7)
            }
            .frame(height: 14)
        }
    }
}

/// Gauge bar: fill = hero position in its range, amber tick = the user's
/// warning threshold (e.g. coolant 225°F).
private func progressBar(_ state: DriveActivityAttributes.ContentState) -> some View {
    GeometryReader { geo in
        let fraction = min(max(state.heroFraction ?? 0, 0), 1)
        ZStack(alignment: .leading) {
            Capsule().fill(Color.white.opacity(0.12))
            Capsule()
                .fill(LinearGradient(
                    colors: state.isAlert ? [amber, pink] : [mint, blue],
                    startPoint: .leading, endPoint: .trailing))
                .frame(width: max(geo.size.width * fraction, fraction > 0 ? 8 : 0))
            if let warn = state.warnFraction {
                Rectangle()
                    .fill(amber)
                    .frame(width: 2.5, height: 14)
                    .offset(x: min(max(geo.size.width * min(max(warn, 0), 1) - 1.25, 0),
                                   geo.size.width - 2.5))
            }
        }
    }
    .frame(height: 8)
}
