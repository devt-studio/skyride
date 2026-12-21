import Foundation
import Network

// One ordered stream per test. Both endpoints are restricted to the device loopback.
@MainActor
final class Channel {
    static let queue = DispatchQueue(label: "ai.devt.sonkkeut.channel")
    private let transport: NWConnection
    private var buffer = Data()
    private var closed = false
    var onMessage: (Packet) -> Void = { _ in }
    var onClose: () -> Void = {}

    init(_ transport: NWConnection) { self.transport = transport }

    static func parameters() -> NWParameters {
        let p = NWParameters.tcp
        p.requiredInterfaceType = .loopback
        return p
    }

    func start() {
        transport.stateUpdateHandler = { [weak self] state in
            switch state {
            case .failed, .cancelled, .waiting:
                Task { @MainActor in self?.close() }
            default: break
            }
        }
        transport.start(queue: Self.queue)
        receive()
    }

    func send(_ packet: Packet) {
        guard !closed, var data = try? JSONEncoder().encode(packet) else { return }
        data.append(10)
        transport.send(content: data, completion: .contentProcessed { [weak self] error in
            if error != nil { Task { @MainActor in self?.close() } }
        })
    }

    private func receive() {
        transport.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, end, error in
            Task { @MainActor in
                guard let self, !self.closed else { return }
                if let data { self.buffer.append(data) }
                guard self.buffer.count <= 16384 else { self.close(); return }
                while let newline = self.buffer.firstIndex(of: 10) {
                    let line = self.buffer[..<newline]
                    guard let message = try? JSONDecoder().decode(Packet.self, from: line) else {
                        self.close()
                        return
                    }
                    self.buffer.removeSubrange(...newline)
                    self.onMessage(message)
                }
                if end || error != nil { self.close() } else { self.receive() }
            }
        }
    }

    func close() {
        guard !closed else { return }
        closed = true
        transport.cancel()
        onClose()
    }
}
