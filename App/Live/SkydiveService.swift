import Foundation

/// HTTPS only. The bearer is restricted to the ChatGPT Skydive signaling request.
/// Never retry a session offer and never follow redirects with credentials.
final class DirectHTTPS: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    static func request(_ request: URLRequest, limit: Int = 131_072) async throws -> Fields {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpShouldSetCookies = false
        cfg.httpCookieStorage = nil
        cfg.urlCredentialStorage = nil
        cfg.urlCache = nil
        cfg.timeoutIntervalForResource = 18
        let session = URLSession(configuration: cfg, delegate: DirectHTTPS(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (body, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ControlIssue("서버 응답을 확인할 수 없어요.") }
        switch http.statusCode {
        case 200..<300: break
        case 401, 403: throw LiveIssue.access
        case 400, 429:
            if body.count <= 8192, let fields = try? JSONDecoder().decode(JSONValue.self, from: body),
               let reason = LiveIssue.classify(fields) { throw reason }
            if http.statusCode == 429 { throw LiveIssue.busy }
            throw ControlIssue("서버가 요청 형식을 수락하지 않았어요. 로그인 또는 비공식 세션과 호환되지 않을 수 있어요.")
        default: throw ControlIssue("서버가 요청을 수락하지 않았어요. HTTP \(http.statusCode)")
        }
        guard body.count <= limit, let object = try? JSONDecoder().decode(Fields.self, from: body) else {
            throw ControlIssue("지원하는 응답 형식이 아니에요.")
        }
        return object
    }
}

struct LiveGrant {
    let token: String
    let workspace: String?
    init(reply: Fields) throws {
        guard let token = reply["access_token"]?.stringValue, !token.isEmpty, token.utf8.count <= 32768,
              token.unicodeScalars.allSatisfy({ $0.value > 32 && $0.value < 127 }),
              reply["token_type"] == nil || reply["token_type"]?.stringValue?.lowercased() == "bearer"
        else { throw ControlIssue("로그인 응답에 사용할 수 있는 접근 권한이 없어요.") }
        self.token = token
        workspace = Self.hint(token) ?? reply["id_token"]?.stringValue.flatMap(Self.hint)
    }
    // Workspace hint only. The service decides whether the user has access.
    private static func hint(_ text: String) -> String? {
        let parts = text.components(separatedBy: ".")
        guard parts.count == 3 else { return nil }
        var data = parts[1].replacingOccurrences(of:"-", with:"+").replacingOccurrences(of:"_", with:"/")
        data += String(repeating:"=",count:(4-data.count%4)%4)
        guard let bytes = Data(base64Encoded:data),
              let fields = try? JSONDecoder().decode(Fields.self,from:bytes),
              let account = fields["https://api.openai.com/auth"]?["chatgpt_account_id"]?.stringValue,
              (1...128).contains(account.count),
              account.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        else { return nil }
        return account
    }
}

enum SkydiveService {
    struct Answer { let id: String; let sdp: String }

    static func offer(_ sdp: String) -> Fields {
        // Joyride uses the desktop command profile. Identify the iOS port in User-Agent.
        let computer: JSONValue = [
            "platform":"macos", "reasoning_effort":"low", "command_extensions": .array(["hangup"]),
            "timing":["sleep_mode":"relative","client_monotonic":true,"client_action_freshness":true],
            "keyboard":["keys":.array([]),"symbolic_hotkeys":.array([])],
            "drawing":["supported":.array([])], "previews":.array([])
        ]
        return [
            "session":["type":"skydive","computer":computer,"input":.array([])],
            "transport":["type":"webrtc","dcid":0,"sdp":.string(sdp)]
        ]
    }

    static func parse(_ response: Fields) throws -> Answer {
        guard let id = response["session"]?["id"]?.stringValue, !id.trimmed.isEmpty, id.count <= 256,
              let transport = response["transport"], transport["type"] == "webrtc",
              transport["dcid"] == nil || transport["dcid"] == 0,
              let remote = transport["sdp"]?.stringValue, remote.hasPrefix("v=0"),
              remote.contains("m=video "), remote.contains("m=audio "), remote.contains("m=application ")
        else { throw ControlIssue("Skydive의 실시간 미디어 응답을 확인할 수 없어요.") }
        return Answer(id: id, sdp: remote)
    }

    static func exchange(sdp: String, bearer: LiveGrant) async throws -> Answer {
        guard sdp.contains("H264/") && sdp.contains("m=audio ") else {
            throw ControlIssue("실시간 음성 또는 H.264 화면 공유를 준비하지 못했어요.")
        }
        var request = URLRequest(url: URL(string: "https://chatgpt.com/realtime/sd")!)
        request.httpMethod = "POST"
        request.setValue("Bearer " + bearer.token, forHTTPHeaderField: "Authorization")
        if let workspace = bearer.workspace { request.setValue(workspace, forHTTPHeaderField:"ChatGPT-Account-Id") }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Skyride-iOS/0.4", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONEncoder().encode(offer(sdp))
        return try parse(await DirectHTTPS.request(request))
    }
}
