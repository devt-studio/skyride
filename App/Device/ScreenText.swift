import Foundation
import Vision

enum ScreenText {
    static func recognize(_ data: Data) async throws -> String {
        try Task.checkCancellation()
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        let available = try request.supportedRecognitionLanguages()
        request.recognitionLanguages = ["ko-KR", "en-US"].filter(available.contains)
        request.usesLanguageCorrection = true
        try VNImageRequestHandler(data: data).perform([request])
        try Task.checkCancellation()
        let lines = (request.results ?? []).compactMap { item -> String? in
            guard let hit = item.topCandidates(1).first, hit.confidence >= 0.45 else { return nil }
            return hit.string
        }
        guard !lines.isEmpty else { throw ControlIssue("화면에서 읽을 수 있는 글자를 찾지 못했어요.") }
        return String(lines.prefix(30).joined(separator: "\n").prefix(600))
    }
}
