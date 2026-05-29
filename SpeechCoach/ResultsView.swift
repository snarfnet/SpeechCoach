import SwiftUI

struct ResultsView: View {
    let result: SpeechResult
    let showSave: Bool
    var onSave: (() -> Void)?
    var onClose: (() -> Void)?

    @State private var showTranscript = false

    var body: some View {
        ZStack {
            Color.scBackground.ignoresSafeArea()

            ScrollView {
                VStack(spacing: 20) {
                    // Grade badge
                    VStack(spacing: 6) {
                        Text(result.score.grade)
                            .font(.system(size: 72, weight: .black, design: .rounded))
                            .foregroundColor(gradeColor(result.score.grade))
                            .shadow(color: gradeColor(result.score.grade).opacity(0.5), radius: 20)

                        Text(String(format: "%.0f pt", result.score.overall))
                            .font(.system(size: 18, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))

                        Text(dateString)
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.4))
                    }
                    .padding(.top, 28)

                    // Quick stats
                    HStack(spacing: 0) {
                        StatPill(label: String(localized: "Duration"), value: formatTime(result.duration))
                        Divider().frame(height: 30).background(Color.white.opacity(0.15))
                        StatPill(label: String(localized: "Words"), value: "\(result.wordCount)")
                        Divider().frame(height: 30).background(Color.white.opacity(0.15))
                        StatPill(label: String(localized: "WPM"), value: "\(Int(result.wpm))")
                        Divider().frame(height: 30).background(Color.white.opacity(0.15))
                        StatPill(label: String(localized: "Fillers"), value: "\(result.fillerWords.values.reduce(0, +))")
                    }
                    .padding(.vertical, 14)
                    .background(Color.scCard)
                    .cornerRadius(14)
                    .padding(.horizontal, 20)

                    // Radar chart
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: String(localized: "Score Breakdown"))

                        RadarChart(axes: result.score.axes, color: Color.scAccent)
                            .frame(height: 220)
                            .padding(.horizontal, 20)

                        VStack(spacing: 10) {
                            ForEach(result.score.axes, id: \.label) { axis in
                                ScoreBar(label: axis.label, value: axis.value)
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                    .padding(.vertical, 16)
                    .background(Color.scCard)
                    .cornerRadius(14)
                    .padding(.horizontal, 20)

                    // Filler words
                    if !result.fillerWords.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: String(localized: "Filler Words"))

                            let sorted = result.fillerWords.sorted { $0.value > $1.value }
                            ForEach(sorted.prefix(6), id: \.key) { kv in
                                HStack {
                                    Text("「\(kv.key)」")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(.white)
                                    Spacer()
                                    Text("\(kv.value)×")
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(kv.value > 3 ? .scDanger : .scWarning)
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                        .padding(.vertical, 16)
                        .background(Color.scCard)
                        .cornerRadius(14)
                        .padding(.horizontal, 20)
                    }

                    // Tips
                    let tips = result.tips
                    if !tips.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: String(localized: "Improvement Tips"))

                            ForEach(tips.indices, id: \.self) { i in
                                HStack(alignment: .top, spacing: 12) {
                                    Text("\(i + 1)")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundColor(.black)
                                        .frame(width: 22, height: 22)
                                        .background(Color.scAccent)
                                        .clipShape(Circle())

                                    Text(tips[i])
                                        .font(.system(size: 14))
                                        .foregroundColor(.white.opacity(0.85))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.horizontal, 16)
                            }
                        }
                        .padding(.vertical, 16)
                        .background(Color.scCard)
                        .cornerRadius(14)
                        .padding(.horizontal, 20)
                    }

                    // Transcript
                    if !result.transcript.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            Button {
                                showTranscript.toggle()
                            } label: {
                                HStack {
                                    SectionHeader(title: String(localized: "Transcript"))
                                    Spacer()
                                    Image(systemName: showTranscript ? "chevron.up" : "chevron.down")
                                        .font(.caption)
                                        .foregroundColor(.white.opacity(0.45))
                                        .padding(.trailing, 16)
                                }
                            }

                            if showTranscript {
                                Text(result.transcript)
                                    .font(.system(size: 13))
                                    .foregroundColor(.white.opacity(0.75))
                                    .padding(.horizontal, 16)
                                    .padding(.bottom, 4)
                            }
                        }
                        .padding(.vertical, 16)
                        .background(Color.scCard)
                        .cornerRadius(14)
                        .padding(.horizontal, 20)
                    }

                    // Buttons
                    HStack(spacing: 14) {
                        if showSave {
                            Button {
                                onSave?()
                            } label: {
                                Label(String(localized: "Save"), systemImage: "square.and.arrow.down")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundColor(.black)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(Color.scAccent)
                                    .cornerRadius(14)
                            }
                        }

                        Button {
                            onClose?()
                        } label: {
                            Text(String(localized: "Close"))
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white.opacity(0.7))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 14)
                                .background(Color.scCard)
                                .cornerRadius(14)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 32)
                }
            }
        }
    }

    private var dateString: String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: result.date)
    }

    private func formatTime(_ t: TimeInterval) -> String {
        let m = Int(t) / 60
        let s = Int(t) % 60
        return m > 0 ? "\(m)m \(s)s" : "\(s)s"
    }
}

// MARK: - Sub-views

private struct SectionHeader: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundColor(.white.opacity(0.5))
            .textCase(.uppercase)
            .tracking(1)
            .padding(.horizontal, 16)
    }
}

private struct StatPill: View {
    let label: String
    let value: String
    var body: some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundColor(.white)
            Text(label)
                .font(.system(size: 10))
                .foregroundColor(.white.opacity(0.45))
        }
        .frame(maxWidth: .infinity)
    }
}
