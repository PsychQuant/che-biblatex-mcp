// AnsweringTransportTests.swift
// How long the end of input is held back when a request gets no answer.

import Foundation
import MCP
import Testing
@testable import CheBiblatexMCPCore

struct AnsweringTransportTests {
    private static let request = Data(#"{"jsonrpc":"2.0","id":7,"method":"tools/list"}"#.utf8)
    private static let cancellation = Data(
        #"{"jsonrpc":"2.0","method":"notifications/cancelled","params":{"requestId":7}}"#.utf8)

    // spectra-scenario: stdio-server / A request that does not end / No answer within the limit
    @Test func `A request without an answer is given up after the limit`() async throws {
        let transport = AnsweringTransport(FinishedInput([Self.request]), limit: .milliseconds(20))
        await #expect(throws: MCPError.self) { try await received(by: transport) }
    }

    // spectra-scenario: stdio-server / A cancelled request / Cancelled before the input ends
    @Test func `A cancelled request does not hold the end of input back`() async throws {
        // Waiting for an answer would make this test fail after the limit, and not pass late.
        let transport = AnsweringTransport(FinishedInput([Self.request, Self.cancellation]), limit: .milliseconds(20))
        #expect(try await received(by: transport) == [Self.request, Self.cancellation])
    }

    private func received(by transport: AnsweringTransport) async throws -> [Data] {
        var messages: [Data] = []
        for try await message in await transport.receive() { messages.append(message) }
        return messages
    }
}

/// An input that holds the given messages and then ends. Nothing answers them.
private actor FinishedInput: TransportWrapper {
    nonisolated let wrapped: any Transport = InMemoryTransport.makePair().server
    private let messages: AsyncThrowingStream<Data, Swift.Error>

    init(_ messages: [Data]) {
        self.messages = AsyncThrowingStream { continuation in
            for message in messages { continuation.yield(message) }
            continuation.finish()
        }
    }

    func receive() async -> AsyncThrowingStream<Data, Swift.Error> { messages }
}
