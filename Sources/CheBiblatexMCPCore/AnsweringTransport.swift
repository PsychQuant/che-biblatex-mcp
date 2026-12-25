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
    /// How many answers each id still gets. A client that uses an id twice gets two: the result, and an error.
    private var unanswered: [ID: Int] = [:]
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
        let messages = Envelope.messages(in: data)
        for id in messages.compactMap(\.openedID) { unanswered[id, default: 0] += 1 }
        // A cancelled request gets no answer, also when the cancellation comes before it in a batch.
        messages.compactMap(\.cancelledID).forEach(settle)
    }

    private func noteSent(_ data: Data) {
        guard !unanswered.isEmpty else { return }
        Envelope.messages(in: data).compactMap(\.answeredID).forEach(settle)
    }

    private func settle(_ id: ID) {
        guard let count = unanswered[id] else { return }
        unanswered[id] = count > 1 ? count - 1 : nil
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
            let count = unanswered.values.reduce(0, +)
            throw MCPError.internalError("Input ended, and \(count) requests had no answer after \(limit)")
        }
    }
}

/// Which request a JSON-RPC message opens, answers or cancels, read as `Server` reads it.
private struct Envelope: Decodable {
    /// A request that gets an answer, if only an error.
    let openedID: ID?
    let answeredID: ID?
    let cancelledID: ID?

    private enum CodingKeys: CodingKey {
        case jsonrpc, id, method, params, result, error
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let id = try? container.decode(ID.self, forKey: .id)
        let method = try? container.decode(String.self, forKey: .method)
        // `Server` ignores the method of an answer.
        let isAnswer = container.contains(.result) || container.contains(.error)
        openedID = method != nil && !isAnswer ? id : nil
        answeredID = isAnswer ? id : nil
        // `Server` cancels nothing when the notification has an id, lacks the version or cannot be read.
        let isCancellation = method == CancelledNotification.name && !isAnswer && !container.contains(.id)
            && (try? container.decode(String.self, forKey: .jsonrpc)) == "2.0"
        cancelledID = isCancellation
            ? (try? container.decode(CancelledNotification.Parameters.self, forKey: .params))?.requestID : nil
    }

    /// The messages in `data`, which holds one message or a batch, without those that cannot be read.
    static func messages(in data: Data) -> [Envelope] {
        let decoder = JSONDecoder()
        if let message = try? decoder.decode(Envelope.self, from: data) { return [message] }
        return ((try? decoder.decode([BatchItem].self, from: data)) ?? []).compactMap(\.message)
    }

    /// Decodes whatever the item is, so that one that is not a message does not hide the others.
    private struct BatchItem: Decodable {
        let message: Envelope?

        init(from decoder: Decoder) throws {
            message = try? Envelope(from: decoder)
        }
    }
}
