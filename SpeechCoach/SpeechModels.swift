import Foundation
import SwiftUI

// MARK: - Colors

extension Color {
    static let scBackground = Color(red: 0.06, green: 0.06, blue: 0.10)
    static let scAccent     = Color(red: 0.29, green: 0.62, blue: 1.00)
    static let scCard       = Color.white.opacity(0.08)
    static let scSuccess    = Color(red: 0.20, green: 0.78, blue: 0.35)
    static let scWarning    = Color(red: 1.00, green: 0.62, blue: 0.04)
    static let scDanger     = Color(red: 1.00, green: 0.27, blue: 0.23)
}

// MARK: - Grade

func gradeColor(_ grade: String) -> Color {
    switch grade {
    case "S": return Color(red: 1.00, green: 0.84, blue: 0.00)
    case "A": return Color.scSuccess
    case "B": return Color.scAccent
    case "C": return Color.scWarning
    default:  return Color.scDanger
    }
}

// MARK: - SpeechResult

struct SpeechResult: Identifiable, Codable {
    let id: UUID
    let date: Date
    let duration: TimeInterval
    let transcript: String
    let wordCount: Int
    let wpm: Double
    let avgVolumeDB: Double
    let silenceRatio: Double
    let ampVariance: Double
    let fillerWords: [String: Int]
    let score: Score

    struct Score: Codable {
        var pace: Double
        var clarity: Double
        var volume: Double
        var fluency: Double
        var expression: Double

        var overall: Double {
            (pace + clarity + volume + fluency + expression) / 5
        }

        var grade: String {
            switch overall {
            case 85...: return "S"
            case 70...: return "A"
            case 55...: return "B"
            case 40...: return "C"
            default:    return "D"
            }
        }

        var axes: [(label: String, value: Double)] {
            [
                (String(localized: "Pace"),       pace),
                (String(localized: "Clarity"),    clarity),
                (String(localized: "Volume"),     volume),
                (String(localized: "Fluency"),    fluency),
                (String(localized: "Expression"), expression),
            ]
        }
    }

    var tips: [String] {
        var result: [String] = []
        if score.pace < 60 {
            result.append(wpm < 100
                ? String(localized: "tip.pace.slow")
                : String(localized: "tip.pace.fast"))
        }
        if score.clarity    < 60 { result.append(String(localized: "tip.filler")) }
        if score.volume     < 60 { result.append(String(localized: "tip.volume")) }
        if score.fluency    < 60 { result.append(String(localized: "tip.pause")) }
        if score.expression < 60 { result.append(String(localized: "tip.expression")) }
        return Array(result.prefix(3))
    }

    init(id: UUID = UUID(), date: Date = Date(),
         duration: TimeInterval, transcript: String,
         wordCount: Int, wpm: Double, avgVolumeDB: Double,
         silenceRatio: Double, ampVariance: Double,
         fillerWords: [String: Int], score: Score) {
        self.id = id; self.date = date; self.duration = duration
        self.transcript = transcript; self.wordCount = wordCount
        self.wpm = wpm; self.avgVolumeDB = avgVolumeDB
        self.silenceRatio = silenceRatio; self.ampVariance = ampVariance
        self.fillerWords = fillerWords; self.score = score
    }
}

// MARK: - SessionStore

@MainActor
class SessionStore: ObservableObject {
    @Published var sessions: [SpeechResult] = []
    private let key = "sc_sessions_v1"

    init() { load() }

    func save(_ result: SpeechResult) {
        sessions.insert(result, at: 0)
        persist()
    }

    func delete(at offsets: IndexSet) {
        sessions.remove(atOffsets: offsets)
        persist()
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([SpeechResult].self, from: data)
        else { return }
        sessions = decoded
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(sessions) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - Radar Chart

struct RadarChart: View {
    let axes: [(label: String, value: Double)]
    let color: Color

    private var n: Int { axes.count }

    var body: some View {
        GeometryReader { geo in
            let size   = min(geo.size.width, geo.size.height)
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let radius = size / 2 - 28

            ZStack {
                // Grid rings
                Canvas { ctx, _ in
                    for level in stride(from: 0.25, through: 1.0, by: 0.25) {
                        var path = Path()
                        for i in 0..<n {
                            let pt = point(i: i, r: radius * level, center: center)
                            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                        }
                        path.closeSubpath()
                        ctx.stroke(path, with: .color(.white.opacity(0.12)), lineWidth: 1)
                    }
                    // Axes
                    for i in 0..<n {
                        var ax = Path()
                        ax.move(to: center)
                        ax.addLine(to: point(i: i, r: radius, center: center))
                        ctx.stroke(ax, with: .color(.white.opacity(0.15)), lineWidth: 1)
                    }
                }

                // Data fill
                Canvas { ctx, _ in
                    var path = Path()
                    for i in 0..<n {
                        let r = radius * (axes[i].value / 100)
                        let pt = point(i: i, r: r, center: center)
                        if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                    }
                    path.closeSubpath()
                    ctx.fill(path, with: .color(color.opacity(0.25)))
                    ctx.stroke(path, with: .color(color), lineWidth: 2)
                }

                // Labels
                ForEach(0..<n, id: \.self) { i in
                    let labelR = radius + 20
                    let pt = point(i: i, r: labelR, center: center)
                    Text(axes[i].label)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                        .position(pt)
                }
            }
        }
    }

    private func point(i: Int, r: Double, center: CGPoint) -> CGPoint {
        let angle = Double(i) / Double(n) * 2 * .pi - .pi / 2
        return CGPoint(x: center.x + r * cos(angle), y: center.y + r * sin(angle))
    }
}

// MARK: - Waveform

struct WaveformView: View {
    let volumeDB: Double
    let isRecording: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 0.05)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            let level = isRecording ? max(0.05, min(1.0, (volumeDB + 60) / 50)) : 0.05
            HStack(alignment: .center, spacing: 3) {
                ForEach(0..<26, id: \.self) { i in
                    let phase = Double(i) / 26.0
                    let wave  = (sin(t * 7 + phase * .pi * 2) + 1) / 2
                    let h     = max(4, CGFloat(level * wave * 0.85 + 0.15 * level + 0.02) * 72)
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.scAccent.opacity(isRecording ? 0.85 : 0.25))
                        .frame(width: 4, height: h)
                }
            }
            .frame(height: 80)
        }
    }
}

// MARK: - Score Bar

struct ScoreBar: View {
    let label: String
    let value: Double

    private var barColor: Color {
        switch value {
        case 70...: return .scSuccess
        case 45...: return .scWarning
        default:    return .scDanger
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.caption).foregroundColor(.white.opacity(0.7))
                Spacer()
                Text("\(Int(value))").font(.caption).bold().foregroundColor(barColor)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.white.opacity(0.08))
                    RoundedRectangle(cornerRadius: 3)
                        .fill(barColor)
                        .frame(width: geo.size.width * value / 100)
                }
            }
            .frame(height: 6)
        }
    }
}
