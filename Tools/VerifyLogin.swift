import Foundation

/// Only a synthetic callback, entirely inside the iOS simulator. No account.
@main enum VerifyLogin {
    @MainActor static func check() async throws {
        let state = UUID().uuidString
        func valid(_ target: String, host: String = "127.0.0.1:1455") -> Bool {
            let request = "GET /auth/callback?\(target) HTTP/1.1\r\nHost: \(host)\r\n\r\n"
            guard case .success = LoopbackLogin.callbackResult(request, state: state) else { return false }
            return true
        }
        precondition(!valid("state=bad&code=fixture"))
        precondition(!valid("state=\(state)&state=other&code=fixture"))
        precondition(!valid("state=\(state)&code=fixture&error=denied"))
        precondition(!valid("state=\(state)&code=fixture",host:"example.invalid"))
        let listener = LoopbackLogin()
        let client = URLSession(configuration: .ephemeral, delegate: DirectHTTPS(), delegateQueue:nil)
        defer { client.invalidateAndCancel() }
        let result = try await listener.receive(state: state) {
            Task { @MainActor in
                do {
                    let local = URL(string: LoopbackLogin.callback + "?code=fixture&state=" + state)!
                    let (body, response) = try await client.data(from:local)
                    let http = response as? HTTPURLResponse
                    precondition(http?.statusCode == 302 && http?.value(forHTTPHeaderField:"Location") == "skyride://complete")
                    precondition(body.isEmpty)
                    checked = true
                } catch { print("Local HTTP callback failed"); listener.cancel() }
            }
        }
        for _ in 0..<30 where !checked { try await Task.sleep(for: .milliseconds(20)) }
        guard result == "fixture", checked else { throw LoopbackLogin.cancelled }
        print("PASS isolated callback, state, host, denial and redirect without secrets")
    }
    @MainActor private static var checked = false
    static func main() async {
        do { try await check() }
        catch { print("Local callback failure", error.localizedDescription); exit(1) }
    }
}
