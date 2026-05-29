import SwiftUI

struct HistoryView: View {
    @EnvironmentObject private var store: SessionStore
    @State private var selected: SpeechResult?

    var body: some View {
        ZStack {
            Color.scBackground.ignoresSafeArea()

            VStack(spacing: 0) {
                Text(String(localized: "History"))
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)

                if store.sessions.isEmpty {
                    Spacer()
                    VStack(spacing: 12) {
                        Image(systemName: "clock.badge.questionmark")
                            .font(.system(size: 48))
                            .foregroundColor(.white.opacity(0.2))
                        Text(String(localized: "No sessions yet"))
                            .foregroundColor(.white.opacity(0.35))
                    }
                    Spacer()
                } else {
                    List {
                        ForEach(store.sessions) { session in
                            SessionRow(session: session)
                                .listRowBackground(Color.scCard)
                                .listRowSeparatorTint(Color.white.opacity(0.08))
                                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                                .onTapGesture { selected = session }
                        }
                        .onDelete { store.delete(at: $0) }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
        }
        .sheet(item: $selected) { s in
            ResultsView(result: s, showSave: false, onClose: { selected = nil })
        }
    }
}

// MARK: - Row

private struct SessionRow: View {
    let session: SpeechResult

    private var dateStr: String {
        let f = DateFormatter()
        f.dateStyle = .medium
        f.timeStyle = .short
        return f.string(from: session.date)
    }

    private func formatTime(_ t: TimeInterval) -> String {
        let m = Int(t) / 60
        let s = Int(t) % 60
        return m > 0 ? "\(m)m \(s)s" : "\(s)s"
    }

    var body: some View {
        HStack(spacing: 14) {
            // Grade
            ZStack {
                Circle()
                    .fill(gradeColor(session.score.grade).opacity(0.15))
                    .frame(width: 46, height: 46)
                Text(session.score.grade)
                    .font(.system(size: 20, weight: .black, design: .rounded))
                    .foregroundColor(gradeColor(session.score.grade))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(dateStr)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(.white)

                HStack(spacing: 10) {
                    Label(formatTime(session.duration), systemImage: "clock")
                    Label("\(Int(session.wpm)) WPM", systemImage: "speedometer")
                    Label("\(Int(session.score.overall))pt", systemImage: "star")
                }
                .font(.system(size: 11))
                .foregroundColor(.white.opacity(0.45))
                .labelStyle(.titleAndIcon)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundColor(.white.opacity(0.25))
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}
