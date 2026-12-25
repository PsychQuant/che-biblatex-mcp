// StdioServerProcessTests.swift
// Runs the built server the way an MCP client does: newline-delimited JSON over its standard input and output.

import Darwin
import Foundation
import Testing

@Suite(.serialized)
struct StdioServerProcessTests {
    /// #1: swift-sdk before 1.0.0 polled standard input every 10 ms, so every idle server kept waking up.
    ///
    /// Not a timing test. It asks for one interval in which the server was not scheduled at all. A server that is
    /// blocked until input arrives gives one however busy the Mac is, because only its own threads can add to the
    /// count. A server that polls does not, so it runs out of intervals.
    // spectra-scenario: stdio-server / No input after the handshake / One quiet interval
    @Test func `An idle server stops being scheduled until input arrives`() throws {
        let server = try ServerProcess()
        try server.initialize()

        var switches: [Int32] = []
        var wentQuiet = false
        for _ in 0..<20 where !wentQuiet {
            let before = try server.contextSwitches()
            Thread.sleep(forTimeInterval: 0.5)
            switches.append(try server.contextSwitches() - before)
            wentQuiet = switches.last == 0
        }
        #expect(wentQuiet, "The idle server ran in every interval; context switches in each: \(switches)")

        // Quiet because it waits, not because it is stuck.
        #expect(try server.request("ping")["result"] != nil)
        #expect(try server.finish() == 0)
    }

    // spectra-scenario: stdio-server / The input ends while the server is idle / End after the handshake
    @Test func `The server exits when its input ends`() throws {
        let server = try ServerProcess()
        try server.initialize()
        #expect(try server.finish() == 0)
    }

    // spectra-scenario: stdio-server / The input ends while the server is idle / End before any request
    @Test func `The server exits when its input ends before any request`() throws {
        #expect(try ServerProcess().finish() == 0)
    }

    // spectra-scenario: stdio-server / Protocol version / Requested and answered versions
    @Test(arguments: [
        ("2024-11-05", "2024-11-05"),
        ("2025-03-26", "2025-03-26"),
        ("2025-06-18", "2025-06-18"),
        ("2025-11-25", "2025-11-25"),
        ("2026-07-28", "2025-11-25"),
        ("1999-01-01", "2025-11-25"),
    ])
    func `Initialize negotiates the protocol version`(requested: String, answered: String) throws {
        let server = try ServerProcess()
        #expect(try server.initialize(protocolVersion: requested) == answered)
        #expect(try server.finish() == 0)
    }

    // spectra-scenario: stdio-server / Tools / List the entries of a file
    @Test func `Tools are listed and called`() throws {
        let bibFile = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).bib")
        defer { try? FileManager.default.removeItem(at: bibFile) }
        try Data("@article{doe2020,\n  author = {Doe, Jane},\n  title = {A made-up title},\n}\n".utf8).write(to: bibFile)

        let server = try ServerProcess()
        try server.initialize()

        let list = try #require(try server.request("tools/list")["result"] as? [String: Any])
        let names = try #require(list["tools"] as? [[String: Any]]).compactMap { $0["name"] as? String }
        #expect(Set(names) == [
            "bib_list_entries", "bib_get_entry", "bib_search", "bib_validate", "bib_add_entry", "bib_update_entry",
            "bib_delete_entry", "bib_diff_zotero", "bib_fix_entry", "bib_normalize", "bib_import",
        ])

        let call = try #require(try server.request("tools/call", params: [
            "name": "bib_list_entries", "arguments": ["file_path": bibFile.path()],
        ])["result"] as? [String: Any])
        let text = try #require((call["content"] as? [[String: Any]])?.first?["text"] as? String)
        #expect(text.contains("[doe2020]"))
        #expect(text.contains("A made-up title"))
        #expect(try server.finish() == 0)
    }
}

/// One server process and the client side of its connection.
private final class ServerProcess {
    private struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    /// Ends a hung test. Far above any answer time, so that a busy Mac does not reach it.
    private static let hangLimit: TimeInterval = 180

    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private var unread = Data()
    private var lastID = 0

    init() throws {
        process.executableURL = Bundle(for: ServerProcess.self).bundleURL
            .deletingLastPathComponent().appending(path: "CheBiblatexMCP")
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        // A write to a server that has ended then throws, instead of ending the test run with SIGPIPE.
        _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        try process.run()
    }

    deinit {
        if process.isRunning { kill(process.processIdentifier, SIGKILL) }
    }

    /// Performs the handshake and returns the protocol version the server answers.
    @discardableResult
    func initialize(protocolVersion: String = "2025-11-25") throws -> String {
        let response = try request("initialize", params: [
            "protocolVersion": protocolVersion, "capabilities": [String: Any](),
            "clientInfo": ["name": "tests", "version": "1"],
        ])
        try send(["jsonrpc": "2.0", "method": "notifications/initialized"])
        let result = try #require(response["result"] as? [String: Any], "\(response)")
        return try #require(result["protocolVersion"] as? String)
    }

    func request(_ method: String, params: [String: Any] = [:]) throws -> [String: Any] {
        lastID += 1
        try send(["jsonrpc": "2.0", "id": lastID, "method": method, "params": params])
        let response = try #require(try JSONSerialization.jsonObject(with: readLine()) as? [String: Any])
        try #require(response["id"] as? Int == lastID, "\(response)")
        return response
    }

    /// Ends the server's input and returns its exit status.
    func finish() throws -> Int32 {
        try input.fileHandleForWriting.close()
        let deadline = Date(timeIntervalSinceNow: Self.hangLimit)
        while process.isRunning {
            guard Date() < deadline else { throw Failure(description: "The server did not exit at the end of input") }
            Thread.sleep(forTimeInterval: 0.02)
        }
        return process.terminationReason == .exit ? process.terminationStatus : -process.terminationStatus
    }

    /// How many times the kernel switched to one of the server's threads so far.
    func contextSwitches() throws -> Int32 {
        var info = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        guard proc_pidinfo(process.processIdentifier, PROC_PIDTASKINFO, 0, &info, size) == size else {
            throw Failure(description: "proc_pidinfo failed: errno \(errno)")
        }
        return info.pti_csw
    }

    private func send(_ message: [String: Any]) throws {
        try input.fileHandleForWriting.write(contentsOf: JSONSerialization.data(withJSONObject: message) + Data("\n".utf8))
    }

    private func readLine() throws -> Data {
        while true {
            if let newline = unread.firstIndex(of: UInt8(ascii: "\n")) {
                defer { unread = Data(unread[(newline + 1)...]) }
                return Data(unread[..<newline])
            }
            var descriptor = pollfd(fd: output.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, Int32(Self.hangLimit * 1000))
            if ready < 0, errno == EINTR { continue }
            guard ready > 0 else { throw Failure(description: "The server did not answer") }
            let chunk = output.fileHandleForReading.availableData
            guard !chunk.isEmpty else { throw Failure(description: "The server closed its output") }
            unread.append(chunk)
        }
    }
}
