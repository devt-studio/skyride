import AVFoundation
import Speech

@MainActor
final class Voice {
    private let engine = AVAudioEngine()
    private let speech = SFSpeechRecognizer(locale: Locale(identifier: "ko-KR"))
    private let speaker = AVSpeechSynthesizer()
    private var task: SFSpeechRecognitionTask?
    private var pending: Task<Void, Never>?
    private var limit: Task<Void, Never>?
    private var turn = UUID()
    private var session = UUID()
    private var installed = false
    var onText: (String) -> Void = { _ in }
    var onFailure: (String) -> Void = { _ in }
    var onPartial: (String) -> Void = { _ in }
    private(set) var active = false

    func start() async {
        stop()
        let token = session
        guard speech?.supportsOnDeviceRecognition == true else {
            onFailure("한국어 기기 내 음성 인식을 사용할 수 없어요. 글자로 명령해 주세요.")
            return
        }
        let permission: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard token == session else { return }
        guard permission == .authorized, await AVAudioApplication.requestRecordPermission() else {
            onFailure("설정에서 마이크와 음성 인식을 허용해 주세요.")
            return
        }
        guard token == session else { return }
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try audio.setActive(true)
            active = true
            try listen()
            limit = Task { [weak self] in
                try? await Task.sleep(for: .seconds(600))
                guard !Task.isCancelled, let self, self.session == token else { return }
                self.stop()
                self.onFailure("10분이 지나 듣기를 마쳤어요.")
            }
        } catch { fail() }
    }

    private func listen() throws {
        guard let speech, speech.isAvailable, active else { fail(); return }
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { fail(); return }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.contextualStrings = ["스카이라이드", "Skyride", "화면 읽어 줘", "눌러 줘", "입력", "검색", "계산기 열어 줘"]
        if #available(iOS 27, *) {
            try input.installAudioTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(AVAudioPCMBuffer(copying: buffer))
            }
        } else {
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                request.append(buffer)
            }
        }
        installed = true
        engine.prepare()
        try engine.start()
        let id = turn
        task = speech.recognitionTask(with: request) { [weak self] result, error in
            let raw = result?.bestTranscription.formattedString ?? ""
            let isFinal = result?.isFinal == true
            Task { @MainActor in
                guard let self, self.active, self.turn == id else { return }
                guard error == nil else { self.fail(); return }
                self.pending?.cancel()
                let text = raw.trimmed
                self.onPartial(String(text.suffix(70)))
                self.pending = Task { [weak self] in
                    if !isFinal { try? await Task.sleep(for: .milliseconds(1150)) }
                    guard !Task.isCancelled, let self, self.turn == id else { return }
                    self.pause()
                    if let start = ["스카이라이드야", "스카이라이드", "스카이 라이드", "Skyride", "Sky Ride"].first(where: { text.lowercased().hasPrefix($0.lowercased()) }) {
                        let line = String(text.dropFirst(start.count)).trimmingCharacters(in: .punctuationCharacters.union(.whitespaces))
                        if ["멈춰", "그만", "듣기종료", "종료"].contains(line.key) {
                            self.stop()
                            self.onFailure("듣기를 마쳤어요.")
                            return
                        }
                        self.onText(line)
                    } else { self.resume() }
                }
            }
        }
    }

    func silence() {
        guard speaker.isSpeaking else { return }
        speaker.stopSpeaking(at: .immediate)
    }

    func speak(_ text: String) {
        pause()
        speaker.stopSpeaking(at: .immediate)
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = .init(language: "ko-KR")
        speaker.speak(utterance)
        guard active else { return }
        let id = turn
        pending = Task { [weak self] in
            repeat { try? await Task.sleep(for: .milliseconds(200)) }
            while self?.speaker.isSpeaking == true && !Task.isCancelled
            guard !Task.isCancelled, let self, self.turn == id else { return }
            self.resume()
        }
    }

    func resume() {
        guard active && !installed && !speaker.isSpeaking else { return }
        onPartial("")
        do { try listen() } catch { fail() }
    }

    private func fail() {
        stop()
        onFailure("음성 인식이 중단됐어요. 듣기를 다시 켜거나 글자로 입력해 주세요.")
    }
    private func pause() {
        turn = UUID()
        pending?.cancel()
        if installed {
            engine.stop()
            engine.inputNode.removeTap(onBus: 0)
            installed = false
        }
        task?.cancel()
        task = nil
    }
    func stop() {
        session = UUID()
        limit?.cancel()
        pause()
        speaker.stopSpeaking(at: .immediate)
        if active { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
        active = false
    }
}
