import AVFoundation
import Foundation

/// 边合成边播放。播放当前段时提前合成后面 2 段；合成过的音频留在内存里，重播不再调用接口。
@MainActor
final class SpeechPlayer: NSObject, ObservableObject {
    enum State: Equatable {
        case idle, loading, playing, paused, finished
        case failed(String)
    }

    @Published private(set) var state = State.idle
    /// 正在读第几段，从 1 开始，不含停顿。
    @Published private(set) var currentNumber = 0
    @Published private(set) var totalCount = 0

    private var segments: [SpeechSegment] = []
    private var synthesizer: SpeechSynthesizer?
    private var clips: [Int: Task<Data, Error>] = [:]
    private var driver: Task<Void, Never>?
    private var audio: AVAudioPlayer?
    private var finishPlayback: CheckedContinuation<Void, Error>?
    private var index = 0
    private var isPaused = false

    private static let prefetchCount = 2

    /// 读完的比例，0 到 1，按各段字数加权，当前段按播放时间算。
    var progress: Double {
        if state == .finished { return 1 }
        let lengths = segments.map { segment -> Double in
            if case .speech(let text, _) = segment { return Double(text.count) }
            return 0
        }
        let total = lengths.reduce(0, +)
        guard total > 0, lengths.indices.contains(index) else { return 0 }
        var played = 0.0
        if let audio, audio.duration > 0 {
            // 播完的一瞬间 currentTime 会归零，这时按整段算。
            played = audio.isPlaying || isPaused ? audio.currentTime / audio.duration : 1
        }
        return (lengths[..<index].reduce(0, +) + lengths[index] * played) / total
    }

    func play(_ segments: [SpeechSegment], using synthesizer: SpeechSynthesizer) {
        stop()
        self.segments = segments
        self.synthesizer = synthesizer
        totalCount = segments.filter(\.isSpeech).count
        start(from: 0)
    }

    func stop() {
        halt()
        clips.values.forEach { $0.cancel() }
        clips = [:]
        segments = []
        synthesizer = nil
        currentNumber = 0
        totalCount = 0
        state = .idle
    }

    func togglePause() {
        switch state {
        case .playing, .loading:
            isPaused = true
            audio?.pause()
            state = .paused
        case .paused:
            isPaused = false
            if let audio {
                audio.play()
                state = .playing
            } else {
                state = .loading
            }
        case .finished:
            replay()
        case .idle, .failed:
            break
        }
    }

    func replay() {
        guard !segments.isEmpty else { return }
        start(from: 0)
    }

    /// 从失败的那一段继续。
    func retry() {
        guard case .failed = state else { return }
        // 提前合成的后几段可能也失败了，一起重新请求。
        for position in clips.keys where position >= index { clips.removeValue(forKey: position)?.cancel() }
        start(from: index)
    }

    // MARK: -

    private func halt() {
        driver?.cancel()
        driver = nil
        audio?.stop()
        audio = nil
        finishPlayback?.resume(throwing: CancellationError())
        finishPlayback = nil
        isPaused = false
    }

    private func start(from first: Int) {
        halt()
        index = first
        state = .loading
        driver = Task { [weak self] in
            await self?.run(from: first)
        }
    }

    private func run(from first: Int) async {
        // 还没开始就被停止或换掉时，segments 已经不是原来那一份了。
        guard !Task.isCancelled else { return }
        do {
            for position in first..<segments.count {
                index = position
                currentNumber = segments[...position].filter(\.isSpeech).count
                if !isPaused, state != .playing { state = .loading }
                let clip = clip(at: position)
                prefetch(after: position)
                // 连续两段之间通常已经合成好，等得久才显示“正在合成”。
                let indicator = Task { [weak self] in
                    try await Task.sleep(nanoseconds: 300_000_000)
                    guard let self, self.state == .playing else { return }
                    self.state = .loading
                }
                defer { indicator.cancel() }
                let data = try await clip.value
                indicator.cancel()
                try Task.checkCancellation()
                try await playToEnd(data)
                try Task.checkCancellation()
            }
            state = .finished
        } catch {
            if Task.isCancelled || error is CancellationError { return }
            audio = nil
            state = .failed(error.localizedDescription)
        }
    }

    private func clip(at position: Int) -> Task<Data, Error> {
        if let existing = clips[position] { return existing }
        let segment = segments[position]
        let synthesizer = self.synthesizer
        let task = Task<Data, Error> {
            switch segment {
            case .pause(let seconds):
                return SilentAudio.wav(seconds: seconds)
            case .speech(let text, let language):
                guard let synthesizer else { throw CancellationError() }
                return try await synthesizer.synthesize(text, language: language)
            }
        }
        clips[position] = task
        return task
    }

    private func prefetch(after position: Int) {
        let upcoming = segments.indices.filter { $0 > position && segments[$0].isSpeech }
        for next in upcoming.prefix(Self.prefetchCount) { _ = clip(at: next) }
    }

    private func playToEnd(_ data: Data) async throws {
        let player: AVAudioPlayer
        do {
            player = try AVAudioPlayer(data: data)
        } catch {
            throw ServiceError(message: "收到的音频无法播放")
        }
        player.delegate = self
        player.prepareToPlay()
        audio = player
        defer { if audio === player { audio = nil } }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            finishPlayback = continuation
            // 合成期间按了暂停：先不出声，等继续时再播。
            guard !isPaused else { return }
            state = .playing
            if !player.play() { complete(player, error: ServiceError(message: "没有可用的声音输出设备")) }
        }
    }

    private func complete(_ player: AVAudioPlayer, error: Error?) {
        guard audio === player, let continuation = finishPlayback else { return }
        finishPlayback = nil
        if let error { continuation.resume(throwing: error) } else { continuation.resume() }
    }
}

extension SpeechPlayer: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in complete(player, error: flag ? nil : ServiceError(message: "播放中断")) }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in complete(player, error: ServiceError(message: "收到的音频无法播放")) }
    }
}

extension SpeechSegment {
    var isSpeech: Bool {
        if case .speech = self { return true }
        return false
    }
}

enum SilentAudio {
    static func wav(seconds: Double, sampleRate: Int = 24_000) -> Data {
        let byteCount = max(1, Int(seconds * Double(sampleRate))) * 2
        var data = Data()
        func append<T: FixedWidthInteger>(_ value: T) {
            withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
        }
        data.append(contentsOf: Array("RIFF".utf8)); append(UInt32(36 + byteCount))
        data.append(contentsOf: Array("WAVEfmt ".utf8)); append(UInt32(16))
        append(UInt16(1)); append(UInt16(1))
        append(UInt32(sampleRate)); append(UInt32(sampleRate * 2))
        append(UInt16(2)); append(UInt16(16))
        data.append(contentsOf: Array("data".utf8)); append(UInt32(byteCount))
        data.append(Data(count: byteCount))
        return data
    }
}
