import XCTest
import Network

@MainActor
final class Session {
    private let secret = UUID()
    private var channel: Channel?
    private var listener: NWListener?
    private(set) var ready = false
    private(set) var ended = false
    private(set) var completed = 0
    private var busy = false
    private var expires: Task<Void, Never>?

    func launch() async throws -> XCUIApplication {
        let parameters = Channel.parameters()
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let server = try NWListener(using: parameters)
        listener = server
        server.newConnectionHandler = { [weak self] connection in
            Task { @MainActor in self?.accept(connection) }
        }
        server.start(queue: Channel.queue)
        for _ in 0..<80 where (server.port?.rawValue ?? 0) == 0 { try await Task.sleep(for: .milliseconds(50)) }
        let port = try XCTUnwrap(server.port.flatMap { $0.rawValue == 0 ? nil : $0 })
        let client = XCUIApplication()
        client.launchEnvironment["SONKKEUT_PORT"] = String(port.rawValue)
        client.launchEnvironment["SONKKEUT_SESSION"] = secret.uuidString
        client.launch()
        for _ in 0..<100 where !ready && !ended { try await Task.sleep(for: .milliseconds(60)) }
        guard ready else { throw SessionFailure.clientUnavailable }
        return client
    }

    private func accept(_ connection: NWConnection) {
        guard channel == nil, !ended else { connection.cancel(); return }
        let link = Channel(connection)
        channel = link
        link.onClose = { [weak self] in
            guard let self else { return }
            self.channel = nil
            if self.ready { self.stop() }
        }
        link.onMessage = { [weak self, weak link] packet in
            guard let self, let link, self.channel === link, !self.ended else { return }
            if !self.ready {
                guard case .hello(let key) = packet, key == self.secret else { link.close(); return }
                self.ready = true
                self.listener?.cancel()
                self.listener = nil
                self.expires?.cancel()
                link.send(.ready)
                return
            }
            switch packet {
            case .run(let order), .follow(let order):
                guard !self.busy else { return }
                let activate: Bool
                if case .run = packet { activate = true } else { activate = false }
                self.busy = true
                let result = Driver.perform(order, activate: activate)
                #if targetEnvironment(simulator)
                if case .result(let reason, false) = result { print("Driver stopped: " + reason) }
                if case .items(let labels) = result { print("Visible items: \(labels.count)") }
                #endif
                link.send(result)
                self.completed += 1
                self.busy = false
            case .finish: self.stop()
            default: break
            }
        }
        expires = Task { [weak self, weak link] in
            try? await Task.sleep(for: .seconds(3))
            if self?.ready == false { link?.close() }
        }
        link.start()
    }

    func stop() {
        guard !ended else { return }
        ended = true
        expires?.cancel()
        listener?.cancel()
        channel?.close()
    }
    enum SessionFailure: Error { case clientUnavailable }
}

final class ControlTests: XCTestCase {
    @MainActor
    func testSession() async throws {
        let session = Session()
        defer { session.stop() }
        _ = try await session.launch()
        let expiry = ContinuousClock.now.advanced(by: .seconds(3600))
        while !session.ended && .now < expiry { try await Task.sleep(for: .milliseconds(500)) }
    }
}
