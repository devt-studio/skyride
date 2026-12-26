// Tests are compiled beside LaunchVoice. No microphone, speech assets or account required.
@main
enum VerifyLaunchVoice {
    @MainActor static func main() async throws {
        try await LaunchVoice.checkTranscriptEvents()
        print("PASS Korean dictation revisions, wake phrase, pause, cancellation and silence")
    }
}

extension LaunchVoice {
    @MainActor fileprivate static func checkTranscriptEvents() async throws {
        let voice = LaunchVoice { _ in }
        let input = AsyncThrowingStream<Event, Error>.makeStream()
        input.continuation.yield(.words("스카이라이드", true))
        input.continuation.yield(.words("시계 열어", false))
        input.continuation.yield(.words("계산기 열어 줘", false))
        input.continuation.yield(.stable(2))
        input.continuation.yield(.words("계산기 열어 줘", true))
        let corrected = try await voice.command(in: input)
        precondition(corrected.knownBundle == Destination.calculator.bundle)
        input.continuation.finish()

        let pause = AsyncThrowingStream<Event, Error>.makeStream()
        pause.continuation.yield(.words("스카이라이드, 시계를 켜 줘", false))
        let stable = try await voice.command(in: pause)
        precondition(stable.knownBundle == Destination.clock.bundle)
        pause.continuation.finish()

        let interrupted = AsyncThrowingStream<Event, Error>.makeStream()
        interrupted.continuation.yield(.words("계산기 열어", false))
        let pending = Task { try await voice.command(in: interrupted) }
        try await Task.sleep(for: .milliseconds(20))
        pending.cancel()
        do {
            _ = try await pending.value
            preconditionFailure("Cancellation must not launch an app")
        } catch is CancellationError {}

        let empty = AsyncThrowingStream<Event, Error>.makeStream()
        empty.continuation.yield(.words("", true))
        empty.continuation.finish(throwing: Issue.silence)
        do {
            _ = try await voice.command(in: empty)
            preconditionFailure("Silence must not launch an app")
        } catch Issue.silence {}
    }
}
