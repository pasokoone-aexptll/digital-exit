import Foundation
import Testing
@testable import DigitalExit

private actor P02Events {
    var values: [P02RealtimeClient.Event] = []
    func append(_ value: P02RealtimeClient.Event) { values.append(value) }
    func count(_ value: P02RealtimeClient.Event) -> Int { values.filter { $0 == value }.count }
}

struct P02RealtimeTests {
    @Test func retrySchedule() {
        #expect((0..<8).map(P02Timing.retrySeconds) == P02Timing.reconnectSeconds + Array(repeating: P02Timing.reconnectSeconds.last!, count: 4))
        #expect(P02Timing.reconnectSeconds == [1, 2, 5, 10])
        #expect(P02Timing.heartbeatSeconds == 25)
    }

    @Test func malformedSignalsAreIgnored() {
        #expect(!P02RealtimeClient.isChanged([:]))
        #expect(!P02RealtimeClient.isChanged(["type": "broadcast", "event": "changed", "payload": ["type": "changed", "what": "unknown"]]))
        #expect(!P02RealtimeClient.isChanged(["type": "broadcast", "event": "changed", "payload": ["type": "invalid", "what": "chat"]]))
        // realtime.send が追加する id はアプリに渡さない。
        #expect(P02RealtimeClient.isChanged(["type": "broadcast", "event": "changed", "payload": ["type": "changed", "what": "chat", "id": UUID().uuidString]]))
        #expect(P02RealtimeClient.isChanged(["type": "broadcast", "event": "changed", "payload": ["type": "changed", "what": "chat"]]))
    }

    // 環境がない場合も失敗させる。scripts/p02-test.py 経由で実行する。
    @Test func localPrivateBroadcastAndServerReconnect() async throws {
        let env = ProcessInfo.processInfo.environment
        let api = try #require(env["P02_API_URL"])
        let anon = try #require(env["P02_ANON_KEY"])
        let service = try #require(env["P02_SERVICE_ROLE_KEY"])
        let control = try #require(env["P02_CONTROL_URL"])
        let topic = "p02:" + UUID().uuidString
        let member = try await createUser(api: api, anon: anon, service: service)
        let outsider: User
        do { outsider = try await createUser(api: api, anon: anon, service: service) }
        catch { try? await deleteUser(member.id, api: api, service: service); throw error }
        do {
            _ = try await request(api + "/rest/v1/p02_members", key: service, token: service,
                                  body: ["user_id": member.id, "topic": topic])
            var components = try #require(URLComponents(string: api))
            components.scheme = "ws"
            components.path = "/realtime/v1/websocket"
            components.queryItems = [URLQueryItem(name: "apikey", value: anon), URLQueryItem(name: "vsn", value: "1.0.0")]
            let url = try #require(components.url)
            for token in [nil, outsider.token] as [String?] {
                let denied = P02RealtimeClient(url: url, topic: topic, token: token)
                let events = P02Events()
                let reader = Task { for await event in denied.events { await events.append(event) } }
                await denied.start()
                do { try await wait(events, for: .rejected) }
                catch { await denied.stop(); reader.cancel(); throw error }
                #expect(await events.count(.joined) == 0)
                await denied.stop()
                reader.cancel()
            }
            let client = P02RealtimeClient(url: url, topic: topic, token: member.token)
            let events = P02Events()
            let reader = Task { for await event in client.events { await events.append(event) } }
            await client.start()
            do {
                try await wait(events, for: .joined)
                _ = try await request(api + "/rest/v1/rpc/p02_send", key: service, token: service, body: ["topic": topic])
                try await wait(events, for: .changed)
                try await client.updateAccessToken(member.token)
                try await wait(events, for: .heartbeatAcknowledged, seconds: P02Timing.heartbeatSeconds + P02Timing.timeoutSeconds)
                #expect(await events.count(.joined) == 1)
                #expect(await events.count(.retry(P02Timing.retrySeconds(0))) == 0)
                _ = try await request(control + "/restart", key: "", token: "", body: [:], timeout: 60)
                try await wait(events, for: .retry(P02Timing.retrySeconds(0)))
                try await wait(events, for: .joined, count: 2, seconds: 90)
                _ = try await request(api + "/rest/v1/rpc/p02_send", key: service, token: service, body: ["topic": topic])
                try await wait(events, for: .changed, count: 2)
                await client.stop()
                reader.cancel()
            } catch {
                await client.stop()
                reader.cancel()
                throw error
            }
        } catch {
            try? await deleteUser(member.id, api: api, service: service)
            try? await deleteUser(outsider.id, api: api, service: service)
            throw error
        }
        try await deleteUser(member.id, api: api, service: service)
        try await deleteUser(outsider.id, api: api, service: service)
    }

    private func wait(_ events: P02Events, for value: P02RealtimeClient.Event, count: Int = 1,
                      seconds: Int = P02Timing.timeoutSeconds) async throws {
        let deadline = ContinuousClock.now + .seconds(seconds)
        while await events.count(value) < count {
            guard ContinuousClock.now < deadline else { throw P02Failure.eventTimeout(value) }
            try await Task.sleep(for: .milliseconds(50))
        }
    }

    private struct User { let id: String; let token: String }
    private func createUser(api: String, anon: String, service: String) async throws -> User {
        let email = "p02-\(UUID().uuidString.lowercased())@example.test"
        let password = UUID().uuidString + UUID().uuidString
        let created = try await request(api + "/auth/v1/admin/users", key: service, token: service,
                                        body: ["email": email, "password": password, "email_confirm": true])
        let id = try #require(created["id"] as? String)
        do {
            let login = try await request(api + "/auth/v1/token?grant_type=password", key: anon, token: anon,
                                          body: ["email": email, "password": password])
            return User(id: id, token: try #require(login["access_token"] as? String))
        } catch { try? await deleteUser(id, api: api, service: service); throw error }
    }

    private func deleteUser(_ id: String, api: String, service: String) async throws {
        _ = try await request(api + "/auth/v1/admin/users/" + id, key: service, token: service, body: [:], method: "DELETE")
    }

    private func request(_ address: String, key: String, token: String, body: [String: Any],
                         method: String = "POST", timeout: Double = Double(P02Timing.timeoutSeconds)) async throws -> [String: Any] {
        var req = URLRequest(url: try #require(URL(string: address)))
        req.httpMethod = method
        req.timeoutInterval = timeout
        if !key.isEmpty {
            req.setValue(key, forHTTPHeaderField: "apikey")
            req.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        }
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: req)
        let code = try #require((response as? HTTPURLResponse)?.statusCode)
        guard (200..<300).contains(code) else { throw P02Failure.http(code) }
        return (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
    }

    private enum P02Failure: Error { case http(Int), eventTimeout(P02RealtimeClient.Event) }
}
