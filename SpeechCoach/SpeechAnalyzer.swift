import Foundation
import AVFoundation
import Speech
import Accelerate

class SpeechAnalyzer: ObservableObject {

    // MARK: - Published (main thread)
    @Published var isRecording    = false
    @Published var isPreparing    = false
    @Published var permissionDenied = false
    @Published var liveWPM: Double = 0
    @Published var liveVolumeDB: Double = -60
    @Published var liveSilenceRatio: Double = 0
    @Published var liveFillerCount: Int = 0
    @Published var liveWordCount: Int = 0
    @Published var liveTranscript = ""
    @Published var elapsed: TimeInterval = 0

    // MARK: - Private audio state
    private var audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var speechRecognizer: SFSpeechRecognizer?
    private var elapsedTimer: Timer?
    private var startTime: Date?

    // Accumulation (main thread only via DispatchQueue.main.async)
    private var rmsAccumulator: [Float] = []
    private var silentFrames = 0
    private var totalFrames  = 0

    // MARK: - Filler words
    private static let fillersJA: [String] = [
        "えーと", "えっと", "あのー", "あの", "うーん", "うん", "まあ",
        "なんか", "その", "えー", "ちょっと", "やっぱり"
    ]
    private static let fillersEN: [String] = [
        "um", "uh", "like", "you know", "basically", "actually",
        "right", "so", "kind of", "sort of", "literally"
    ]

    private var isJapanese: Bool {
        Locale.current.language.languageCode?.identifier == "ja"
    }

    // MARK: - Permissions

