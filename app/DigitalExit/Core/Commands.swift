import Foundation

actor CommandClient {
    let api: any StreetCalling
    let intent: IntentStore
    let connection: ConnectionState
    let clock: ServerClock
    private var busy = false
    init(api: any StreetCalling, intent: IntentStore, connection: ConnectionState, clock: ServerClock) {
        self.api = api; self.intent = intent; self.connection = connection; self.clock = clock
    }
    private func begin() async throws {
        guard !busy else { throw ClientFailure.busy }
        guard await !connection.offline else { throw ClientFailure.offline }
        busy = true
    }
    // 本人が押したときだけ呼ぶ。通信の失敗を受けて再実行しない。
    func submit(kind: CommandKind, body: [String: JSONValue]) async throws -> JSONValue {
        try await begin(); defer { busy = false }
        var pending = try await intent.read().commands.first { $0.kind == kind && $0.body == body }
        if let old = pending, try await clock.now() > old.acceptUntil {
            let status = try await status(old)
            if status["completed"].bool { return status["result"] }
            if status["expired"].bool || status["canceled"].bool { pending = nil }
        }
        if pending == nil {
            let result = try await api.call("command_prepare", payload: ["kind": .string(kind.rawValue)])
            guard let id = result["id"].string.flatMap(UUID.init(uuidString:)), let until = ServerClock.date(result["accept_until"]) else { throw ClientFailure.invalidResponse }
            let command = PendingCommand(id: id, kind: kind, body: body, acceptUntil: until)
            try await intent.save(command)
            pending = command
        }
        let command = pending!
        do {
            let result = try await api.call("command_execute", payload: ["id": .id(command.id), "body": .object(command.body)])
            try await intent.removeCommand(command.id)
            return result
        } catch let error as APIError where error.word == "not_found" || error.word == "attempt_expired" {
            try await intent.removeCommand(command.id)
            throw error
        }
    }
    private func status(_ command: PendingCommand) async throws -> JSONValue {
        do {
            let result = try await api.call("command_status", payload: ["id": .id(command.id)])
            if result["completed"].bool || result["expired"].bool || result["canceled"].bool { try await intent.removeCommand(command.id) }
            return result
        } catch let error as APIError where error.word == "not_found" {
            try await intent.removeCommand(command.id)
            return .object(["expired": .bool(true)])
        }
    }
    func restore() async throws -> [UUID: JSONValue] {
        try await begin(); defer { busy = false }
        var results: [UUID: JSONValue] = [:]
        for command in try await intent.read().commands { results[command.id] = try await status(command) }
        return results
    }
    func cancel(_ id: UUID) async throws -> JSONValue {
        try await begin(); defer { busy = false }
        let result = try await api.call("command_cancel", payload: ["id": .id(id)])
        if result["completed"].bool || result["canceled"].bool { try await intent.removeCommand(id) }
        return result
    }
}

@MainActor final class LogoutCoordinator {
    let auth: AuthSession
    let intent: IntentStore
    let connection: ConnectionState
    let clock: ServerClock
    let removePush: @Sendable () async throws -> Void
    let exitVisit: @Sendable () async throws -> Void
    private var busy = false
    init(auth: AuthSession, intent: IntentStore, connection: ConnectionState, clock: ServerClock,
         removePush: @escaping @Sendable () async throws -> Void, exitVisit: @escaping @Sendable () async throws -> Void) {
        self.auth = auth; self.intent = intent; self.connection = connection; self.clock = clock
        self.removePush = removePush; self.exitVisit = exitVisit
    }
    func logout() async throws {
        guard !connection.offline else { throw ClientFailure.offline }
        guard !busy else { throw ClientFailure.busy }
        busy = true; defer { busy = false }
        await auth.beginIdentityChange()
        let lease = try await auth.authorize()
        do {
            try await removePush()
            try await auth.validate(lease.generation)
            try await exitVisit()
            try await auth.validate(lease.generation)
            try await auth.serverLogout()
            try await auth.validate(lease.generation)
            try await intent.erase()
            try await auth.clear()
            await clock.invalidate()
        } catch {
            if error as? ClientFailure == .offline { connection.offline = true }
            throw error
        }
    }
}
