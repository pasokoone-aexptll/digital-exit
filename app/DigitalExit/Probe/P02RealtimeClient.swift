import Foundation

// spec/03 §1-10。P-02 の検証専用。
enum P02Timing {
    static let reconnectSeconds = [1, 2, 5, 10]
    static let heartbeatSeconds = 25
    static let timeoutSeconds = 12
    static func retrySeconds(_ attempt: Int) -> Int {
        reconnectSeconds[min(max(attempt, 0), reconnectSeconds.count - 1)]
    }
}

actor P02RealtimeClient {
    enum Event: Sendable, Equatable {
        case joined, rejected, changed, heartbeatAcknowledged
        case retry(Int)
    }
    nonisolated let events: AsyncStream<Event>
    private let continuation: AsyncStream<Event>.Continuation
    private let url: URL
    private let topic: String
    private var token: String?
    private var socket: URLSessionWebSocketTask?
    private var worker: Task<Void, Never>?
    private var reference = 0
    private var heartbeatReference: String?

    init(url: URL, topic: String, token: String?) {
        self.url = url
        self.topic = "realtime:" + topic
        self.token = token
        (events, continuation) = AsyncStream.makeStream()
    }

    func start() {
        guard worker == nil else { return }
        worker = Task { await run() }
    }

    func stop() {
        worker?.cancel()
        socket?.cancel(with: .goingAway, reason: nil)
        continuation.finish()
    }

    func updateAccessToken(_ token: String) async throws {
        self.token = token
        guard let socket else { throw URLError(.notConnectedToInternet) }
        _ = try await send(socket, topic: topic, event: "access_token", payload: ["access_token": token])
    }

    private func send(_ socket: URLSessionWebSocketTask, topic: String, event: String,
                      payload: [String: Any]) async throws -> String {
        reference += 1
        let ref = String(reference)
        let data = try JSONSerialization.data(withJSONObject: [
            "topic": topic, "event": event, "payload": payload, "ref": ref
        ])
        if event == "heartbeat" { heartbeatReference = ref }
        try await socket.send(.string(String(decoding: data, as: UTF8.self)))
        return ref
    }

    private func run() async {
        var attempt = 0
        while !Task.isCancelled {
            let connection = URLSession.shared.webSocketTask(with: url)
            socket = connection
            heartbeatReference = nil
            connection.resume()
            let joinTimeout = Task {
                try? await Task.sleep(for: .seconds(P02Timing.timeoutSeconds))
                if !Task.isCancelled { connection.cancel(with: .goingAway, reason: nil) }
            }
            var heartbeat: Task<Void, Never>?
            do {
                var payload: [String: Any] = ["config": [
                    "broadcast": ["ack": false, "self": false],
                    "presence": ["enabled": false], "postgres_changes": [], "private": true
                ]]
                if let token { payload["access_token"] = token }
                let joinRef = try await send(connection, topic: topic, event: "phx_join", payload: payload)
                while !Task.isCancelled {
                    let message = try await connection.receive()
                    let data: Data
                    switch message {
                    case .string(let text): data = Data(text.utf8)
                    case .data(let bytes): data = bytes
                    @unknown default: continue
                    }
                    guard let envelope = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
                          let event = envelope["event"] as? String,
                          let receivedTopic = envelope["topic"] as? String,
                          let body = envelope["payload"] as? [String: Any] else { continue }
                    let ref = envelope["ref"] as? String
                    if event == "phx_reply", receivedTopic == topic, ref == joinRef {
                        joinTimeout.cancel()
                        guard body["status"] as? String == "ok" else {
                            continuation.yield(.rejected)
                            connection.cancel(with: .normalClosure, reason: nil)
                            continuation.finish()
                            return
                        }
                        attempt = 0
                        continuation.yield(.joined)
                        heartbeat = Task { await self.heartbeats(connection) }
                    } else if event == "phx_reply", receivedTopic == "phoenix",
                              ref == heartbeatReference, body["status"] as? String == "ok" {
                        heartbeatReference = nil
                        continuation.yield(.heartbeatAcknowledged)
                    } else if event == "broadcast", receivedTopic == topic, Self.isChanged(body) {
                        continuation.yield(.changed)
                    } else if receivedTopic == topic && (event == "phx_error" || event == "phx_close") {
                        throw URLError(.networkConnectionLost)
                    }
                }
            } catch { /* 接続の失敗は下の同じ間隔で再試行する。 */ }
            joinTimeout.cancel()
            heartbeat?.cancel()
            connection.cancel(with: .goingAway, reason: nil)
            guard !Task.isCancelled else { break }
            let delay = P02Timing.retrySeconds(attempt)
            continuation.yield(.retry(delay))
            attempt += 1
            do { try await Task.sleep(for: .seconds(delay)) } catch { break }
        }
    }

    private func heartbeats(_ connection: URLSessionWebSocketTask) async {
        do {
            try await Task.sleep(for: .seconds(P02Timing.heartbeatSeconds))
            while !Task.isCancelled {
                _ = try await send(connection, topic: "phoenix", event: "heartbeat", payload: [:])
                try await Task.sleep(for: .seconds(P02Timing.timeoutSeconds))
                if heartbeatReference != nil { throw URLError(.timedOut) }
                try await Task.sleep(for: .seconds(P02Timing.heartbeatSeconds - P02Timing.timeoutSeconds))
            }
        } catch {
            if !Task.isCancelled { connection.cancel(with: .goingAway, reason: nil) }
        }
    }

    static func isChanged(_ body: [String: Any]) -> Bool {
        guard body["type"] as? String == "broadcast", body["event"] as? String == "changed",
              let payload = body["payload"] as? [String: Any],
              payload["type"] as? String == "changed", payload["what"] as? String == "chat" else { return false }
        return true
    }
}
