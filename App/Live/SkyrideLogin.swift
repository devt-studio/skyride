// iOS adaptation of Joyride's public-client browser flow. See Joyride-License.txt.
// Login is explicitly initiated on this device. No existing account storage is read.
import AuthenticationServices
import CryptoKit
import Security

@MainActor final class SkyrideLogin: NSObject, ASWebAuthenticationPresentationContextProviding {
    private static let issuer = "https://auth.openai.com"
    private static let client = "app_EMoamEEZ73f0CkXaXp7hrann"
    private let loopback = LoopbackLogin()
    private var browser: ASWebAuthenticationSession?
    private var window: UIWindow?
    private var awaitingReturn = false

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        window ?? ASPresentationAnchor()
    }
    func cancel() {
        loopback.cancel()
        browser?.cancel()
        browser = nil
        awaitingReturn = false
    }
    private static func random() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw ControlIssue("로그인 준비에 실패했어요.")
        }
        return Data(bytes).web64
    }
    private func open(_ url: URL) {
        let session = ASWebAuthenticationSession(url: url, callbackURLScheme: "skyride") { [weak self] callback, _ in
            Task { @MainActor in
                if callback?.absoluteString != "skyride://complete" { self?.loopback.cancel() }
                self?.awaitingReturn = false
            }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = true
        browser = session
        awaitingReturn = true
        if !session.start() { cancel() }
    }

    func authorize() async throws -> LiveGrant {
        let state = try Self.random(), verifier = try Self.random()
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).web64
        let redirect = LoopbackLogin.callback
        var url = URLComponents(string: Self.issuer + "/oauth/authorize")!
        let query = ["client_id": Self.client, "response_type": "code", "redirect_uri": redirect,
                     "scope":"openid profile email offline_access", "code_challenge":challenge,
                     "code_challenge_method":"S256","state":state,"id_token_add_organizations":"true",
                     "codex_cli_simplified_flow":"true","originator":"skyride"]
        url.queryItems = query.map { URLQueryItem(name:$0.key,value:$0.value) }
        window = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
        guard let login = url.url, window != nil else { throw LoopbackLogin.cancelled }
        defer { cancel(); window = nil }
        let code = try await loopback.receive(state: state) { [weak self] in self?.open(login) }
        // The local listener is already closed. The custom scheme never carries a code.
        for _ in 0..<60 where awaitingReturn { try await Task.sleep(for: .milliseconds(50)) }
        try Task.checkCancellation()
        if awaitingReturn { browser?.cancel() }
        var form = URLComponents()
        form.queryItems = ["grant_type":"authorization_code","client_id":Self.client,"redirect_uri":redirect,
                           "code_verifier":verifier,"code":code].map { URLQueryItem(name:$0.key, value:$0.value) }
        var request = URLRequest(url: URL(string:Self.issuer + "/oauth/token")!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField:"Content-Type")
        request.httpBody = form.percentEncodedQuery?.replacingOccurrences(of:"+", with:"%2B").data(using:.utf8)
        // Keep only the short-lived bearer in memory. Do not import or retain a refresh token.
        return try LiveGrant(reply: await DirectHTTPS.request(request))
    }
}

private extension Data {
    var web64: String {
        base64EncodedString().replacingOccurrences(of: "=", with: "").replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
    }
}