    func requestPermissions() async -> Bool {
        let micOK = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            AVAudioSession.sharedInstance().requestRecordPermission { cont.resume(returning: $0) }
        }
        guard micOK else {
            DispatchQueue.main.async { self.permissionDenied = true }
            return false
        }
        let speechOK = await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0 == .authorized) }
        }
        guard speechOK else {
            DispatchQueue.main.async { self.permissionDenied = true }
            return false
        }
        return true
    }

    // MARK: - Start

    func startRecording() async {
        DispatchQueue.main.async { self.isPreparing = true }

        guard await requestPermissions() else {
            DispatchQueue.main.async { self.isPreparing = false }
            return
        }

        // Reset state
        DispatchQueue.main.async {
            self.rmsAccumulator  = []
            self.silentFrames    = 0
            self.totalFrames     = 0
            self.liveWPM         = 0
            self.liveVolumeDB    = -60
            self.liveSilenceRatio = 0
            self.liveFillerCount = 0
            self.liveWordCount   = 0
            self.liveTranscript  = ""
            self.elapsed         = 0
        }

        // Configure speech recognizer
        let locale = isJapanese ? Locale(identifier: "ja-JP") : Locale(identifier: "en-US")
        speechRecognizer = SFSpeechRecognizer(locale: locale) ?? SFSpeechRecognizer()

        // Audio session
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.record, mode: .measurement, options: .duckOthers)
        try? session.setActive(true, options: .notifyOthersOnDeactivation)

        // Engine + request
        audioEngine = AVAudioEngine()
        recognitionRequest = SFSpeechAudioBufferRecognitionRequest()
        guard let request = recognitionRequest else {
            DispatchQueue.main.async { self.isPreparing = false }
            return
        }
        request.shouldReportPartialResults = true

        let inputNode = audioEngine.inputNode
        let format    = inputNode.outputFormat(forBus: 0)

        inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
            request.append(buffer)
            self?.processBuffer(buffer)
        }

        // Recognition task
        let useJA = isJapanese
        recognitionTask = speechRecognizer?.recognitionTask(with: request) { [weak self] result, _ in
            guard let self, let result else { return }
            let text  = result.bestTranscription.formattedString
            let words = text.components(separatedBy: .whitespaces).filter { !$0.isEmpty }
            let wc    = words.count
            let fc    = Self.countFillers(in: text, japanese: useJA)
            DispatchQueue.main.async {
                self.liveTranscript  = text
                self.liveWordCount   = wc
                self.liveFillerCount = fc
                if self.elapsed > 1 {
                    self.liveWPM = Double(wc) / (self.elapsed / 60)
                }
            }
        }

        // Start engine
        audioEngine.prepare()
        do {
            try audioEngine.start()
        } catch {
            DispatchQueue.main.async { self.isPreparing = false }
            return
        }

        let now = Date()
        DispatchQueue.main.async {
            self.startTime   = now
            self.isRecording = true
            self.isPreparing = false
            self.elapsedTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
                guard let self, let s = self.startTime else { return }
                self.elapsed = Date().timeIntervalSince(s)
                if self.liveWordCount > 0 && self.elapsed > 1 {
                    self.liveWPM = Double(self.liveWordCount) / (self.elapsed / 60)
                }
            }
        }
    }

    // MARK: - Buffer (background thread)

    private func processBuffer(_ buffer: AVAudioPCMBuffer) {
        guard let ch = buffer.floatChannelData?[0] else { return }
        let n = vDSP_Length(buffer.frameLength)
        var rms: Float = 0
        vDSP_measqv(ch, 1, &rms, n)
        rms = sqrt(rms)
        let db     = Double(20 * log10(max(rms, 0.00001)))
        let frames = Int(buffer.frameLength)
        let silent = rms < 0.01

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.rmsAccumulator.append(rms)
            if silent { self.silentFrames += frames }
            self.totalFrames  += frames
            self.liveVolumeDB  = db
            self.liveSilenceRatio = self.totalFrames > 0
                ? Double(self.silentFrames) / Double(self.totalFrames) : 0
        }
    }

    // MARK: - Stop

    @discardableResult
    func stopRecording() -> SpeechResult? {
        elapsedTimer?.invalidate()
        elapsedTimer = nil

        recognitionRequest?.endAudio()
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionTask?.cancel()
        recognitionTask    = nil
        recognitionRequest = nil

        try? AVAudioSession.sharedInstance().setActive(false)
        isRecording = false

        let duration = elapsed
        guard duration > 2 else { return nil }

        let samples  = rmsAccumulator
        let avgRMS   = samples.isEmpty ? 0.0 : Double(samples.reduce(0, +)) / Double(samples.count)
        let variance = Self.computeVariance(samples)

        let transcript  = liveTranscript
        let wordCount   = max(1, liveWordCount)
        let wpm         = Double(wordCount) / (duration / 60)
        let silenceR    = liveSilenceRatio
        let fillerCounts = Self.fillerBreakdown(in: transcript, japanese: isJapanese)
        let fillerTotal  = fillerCounts.values.reduce(0, +)
        let fillerRatio  = Double(fillerTotal) / Double(wordCount)

        let score = Self.computeScore(
            wpm: wpm, fillerRatio: fillerRatio, avgRMS: avgRMS,
            silenceRatio: silenceR, ampVariance: variance
        )

        return SpeechResult(
            duration: duration, transcript: transcript, wordCount: wordCount,
            wpm: wpm, avgVolumeDB: 20 * log10(max(avgRMS, 0.00001)),
            silenceRatio: silenceR, ampVariance: variance,
            fillerWords: fillerCounts, score: score
        )
    }

    // MARK: - Helpers

    private static func countFillers(in text: String, japanese: Bool) -> Int {
        let lower   = text.lowercased()
        let fillers = japanese ? fillersJA : fillersEN
        var count   = 0
        for f in fillers {
            var range = lower.startIndex..<lower.endIndex
            while let r = lower.range(of: f, range: range) {
                count += 1
                range  = r.upperBound..<lower.endIndex
            }
        }
        return count
    }

    private static func fillerBreakdown(in text: String, japanese: Bool) -> [String: Int] {
        let lower   = text.lowercased()
        let fillers = japanese ? fillersJA : fillersEN
        var counts: [String: Int] = [:]
        for f in fillers {
            var n     = 0
            var range = lower.startIndex..<lower.endIndex
            while let r = lower.range(of: f, range: range) {
                n    += 1
                range = r.upperBound..<lower.endIndex
            }
            if n > 0 { counts[f] = n }
        }
        return counts
    }

    private static func computeVariance(_ samples: [Float]) -> Double {
        guard samples.count > 1 else { return 0 }
        var mean: Float = 0
        vDSP_meanv(samples, 1, &mean, vDSP_Length(samples.count))
        var shifted = samples.map { $0 - mean }
        var variance: Float = 0
        vDSP_measqv(&shifted, 1, &variance, vDSP_Length(shifted.count))
        return Double(variance)
    }

    private static func computeScore(wpm: Double, fillerRatio: Double,
                                     avgRMS: Double, silenceRatio: Double,
                                     ampVariance: Double) -> SpeechResult.Score {
        // Pace: optimal 120–160 WPM
        let pace: Double
        switch wpm {
        case ..<60:     pace = wpm / 60 * 30
        case 60..<120:  pace = 30 + (wpm - 60) / 60 * 40
        case 120...160: pace = 70 + (1 - abs(wpm - 140) / 20) * 30
        case 160..<220: pace = max(30, 100 - (wpm - 160) / 2)
        default:        pace = 20
        }

        // Clarity: 0 fillers → 100, 20% fillers → 0
        let clarity = max(0, 100 - fillerRatio * 500)

        // Volume: RMS 0.02–0.1 is typical phone mic speaking range
        let vol: Double
        if avgRMS < 0.003       { vol = 10 }
        else if avgRMS < 0.02   { vol = 10 + (avgRMS - 0.003) / 0.017 * 40 }
        else if avgRMS < 0.08   { vol = 50 + (avgRMS - 0.02)  / 0.06  * 50 }
        else if avgRMS < 0.15   { vol = 100 - (avgRMS - 0.08) / 0.07  * 30 }
        else                    { vol = max(20, 70 - (avgRMS - 0.15) * 200) }

        // Fluency: 20–35% silence is natural pacing
        let flu: Double
        if silenceRatio < 0.05       { flu = 40 }
        else if silenceRatio <= 0.35 { flu = 40 + (1 - abs(silenceRatio - 0.25) / 0.15) * 60 }
        else                         { flu = max(20, 100 - (silenceRatio - 0.35) * 150) }

        // Expression: amplitude variance (monotone → low, expressive → high)
        let exp = min(100, ampVariance * 2500)

        return .init(
            pace:       min(100, max(0, pace)),
            clarity:    min(100, max(0, clarity)),
            volume:     min(100, max(0, vol)),
            fluency:    min(100, max(0, flu)),
            expression: min(100, max(0, exp))
        )
    }
}
