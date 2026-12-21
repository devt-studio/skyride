// Adapted from Joyride ChatLogin (MIT). Only the request that owns this random
// state can finish the login. Never send the authorization code to a URL scheme.
import Foundation
import Network

@MainActor final class LoopbackLogin {
    static let callback = "http://127.0.0.1:1455/auth/callback"
    static let cancelled = ControlIssue("로그인을 취소했어요.")
    private var listener: NWListener?
    private var waiting: CheckedContinuation<String, Error>?
    private var sockets: [UUID: NWConnection] = [:]
    private var timer: Task<Void,Never>?
    private var challenge = ""
    private var returning = false

    static func callbackResult(_ request: String, state: String) -> Result<String, Error>? {
        guard request.utf8.count <= 16384, !state.isEmpty else { return nil }
        let lines = request.components(separatedBy: "\r\n")
        let line = (lines.first ?? "").split(separator:" ")
        let hosts = lines.filter { $0.lowercased().hasPrefix("host:") }
        guard line.count == 3, line[0] == "GET", line[1].hasPrefix("/auth/callback?"),
              line[2] == "HTTP/1.1" || line[2] == "HTTP/1.0",
              hosts.count == 1, String(hosts[0].dropFirst(5)).trimmed == "127.0.0.1:1455",
              let url = URLComponents(string: String(line[1])), url.fragment == nil,
              let items = url.queryItems, items.filter({ $0.name == "state" }).map(\.value) == [state] else { return nil }
        let codes = items.filter { $0.name == "code" }
        guard !items.contains(where: { $0.name == "error" }), codes.count == 1,
              let code = codes[0].value, !code.trimmed.isEmpty else { return .failure(cancelled) }
        return .success(code)
    }

    func receive(state: String, ready: @escaping () -> Void) async throws -> String {
        try Task.checkCancellation()
        guard waiting == nil, listener == nil else { throw Self.cancelled }
        let params = NWParameters.tcp
        params.requiredInterfaceType = .loopback
        params.requiredLocalEndpoint = .hostPort(host:"127.0.0.1",port:1455)
        let server = try NWListener(using: params)
        challenge = state
        listener = server
        returning = false
        return try await withCheckedThrowingContinuation { continuation in
            waiting = continuation
            timer = Task { [weak self] in
                try? await Task.sleep(for: .seconds(170))
                guard !Task.isCancelled else { return }
                self?.finish(.failure(ControlIssue("로그인 대기 시간이 지났어요.")))
            }
            server.stateUpdateHandler = { [weak self] status in
                Task { @MainActor in
                    guard let self, self.waiting != nil else { return }
                    switch status {
                    case .ready: ready()
                    case .failed, .waiting: self.finish(.failure(ControlIssue("기기 내 로그인 포트를 열지 못했어요.")))
                    default: break
                    }
                }
            }
            server.newConnectionHandler = { [weak self] connection in
                Task { @MainActor in
                    guard let self, self.waiting != nil, self.sockets.count < 6, !self.returning else {
                        connection.cancel(); return
                    }
                    let id = UUID()
                    self.sockets[id] = connection
                    connection.start(queue: .main)
                    self.read(id, Data())
                    Task { @MainActor [weak self] in
                        try? await Task.sleep(for: .seconds(4))
                        self?.sockets.removeValue(forKey: id)?.cancel()
                    }
                }
            }
            server.start(queue:.main)
        }
    }

    private func read(_ id: UUID, _ prior: Data) {
        guard let connection = sockets[id] else { return }
        connection.receive(minimumIncompleteLength:1, maximumLength:4096) { [weak self] part, _, done, error in
            Task { @MainActor in
                guard let self, self.waiting != nil, !self.returning else { connection.cancel(); return }
                let data = prior + (part ?? Data())
                if data.count < 16384 && data.range(of: Data("\r\n\r\n".utf8)) == nil && !done && error == nil {
                    self.read(id, data)
                    return
                }
                guard data.count <= 16384, let raw = String(data:data, encoding:.utf8),
                      let result = Self.callbackResult(raw, state:self.challenge) else {
                    self.sockets.removeValue(forKey:id)?.cancel()
                    return
                }
                self.returning = true
                let text = "HTTP/1.1 302 Found\r\nLocation: skyride://complete\r\nCache-Control: no-store\r\nReferrer-Policy: no-referrer\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
                connection.send(content:Data(text.utf8),completion:.contentProcessed { _ in
                    Task { @MainActor in self.finish(result) }
                })
            }
        }
    }
    func cancel() { finish(.failure(Self.cancelled)) }
    private func finish(_ result: Result<String,Error>) {
        timer?.cancel()
        timer = nil
        listener?.cancel()
        listener = nil
        sockets.values.forEach { $0.cancel() }
        sockets.removeAll()
        challenge = ""
        let pending = waiting
        waiting = nil
        pending?.resume(with: result)
    }
}
