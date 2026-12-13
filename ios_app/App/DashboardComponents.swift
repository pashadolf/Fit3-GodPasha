import SwiftUI
import Fit3Kit

struct DashboardCard<Content: View>: View {
    @Environment(\.colorScheme) private var colorScheme
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(colorScheme == .dark ? 0.28 : 0.70),
                            Color.white.opacity(colorScheme == .dark ? 0.06 : 0.18)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.28 : 0.07), radius: 14, x: 0, y: 6)
    }
}

struct CardHeader: View {
    let title: String
    let icon: String
    let color: Color
    var trailing: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(color)
                .frame(width: 28, height: 28)
                .background(color.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(title)
                .font(.headline)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct MetricTileCard: View {
    let title: String
    let icon: String
    let color: Color
    let value: String
    let unit: String
    let subtitle: String

    var body: some View {
        DashboardCard {
            HStack {
                Image(systemName: icon)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(color)
                    .frame(width: 28, height: 28)
                    .background(color.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            Text(title)
                .font(.caption.weight(.medium))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value)
                    .font(.title2.bold().monospacedDigit())
                    .foregroundStyle(.primary)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

struct ActivityRingView: View {
    let progress: Double
    let steps: Int

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.green.opacity(0.18), lineWidth: 10)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(
                    AngularGradient(
                        colors: [.green, .mint, .teal],
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: 10, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.4), value: progress)
            VStack(spacing: 1) {
                Image(systemName: "figure.walk")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.green)
                Text("\(steps)")
                    .font(.headline.bold().monospacedDigit())
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }
            .padding(8)
        }
        .frame(width: 82, height: 82)
    }
}

struct BandControlsView: View {
    @EnvironmentObject var band: BandManager
    @State private var brightness: Double = 6
    @State private var raiseToWake = true
    @State private var dndSync = false

    var body: some View {
        List {
            Section("Display & Gestures") {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Brightness", systemImage: "sun.max.fill")
                        Spacer()
                        Text("\(Int(brightness)) / 10")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $brightness, in: 1...10, step: 1) { editing in
                        if !editing {
                            band.setBandBrightness(Int(brightness))
                        }
                    }
                }
                Toggle("Raise wrist to wake", isOn: $raiseToWake)
                    .onChange(of: raiseToWake) { _, newValue in
                        band.setRaiseToWake(newValue)
                    }
                Toggle("Sync Do Not Disturb", isOn: $dndSync)
                    .onChange(of: dndSync) { _, newValue in
                        band.setDndSync(newValue)
                    }
            }
            .disabled(!band.isReady)

            Section("Band Actions") {
                Button("Sync time now") { band.syncTime() }
                    .disabled(!band.isReady)
                Button("Refresh battery") { band.requestBattery() }
                    .disabled(!band.isReady)
            }

            Section("Language") {
                Picker("Band language", selection: $band.bandLanguageTag) {
                    Text("Auto (iPhone)").tag("auto")
                    ForEach(BandLanguages.ids.keys.sorted(), id: \.self) { tag in
                        Text(Locale.current.localizedString(forIdentifier: tag) ?? tag).tag(tag)
                    }
                }
            }
        }
        .navigationTitle("Band Controls")
    }
}

struct MedicalInfoView: View {
    @EnvironmentObject var band: BandManager
    @Environment(\.dismiss) private var dismiss

    @State private var info: MedicalInfoCodec.MedicalInfo = {
        if let data = UserDefaults.standard.data(forKey: "band.medicalInfo"),
           let decoded = try? JSONDecoder().decode(MedicalInfoCodec.MedicalInfo.self, from: data) {
            return decoded
        }
        return MedicalInfoCodec.MedicalInfo()
    }()

    var body: some View {
        Form {
            Section("Identity & Blood Type") {
                TextField("Full Name", text: $info.name)
                TextField("Blood Type (e.g. O+)", text: $info.bloodType)
                Toggle("Organ Donor", isOn: $info.donor)
            }
            Section("Medical Details") {
                TextField("Medical Conditions", text: $info.conditions)
                TextField("Allergies", text: $info.allergies)
                TextField("Medications", text: $info.medications)
                TextField("Emergency Notes", text: $info.notes)
                TextField("Address", text: $info.address)
            }
            Section {
                Button("Save & Send to Band") {
                    if let data = try? JSONEncoder().encode(info) {
                        UserDefaults.standard.set(data, forKey: "band.medicalInfo")
                    }
                    band.sendMedicalInfo(info)
                    dismiss()
                }
                .disabled(!band.isReady)

                Button("Clear Medical Info on Band", role: .destructive) {
                    info = MedicalInfoCodec.MedicalInfo()
                    UserDefaults.standard.removeObject(forKey: "band.medicalInfo")
                    band.sendMedicalInfo(info)
                    dismiss()
                }
                .disabled(!band.isReady)
            } footer: {
                Text("Sent in a single GATT write to SAP Service 29 (0x1D).")
            }
        }
        .navigationTitle("Medical Info")
    }
}
