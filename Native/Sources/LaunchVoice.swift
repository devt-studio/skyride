import AVFoundation
import Speech

/// One foreground command. No speech or transcripts are written to disk.
@MainActor
final class LaunchVoice {
    enum Issue: LocalizedError {
        case microphone, unavailable, download, input, silence
        var errorDescription: String? {
            switch self {
            case .microphone: "설정에서 Skyride의 마이크 접근을 허용해 주세요."
            case .unavailable: "이 iPhone에서 한국어 받아쓰기를 사용할 수 없어요. 키보드 설정에서 한국어 받아쓰기를 확인해 주세요."
            case .download: "한국어 음성 인식 파일을 준비하지 못했어요. Wi-Fi에 연결한 뒤 다시 시도해 주세요."
            case .input: "마이크를 켜지 못했어요. 통화나 다른 녹음이 끝난 뒤 다시 시도해 주세요."
            case .silence: "명령을 듣지 못했어요. ‘계산기 열어 줘’처럼 말해 주세요."
            }
        }
    }

    private let status: (String) -> Void
    init(status: @escaping (String) -> Void) { self.status = status }

    func listen() async throws -> LaunchRequest {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw Issue.microphone }
        try Task.checkCancellation()
        for attempt in 0...1 {
            do {
                let model = try await model()
                try Task.checkCancellation()
                return try await recognize(model)
            } catch let issue as Issue where issue != .input {
                throw issue
            } catch {
                try Task.checkCancellation()
                if attempt == 1 { throw error }
                status("음성 인식을 다시 준비하고 있어요.")
                try await Task.sleep(for: .milliseconds(450))
            }
        }
        throw Issue.unavailable
    }

    private func model() async throws -> any SpeechModule {
        let korean = Locale(identifier: "ko-KR")
        var options: [any SpeechModule] = []
        if let locale = await DictationTranscriber.supportedLocale(equivalentTo: korean) {
            options.append(DictationTranscriber(locale: locale, preset: .progressiveShortDictation))
        }
        if SpeechTranscriber.isAvailable,
           let locale = await SpeechTranscriber.supportedLocale(equivalentTo: korean) {
            options.append(SpeechTranscriber(locale: locale, preset: .progressiveTranscription))
        }
        var candidate: (any SpeechModule)?
        for module in options {
            try Task.checkCancellation()
            switch await AssetInventory.status(forModules: [module]) {
            case .installed: return module
            case .supported, .downloading: if candidate == nil { candidate = module }
            default: continue
            }
        }
        guard let candidate else { throw Issue.unavailable }
        try Task.checkCancellation()
        status("한국어 음성 인식 파일을 준비하고 있어요. 처음에만 시간이 걸려요.")
        do {
            let request = try await AssetInventory.assetInstallationRequest(supporting: [candidate])
            try Task.checkCancellation()
            try await request?.downloadAndInstall()
            guard await AssetInventory.status(forModules: [candidate]) == .installed else { throw Issue.download }
            return candidate
        } catch {
            try Task.checkCancellation()
            throw Issue.download
        }
    }

    private enum Event: Sendable {
        case words(String, Bool), stable(Int)
    }

    private func recognize(_ module: any SpeechModule) async throws -> LaunchRequest {
        guard let mic = AVCaptureDevice.default(for: .audio) else { throw Issue.input }
        let provider = try await CaptureInputSequenceProvider.providerWithSession(from: mic, compatibleWith: [module])
        let capture = MicrophoneSession(provider.captureSession)
        let analyzer = SpeechAnalyzer(modules: [module])
        let context = AnalysisContext()
        context.contextualStrings[.general] = ["스카이라이드", "계산기 열어 줘", "앱 실행해 줘"]
        try await analyzer.setContext(context)
        let stream = AsyncThrowingStream<Event, Error>.makeStream()
        let results = Task {
            do {
                if let dictation = module as? DictationTranscriber {
                    for try await result in dictation.results {
                        stream.continuation.yield(.words(String(result.text.characters), result.isFinal))
                    }
                } else if let speech = module as? SpeechTranscriber {
                    for try await result in speech.results {
                        stream.continuation.yield(.words(String(result.text.characters), result.isFinal))
                    }
                }
                stream.continuation.finish()
            } catch { stream.continuation.finish(throwing: error) }
        }
        let outcome: Result<LaunchRequest, Error>
        do {
            try Task.checkCancellation()
            try await analyzer.start(inputSequence: provider.analyzerInputs)
            try await capture.start()
            try Task.checkCancellation()
            status("듣고 있어요. 앱 이름과 ‘열어 줘’를 말해 주세요.")
            outcome = .success(try await command(in: stream))
        } catch { outcome = .failure(error) }
        stream.continuation.finish()
        results.cancel()
        await capture.stop()
        await analyzer.cancelAndFinishNow()
        withExtendedLifetime(provider) {}
        try Task.checkCancellation()
        return try outcome.get()
    }

    private func command(in stream: (stream: AsyncThrowingStream<Event, Error>,
                                     continuation: AsyncThrowingStream<Event, Error>.Continuation)) async throws -> LaunchRequest {
        let timeout = Task {
            try await Task.sleep(for: .seconds(30))
            stream.continuation.finish(throwing: Issue.silence)
        }
        var pending: Task<Void, Error>?
        defer { timeout.cancel(); pending?.cancel() }
        var revision = 0
        var candidate: LaunchRequest?
        for try await event in stream.stream {
            try Task.checkCancellation()
            switch event {
            case .words(let words, let final):
                let text = words.trimmed
                guard !text.isEmpty else { continue }
                status(String(text.suffix(80)))
                pending?.cancel()
                revision += 1
                candidate = LaunchRequest(spoken: text)
                guard let candidate else { continue }
                if final { return candidate }
                pending = Task { [revision] in
                    try await Task.sleep(for: .milliseconds(750))
                    stream.continuation.yield(.stable(revision))
                }
            case .stable(let index):
                if index == revision, let candidate { return candidate }
            }
        }
        try Task.checkCancellation()
        if let candidate { return candidate }
        throw Issue.input
    }
}

/// AVCaptureSession starts and stops synchronously. Serialize both away from the main actor.
private actor MicrophoneSession {
    let session: AVCaptureSession
    init(_ session: AVCaptureSession) { self.session = session }
    func start() throws {
        try Task.checkCancellation()
        session.startRunning()
        guard session.isRunning else { throw LaunchVoice.Issue.input }
    }
    func stop() {
        if session.isRunning { session.stopRunning() }
    }
}
