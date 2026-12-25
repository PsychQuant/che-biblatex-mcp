// AnsweringTransport.swift
// Lets the server finish the requests it has read before the end of input ends it.

import Foundation
import MCP

/// Holds back the end of input until every request read so far has an answer.
///
/// `Server` cancels the requests that are still running when its input ends, so without this a client that sends
/// a request and closes its side at once gets no answer.
actor AnsweringTransport: TransportWrapper {
    nonisolated let wrapped: any Transport
    private let limit: Duration
    private var unanswered: Set<ID> = []
    private var allAnswered: CheckedContinuation<Void, Never>?
    private var messages: AsyncThrowingStream<Data, Swift.Error>?

    /// - Parameter limit: How long the end of input waits for answers. A request that never ends must not keep the
    ///   process alive after its client is gone.
    init(_ wrapped: any Transport, limit: Duration = .seconds(30)) {
        self.wrapped = wrapped
        self.limit = limit
    }

    /// Returns the same stream on every call, as `Transport` requires.
    func receive() async -> AsyncThrowingStream<Data, Swift.Error> {
        if let messages { return messages }
        let (stream, continuation) = AsyncThrowingStream<Data, Swift.Error>.makeStream()
        messages = stream
        let received = await wrapped.receive()
        let forwarding = Task {
            do {
                for try await data in received {
                    self.noteReceived(data)
                    continuation.yield(data)
                }
                try await self.waitForAnswers()
                continuation.finish()
            } catch {
                continuation.finish(throwing: error)
            }
        }
        continuation.onTermination = { _ in forwarding.cancel() }
        return stream
    }

    func send(_ data: Data, options: TransportSendOptions) async throws {
        // Also when the send fails: a client that no longer reads gets no answer, however long the server waits.
        defer { noteSent(data) }
        try await wrapped.send(data, options: options)
    }

    private func noteReceived(_ data: Data) {
        for message in Envelope.messages(in: data) {
            if message.method == "notifications/cancelled" {
                // A cancelled request gets no answer.
                if let id = message.params?.requestId { settle(id) }
            } else if message.method != nil, let id = message.id {
                unanswered.insert(id)
            }
        }
    }

    private func noteSent(_ data: Data) {
        guard !unanswered.isEmpty else { return }
        for message in Envelope.messages(in: data) where message.method == nil {
            if let id = message.id { settle(id) }
        }
    }

    private func settle(_ id: ID) {
        unanswered.remove(id)
        if unanswered.isEmpty { resumeWaiting() }
    }

    private func resumeWaiting() {
        allAnswered?.resume()
        allAnswered = nil
    }

    private func waitForAnswers() async throws {
        guard !unanswered.isEmpty else { return }
        let timeout = Task {
            try await Task.sleep(for: limit)
            self.resumeWaiting()
        }
        await withCheckedContinuation { allAnswered = $0 }
        timeout.cancel()
        if !unanswered.isEmpty {
            throw MCPError.internalError("Input ended, and \(unanswered.count) requests had no answer after \(limit)")
        }
    }
}

/// The parts of a JSON-RPC message that tell which request it opens, answers or cancels.
private struct Envelope: Decodable {
    struct Parameters: Decodable {
        let requestId: ID?
    }

    let id: ID?
    let method: String?
    let params: Parameters?

    private enum CodingKeys: CodingKey {
        case id, method, params
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try? container.decode(ID.self, forKey: .id)
        method = try? container.decode(String.self, forKey: .method)
        params = method == "notifications/cancelled" ? try? container.decode(Parameters.self, forKey: .params) : nil
    }

    /// The messages in `data`, which holds one message or a batch. A message that cannot be read opens no request.
    static func messages(in data: Data) -> [Envelope] {
        let decoder = JSONDecoder()
        if let message = try? decoder.decode(Envelope.self, from: data) { return [message] }
        return (try? decoder.decode([Envelope].self, from: data)) ?? []
    }
}
