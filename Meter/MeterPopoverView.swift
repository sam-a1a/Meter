import AppKit
import SwiftUI

struct MeterPopoverView: View {
    let state: MeterState
    @State private var loginError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Image(systemName: "speedometer")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(.tint)
                    .frame(width: 38, height: 38)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 12))

                Text("Meter").font(.headline)
                Spacer()
                Circle()
                    .fill(state.connection == .online ? Color.green : state.connection == .offline ? .red : .secondary)
                    .frame(width: 8, height: 8)
                Text(state.connection.rawValue).foregroundStyle(.secondary)
            }

            HStack(spacing: 10) {
                rateCard(
                    label: "DOWNLOAD",
                    symbol: "arrow.down",
                    color: .blue,
                    value: state.rate.downloadBytesPerSecond
                )
                rateCard(
                    label: "UPLOAD",
                    symbol: "arrow.up",
                    color: .mint,
                    value: state.rate.uploadBytesPerSecond
                )
            }

            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Text("Top apps")
                    Spacer()
                    Text("↓ Download").frame(width: 85, alignment: .trailing)
                    Text("↑ Upload").frame(width: 85, alignment: .trailing)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                if state.leaders.isEmpty {
                    Text(state.activityMessage).foregroundStyle(.secondary)
                }
                ForEach(state.leaders) { app in
                    HStack(spacing: 8) {
                        Text(app.id).lineLimit(1).truncationMode(.tail).help(app.id)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        appRate(app.down)
                        appRate(app.up)
                    }
                }
            }
            .font(.system(size: 12))
            .frame(height: 94, alignment: .topLeading)

            Divider()

            Toggle("Launch at login", isOn: Binding(
                get: { state.launchAtLoginEnabled },
                set: { enabled in
                    do {
                        try state.setLaunchAtLogin(enabled)
                    } catch {
                        loginError = error.localizedDescription
                    }
                }
            ))
            .toggleStyle(.switch)
            .frame(maxWidth: .infinity, alignment: .leading)

            HStack {
                Text("v\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("Quit") { NSApp.terminate(nil) }
                    .buttonStyle(.borderless)
            }
        }
        .padding(18)
        .frame(width: 360)
        .fixedSize()
        .alert("Could not change login setting", isPresented: Binding(
            get: { loginError != nil },
            set: { if !$0 { loginError = nil } }
        )) {
            Button("OK") { loginError = nil }
        } message: {
            Text(loginError ?? "")
        }
    }

    private func appRate(_ value: Double) -> some View {
        Text(value == 0 ? "—" : value < 1000 ? "\(Int(value.rounded())) B/s" : RateFormatter.string(bytesPerSecond: value))
            .monospacedDigit()
            .lineLimit(1)
            .frame(width: 85, alignment: .trailing)
    }

    private func rateCard(label: String, symbol: String, color: Color, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                Text(label)
            }
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .foregroundStyle(color)

            Text(RateFormatter.string(bytesPerSecond: value))
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16))
    }
}
