import SwiftUI

struct PracticeView: View {
    @EnvironmentObject private var store: SessionStore
    @StateObject private var analyzer = SpeechAnalyzer()
    @State private var result: SpeechResult?
    @State private var showResult = false
    @State private var showPermissionAlert = false

    var body: some View {
        ZStack {
            Color.scBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                // Header
                Text("SpeechCoach")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 20)
                    .padding(.bottom, 12)

                // Waveform
                WaveformView(volumeDB: analyzer.liveVolumeDB, isRecording: analyzer.isRecording)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 20)

                // Metrics
                HStack(spacing: 12) {
                    MetricCard(
                        icon: "speedometer",
                        label: String(localized: "WPM"),
                        value: analyzer.isRecording ? "\(Int(analyzer.liveWPM))" : "--",
                        detail: wpmDetail
                    )
                    MetricCard(
                        icon: "speaker.wave.2",
                        label: String(localized: "Volume"),
                        value: analyzer.isRecording ? "\(Int(analyzer.liveVolumeDB)) dB" : "--",
                        detail: volumeDetail
                    )
                }
                .padding(.horizontal, 20)

                HStack(spacing: 12) {
                    MetricCard(
                        icon: "pause.circle",
                        label: String(localized: "Silence"),
                        value: analyzer.isRecording ? "\(Int(analyzer.liveSilenceRatio * 100))%" : "--",
                        detail: silenceDetail
                    )
                    MetricCard(
                        icon: "exclamationmark.bubble",
                        label: String(localized: "Fillers"),
                        value: analyzer.isRecording ? "\(analyzer.liveFillerCount)" : "--",
                        detail: fillerDetail
                    )
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)

                // Transcript
                ScrollView {
                    Text(analyzer.liveTranscript.isEmpty
                         ? (analyzer.isRecording
                            ? String(localized: "Listening...")
                            : String(localized: "Tap the button to start"))
                         : analyzer.liveTranscript)
                        .font(.system(size: 14))
                        .foregroundColor(analyzer.liveTranscript.isEmpty ? .white.opacity(0.35) : .white.opacity(0.85))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
                .frame(height: 100)
                .background(Color.scCard)
                .cornerRadius(12)
                .padding(.horizontal, 20)
                .padding(.top, 16)

                Spacer()

                // Timer
                if analyzer.isRecording {
                    Text(formatTime(analyzer.elapsed))
                        .font(.system(size: 32, weight: .light, design: .monospaced))
                        .foregroundColor(.white)
                        .padding(.bottom, 12)
                }

                // Record button
                Button {
                    handleButton()
                } label: {
                    ZStack {
                        Circle()
                            .fill(analyzer.isRecording ? Color.scDanger : Color.scAccent)
                            .frame(width: 80, height: 80)
                            .shadow(color: (analyzer.isRecording ? Color.scDanger : Color.scAccent).opacity(0.5),
                                    radius: 16)

                        if analyzer.isPreparing {
                            ProgressView().tint(.white)
                        } else if analyzer.isRecording {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(.white)
                                .frame(width: 26, height: 26)
                        } else {
                            Image(systemName: "mic.fill")
                                .font(.system(size: 28))
                                .foregroundColor(.white)
                        }
                    }
                }
                .disabled(analyzer.isPreparing)
                .padding(.bottom, 32)

                Text(analyzer.isRecording
                     ? String(localized: "Tap to stop")
                     : String(localized: "Tap to start"))
                    .font(.caption)
                    .foregroundColor(.white.opacity(0.45))
                    .padding(.bottom, 16)
            }
        }
        .onChange(of: analyzer.permissionDenied) { _, denied in
            if denied { showPermissionAlert = true }
        }
        .alert(String(localized: "Permission Required"), isPresented: $showPermissionAlert) {
            Button(String(localized: "Open Settings")) {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            Text(String(localized: "Microphone and Speech Recognition access are required."))
        }
        .sheet(isPresented: $showResult) {
            if let r = result {
                ResultsView(result: r, showSave: true) {
                    store.save(r)
                    showResult = false
                } onClose: {
                    showResult = false
                }
            }
        }
    }

    // MARK: - Actions

    private func handleButton() {
        if analyzer.isRecording {
            let r = analyzer.stopRecording()
            if let r {
                result     = r
                showResult = true
            }
        } else {
            Task { await analyzer.startRecording() }
        }
    }

    // MARK: - Detail labels

    private var wpmDetail: String {
        guard analyzer.isRecording else { return "" }
        let w = analyzer.liveWPM
        if w < 80  { return String(localized: "Too slow") }
        if w < 120 { return String(localized: "Slightly slow") }
        if w < 165 { return String(localized: "Good pace") }
        if w < 220 { return String(localized: "Slightly fast") }
        return String(localized: "Too fast")
    }

    private var volumeDetail: String {
        guard analyzer.isRecording else { return "" }
        let d = analyzer.liveVolumeDB
        if d < -50 { return String(localized: "Too quiet") }
        if d < -30 { return String(localized: "A bit quiet") }
        if d < -10 { return String(localized: "Good volume") }
        return String(localized: "Too loud")
    }

    private var silenceDetail: String {
        guard analyzer.isRecording else { return "" }
        let r = analyzer.liveSilenceRatio
        if r < 0.10 { return String(localized: "Few pauses") }
        if r < 0.40 { return String(localized: "Natural") }
        return String(localized: "Too many pauses")
    }

    private var fillerDetail: String {
        guard analyzer.isRecording, analyzer.liveWordCount > 0 else { return "" }
        let rate = Double(analyzer.liveFillerCount) / Double(analyzer.liveWordCount)
        if rate < 0.03 { return String(localized: "Excellent") }
        if rate < 0.08 { return String(localized: "A few") }
        return String(localized: "Reduce fillers")
    }

    private func formatTime(_ t: TimeInterval) -> String {
        let m = Int(t) / 60
        let s = Int(t) % 60
        return String(format: "%d:%02d", m, s)
    }
}

// MARK: - Metric Card

private struct MetricCard: View {
    let icon: String
    let label: String
    let value: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 20))
                .foregroundColor(Color.scAccent)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.white.opacity(0.55))
                Text(value)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundColor(.white)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.system(size: 10))
                        .foregroundColor(.white.opacity(0.45))
                }
            }
            Spacer()
        }
        .padding(14)
        .background(Color.scCard)
        .cornerRadius(12)
    }
}
