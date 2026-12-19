//
//  LocalUltraServer.swift
//  Cue StudioUITests
//

import Foundation
import Network

/// Cue's server's place in a UI test (`-uiTestUltraServer <port>`): it runs in the test, on this Mac only, starts answering each Ultra AI call
/// as Claude streams and never finishes it, until the test cuts the connections. Nothing leaves the Mac and nothing is paid for.
nonisolated final class LocalUltraServer: @unchecked Sendable {
    /// What the server does runs here, and so does every read of its state.
    private let queue = DispatchQueue(label: "studio.cue.tests.ultra")
    private let listener: NWListener
    private var connections: [NWConnection] = []
    private var writing = 0
    private var allowanceReply = #"{"metering":"off"}"#

    init() throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(.loopback), port: .any)
        listener = try NWListener(using: parameters)
        listener.newConnectionHandler = { [weak self] connection in self?.take(connection) }
    }

    /// Starts listening; the port the app calls, nil when it couldn't start.
    func start() -> UInt16? {
        let ready = DispatchSemaphore(value: 0)
        listener.stateUpdateHandler = { state in
            if case .ready = state { ready.signal() }
        }
        listener.start(queue: queue)
        guard ready.wait(timeout: .now() + 10) == .success else { return nil }
        return listener.port?.rawValue
    }

    /// How many calls for a script came in (each one would have been paid for).
    var calls: Int { queue.sync { writing } }

    /// What it answers when Cue asks what the creator has left (`{"action": "allowance"}`): a server that counts nothing, unless the test
    /// gives a count.
    var allowance: String {
        get { queue.sync { allowanceReply } }
        set { queue.sync { allowanceReply = newValue } }
    }

    /// Drops every connection with its answer unfinished, as a connection iOS takes from a suspended app ends.
    func cut() {
        queue.sync {
            connections.forEach { $0.forceCancel() }
            connections = []
        }
    }

    func stop() {
        cut()
        listener.cancel()
    }

    private func take(_ connection: NWConnection) {
        connections.append(connection)
        connection.start(queue: queue)
        read(connection, so: Data())
    }

    /// Reads until the request's JSON is whole, then begins the answer.
    private func read(_ connection: NWConnection, so far: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { [weak self] data, _, isComplete, error in
            guard let self, let data, error == nil else { return }
            let all = far + data
            let end = all.range(of: Data("\r\n\r\n".utf8))?.upperBound
            guard let end, let body = try? JSONSerialization.jsonObject(with: all[end...]) as? [String: Any] else {
                if !isComplete { read(connection, so: all) }
                return
            }
            if body["action"] != nil {
                answer(connection, type: "application/json", allowanceReply, finishing: true)
                // The next call comes on the same connection.
                read(connection, so: Data())
            } else {
                writing += 1
                let events = #"data: {"type":"message_start","message":{"model":"claude-test"}}"# + "\n\n"
                    + #"data: {"type":"content_block_delta","delta":{"type":"text_delta","text":"The first words of a draft "}}"# + "\n\n"
                answer(connection, type: "text/event-stream", events, finishing: false)
            }
        }
    }

    private func answer(_ connection: NWConnection, type: String, _ text: String, finishing: Bool) {
        var reply = "HTTP/1.1 200 OK\r\nContent-Type: \(type)\r\nTransfer-Encoding: chunked\r\n\r\n"
        reply += String(text.utf8.count, radix: 16) + "\r\n" + text + "\r\n"
        if finishing { reply += "0\r\n\r\n" }
        connection.send(content: Data(reply.utf8), completion: .contentProcessed { _ in })
    }
}
