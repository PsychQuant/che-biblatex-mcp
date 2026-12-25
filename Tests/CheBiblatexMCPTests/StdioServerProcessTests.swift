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
    /// count. A server that wakes up more often than once per interval runs out of intervals; one that wakes up
    /// less often than that is not noticed.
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

    // spectra-scenario: stdio-server / The input cannot be read / A directory as the input
    @Test func `The server reports an input that it cannot read`() throws {
        let directory = open("/", O_RDONLY)
        try #require(directory >= 0)
        let server = try ServerProcess(standardInput: FileHandle(fileDescriptor: directory, closeOnDealloc: true))
        #expect(try server.finish() == 1)
    }

    // spectra-scenario: stdio-server / The client stops reading / A request after the output is closed
    @Test func `The server stays until its input ends when nobody reads its output`() throws {
        let server = try ServerProcess()
        try server.initialize()
        try server.stopReading()
        try server.send(["jsonrpc": "2.0", "id": 2, "method": "ping"])
        #expect(try server.finish() == 0)
    }

    // spectra-scenario: stdio-server / The input ends while requests are running / Requests and the end in one write
    @Test func `Requests are answered when the input ends right after them`() throws {
        let server = try ServerProcess()
        let answers = try server.answers(toLast: [ServerProcess.initialization(id: 1)] + (2...21).map {
            ["jsonrpc": "2.0", "id": $0, "method": "tools/list"]
        })
        #expect(Set(answers.compactMap { $0["id"] as? Int }) == Set(1...21))
        #expect(answers.allSatisfy { $0["result"] != nil })
        #expect(try server.finish() == 0)
    }

    // spectra-scenario: stdio-server / A client that reads late / Sixty lists of the tools
    @Test func `Answers stay whole when the client reads late`() throws {
        let server = try ServerProcess()
        try server.initialize()
        for id in 100..<160 { try server.send(["jsonrpc": "2.0", "id": id, "method": "tools/list"]) }
        Thread.sleep(forTimeInterval: 1)
        let answers = try (0..<60).map { _ in try server.nextAnswer() }
        #expect(Set(answers.compactMap { $0["id"] as? Int }) == Set(100..<160))
        #expect(answers.allSatisfy { $0["result"] != nil })
        #expect(try server.finish() == 0)
    }

    // spectra-scenario: stdio-server / A message without its newline / The end in the middle of a line
    @Test func `A last line without its newline is not a message`() throws {
        let server = try ServerProcess()
        let answers = try server.answers(
            toLast: [ServerProcess.initialization(id: 1)], unfinished: #"{"jsonrpc":"2.0","id":2,"method":"ping"}"#)
        #expect(answers.map { $0["id"] as? Int } == [1])
        #expect(try server.finish() == 0)
    }

    // spectra-scenario: stdio-server / A long message / Longer than the SDK's default limit
    @Test func `A message longer than 16 MiB is answered`() throws {
        let server = try ServerProcess()
        try server.initialize()
        let padding = String(repeating: "a", count: 17 << 20)
        #expect(try server.request("ping", params: ["_meta": ["padding": padding]])["result"] != nil)
        #expect(try server.finish() == 0)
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

    // spectra-scenario: stdio-server / A tool call fails / A call without its arguments
    @Test func `A tool call that fails says so in its result`() throws {
        let server = try ServerProcess()
        try server.initialize()
        let answer = try server.request("tools/call", params: ["name": "bib_get_entry", "arguments": [String: Any]()])
        #expect((answer["result"] as? [String: Any])?["isError"] as? Bool == true)
        #expect(try server.finish() == 0)
    }

    // spectra-scenario: stdio-server / A request cannot be carried out / Requests and errors
    @Test(arguments: [
        (#"{"jsonrpc":"2.0","id":9,"method":"no/such"}"#, -32601),
        (#"{"jsonrpc":"2.0","id":9,"method":"tools/list","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28"}}}"#, -32022),
    ])
    func `A request that cannot be carried out gets an error`(message: String, code: Int) throws {
        try expectError(code, id: 9, for: message)
    }

    /// The spec leaves messages that break the protocol to the SDK. When this fails after an update of the SDK, the
    /// changelog has to name the change.
    @Test(arguments: [
        ("not JSON", nil, -32700),
        (#"{"jsonrpc":"2.0","id":1.5,"method":"ping"}"#, nil, -32600),
        (#"{"jsonrpc":"2.0","id":null,"method":"ping"}"#, nil, -32600),
        (#"{"id":9,"method":"ping"}"#, 9, -32600),
        ("5", nil, -32600),
        (#"{"jsonrpc":"2.0","id":9}"#, 9, -32600),
        (#"{"jsonrpc":"2.0","id":9,"error":5}"#, nil, -32600),
        (#"{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{}}"#, 9, -32602),
        (#"{"jsonrpc":"2.0","id":9,"method":"ping","params":{"_meta":{"progressToken":null}}}"#, 9, -32602),
        (#"{"jsonrpc":"2.0","id":9,"method":"ping","params":{"_meta":{"io.modelcontextprotocol/protocolVersion":5}}}"#, 9, -32602),
        (#"{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"bib_validate","task":true}}"#, 9, -32602),
    ])
    func `The SDK refuses a message that breaks the protocol`(message: String, id: Int?, code: Int) throws {
        try expectError(code, id: id, for: message)
    }

    /// Requires the error, and that it does not end the session.
    private func expectError(_ code: Int, id: Int?, for message: String) throws {
        let server = try ServerProcess()
        try server.initialize()
        let answer = try server.answer(toLine: message)
        #expect(answer["id"] as? Int == id)
        #expect(answer["id"] != nil, "An answer without an id names it as null")
        #expect((answer["error"] as? [String: Any])?["code"] as? Int == code)
        #expect(try server.request("ping")["result"] != nil)
        #expect(try server.finish() == 0)
    }

    // spectra-scenario: stdio-server / A batch / Two requests in a batch
    @Test func `Each request of a batch is answered`() throws {
        try withEmptyBibFile { bibFile in
            let server = try ServerProcess()
            try server.initialize(protocolVersion: "2025-03-26")
            let answers = try server.answers(toBatch: [
                ["jsonrpc": "2.0", "id": 8, "method": "ping"], Self.addition(id: 9, to: bibFile),
            ])
            #expect(Set(answers.compactMap { $0["id"] as? Int }) == [8, 9])
            #expect(answers.allSatisfy { $0["result"] != nil })
            #expect(try String(contentsOf: bibFile, encoding: .utf8).contains("doe2020"))
            #expect(try server.finish() == 0)
        }
    }

    /// Also left to the SDK: it refuses the number and the request with an error, drops the request with a result, and
    /// carries out the last one.
    @Test func `The SDK carries out the other items of a batch with items that break the protocol`() throws {
        try withEmptyBibFile { bibFile in
            let server = try ServerProcess()
            try server.initialize()
            let answers = try server.answers(toBatch: [
                5,
                ["jsonrpc": "2.0", "id": 6, "method": "ping", "error": NSNull()],
                ["jsonrpc": "2.0", "id": 7, "method": "ping", "result": NSNull()],
                Self.addition(id: 9, to: bibFile),
            ])
            #expect(answers.count == 3)
            for refused in [answers.first { $0["id"] is NSNull }, answers.first { $0["id"] as? Int == 6 }] {
                #expect((refused?["error"] as? [String: Any])?["code"] as? Int == -32600)
            }
            #expect(answers.first { $0["id"] as? Int == 9 }?["result"] != nil)
            #expect(try String(contentsOf: bibFile, encoding: .utf8).contains("doe2020"))
            #expect(try server.finish() == 0)
        }
    }

    private func withEmptyBibFile(_ body: (URL) throws -> Void) throws {
        let bibFile = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).bib")
        defer { try? FileManager.default.removeItem(at: bibFile) }
        try Data().write(to: bibFile)
        try body(bibFile)
    }

    /// A call that adds the entry `doe2020`.
    private static func addition(id: Int, to bibFile: URL) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "method": "tools/call", "params": ["name": "bib_add_entry", "arguments": [
            "file_path": bibFile.path(percentEncoded: false), "entry_type": "article", "key": "doe2020",
            "fields": ["title": "A made-up title"],
        ]]]
    }

    /// The order that a client can rely on: the update is sent when the batch has its answer.
    // spectra-scenario: stdio-server / Requests that depend on each other / An update after the answer
    @Test func `A request sent after an answer sees what the answered one wrote`() throws {
        try withEmptyBibFile { bibFile in
            let server = try ServerProcess()
            try server.initialize(protocolVersion: "2025-03-26")
            _ = try server.answers(toBatch: [Self.addition(id: 9, to: bibFile)])
            let answer = try server.request("tools/call", params: ["name": "bib_update_entry", "arguments": [
                "file_path": bibFile.path(percentEncoded: false), "key": "doe2020",
                "fields": ["title": "Another title"],
            ]])
            #expect((answer["result"] as? [String: Any])?["isError"] == nil, "\(answer)")
            #expect(try String(contentsOf: bibFile, encoding: .utf8).contains("Another title"))
            #expect(try server.finish() == 0)
        }
    }

    // spectra-scenario: stdio-server / Text that looks like a data URL / The title of a new entry
    @Test func `A title that looks like a data URL is written as sent`() throws {
        let bibFile = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).bib")
        defer { try? FileManager.default.removeItem(at: bibFile) }
        try Data().write(to: bibFile)

        let server = try ServerProcess()
        try server.initialize()
        let answer = try server.request("tools/call", params: ["name": "bib_add_entry", "arguments": [
            "file_path": bibFile.path(percentEncoded: false), "entry_type": "article", "key": "doe2020",
            "fields": ["author": "Doe, Jane", "title": "data: survey of mothers, 2020"],
        ]])
        #expect(try String(contentsOf: bibFile, encoding: .utf8).contains("data: survey of mothers, 2020"), "\(answer)")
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
            "name": "bib_list_entries", "arguments": ["file_path": bibFile.path(percentEncoded: false)],
        ])["result"] as? [String: Any])
        let text = try #require((call["content"] as? [[String: Any]])?.first?["text"] as? String)
        #expect(text.contains("[doe2020]"))
        #expect(text.contains("A made-up title"))
        #expect(call["isError"] == nil)
        #expect(try server.finish() == 0)
    }
}

/// Tests with a tool call that does not end before the test lets it: it opens a pipe that nothing writes to.
struct BlockedToolTests {
    private let folder: URL
    private var pipe: String { folder.appending(path: "zotero.sqlite").path(percentEncoded: false) }
    private var call: [String: Any] {
        ["jsonrpc": "2.0", "id": 9, "method": "tools/call", "params": ["name": "bib_diff_zotero", "arguments": [
            "file_path": folder.appending(path: "empty.bib").path(percentEncoded: false), "zotero_db_path": pipe,
        ]]]
    }

    init() throws {
        folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
        try Data().write(to: folder.appending(path: "empty.bib"))
        try #require(mkfifo(pipe, 0o600) == 0)
    }

    /// Takes as long as the server waits, 30 seconds.
    // spectra-scenario: stdio-server / A request that does not end / A tool that does not end
    @Test func `The server gives up on a tool that does not end`() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let server = try ServerProcess()
        try server.initialize()
        try server.send(call)
        #expect(try server.finish() == 1)
    }

    /// Takes as long as the server waits, 30 seconds. The server writes why it ends to an error output that is closed.
    // spectra-scenario: stdio-server / A request that does not end / A tool that does not end and a client that is gone
    @Test func `The server reports a tool that does not end when its client is gone`() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let errors = Pipe()
        let server = try ServerProcess(standardError: errors)
        try server.initialize()
        try server.send(call)
        try server.stopReading()
        try errors.fileHandleForReading.close()
        #expect(try server.finish() == 1)
    }

    /// Two requests with one id break the protocol, so the spec leaves them to the SDK.
    @Test func `The SDK refuses an id while its request is running`() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let server = try ServerProcess()
        try server.initialize()
        try server.send(call)
        let refusal = try server.answer(toLine: #"{"jsonrpc":"2.0","id":9,"method":"ping"}"#)
        #expect(refusal["id"] as? Int == 9)
        #expect((refusal["error"] as? [String: Any])?["code"] as? Int == -32600)

        let writer = open(pipe, O_RDWR)
        try #require(writer >= 0)
        defer { close(writer) }
        let answer = try server.nextAnswer()
        #expect(answer["id"] as? Int == 9)
        #expect(answer["result"] != nil)
        #expect(try server.finish() == 0)
    }

    /// The cancellation comes right after the call, so the tool has most likely not started. `CancellationTests` has the
    /// case of a tool that runs.
    // spectra-scenario: stdio-server / A request is cancelled before its tool runs / The next call is answered first
    @Test func `A call that is cancelled at once gets no answer`() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let server = try ServerProcess()
        try server.initialize()
        try server.send(call)
        try server.send(["jsonrpc": "2.0", "method": "notifications/cancelled", "params": ["requestId": 9]])
        // Answered, so the cancellation before it has been carried out. If the tool runs, it cannot end before the pipe
        // has a writer, so it has no answer before that.
        #expect(try server.request("ping")["result"] != nil)
        let writer = open(pipe, O_RDWR)
        try #require(writer >= 0)
        defer { close(writer) }

        // Tools run one at a time: when this one has an answer, the cancelled one has ended.
        let answer = try server.request("tools/call", params: ["name": "bib_list_entries", "arguments": [
            "file_path": folder.appending(path: "empty.bib").path(percentEncoded: false),
        ]])
        #expect(answer["result"] != nil)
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

    /// - Parameter standardInput: What the server reads instead of the messages of this client.
    /// - Parameter standardError: Where the server writes its errors. Nobody reads them by default.
    init(standardInput: FileHandle? = nil, standardError: Any = FileHandle.nullDevice) throws {
        process.executableURL = Bundle(for: ServerProcess.self).bundleURL
            .deletingLastPathComponent().appending(path: "CheBiblatexMCP")
        process.standardInput = standardInput ?? input
        process.standardOutput = output
        process.standardError = standardError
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
        lastID += 1
        try send(Self.initialization(id: lastID, protocolVersion: protocolVersion))
        let response = try nextAnswer()
        try send(["jsonrpc": "2.0", "method": "notifications/initialized"])
        let result = try #require(response["result"] as? [String: Any], "\(response)")
        return try #require(result["protocolVersion"] as? String)
    }

    static func initialization(id: Int, protocolVersion: String = "2025-11-25") -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "method": "initialize", "params": [
            "protocolVersion": protocolVersion, "capabilities": [String: Any](),
            "clientInfo": ["name": "tests", "version": "1"],
        ]]
    }

    func request(_ method: String, params: [String: Any] = [:]) throws -> [String: Any] {
        lastID += 1
        try send(["jsonrpc": "2.0", "id": lastID, "method": method, "params": params])
        let response = try nextAnswer()
        try #require(response["id"] as? Int == lastID, "\(response)")
        return response
    }

    func answer(toLine line: String) throws -> [String: Any] {
        try input.fileHandleForWriting.write(contentsOf: Data((line + "\n").utf8))
        return try nextAnswer()
    }

    /// Sends the messages and the end of input together, and returns everything the server still answers.
    ///
    /// - Parameter unfinished: Text after the last newline.
    func answers(toLast messages: [[String: Any]], unfinished: String = "") throws -> [[String: Any]] {
        try input.fileHandleForWriting.write(contentsOf: messages.reduce(into: Data()) { data, message in
            data += try JSONSerialization.data(withJSONObject: message) + Data("\n".utf8)
        } + Data(unfinished.utf8))
        try input.fileHandleForWriting.close()
        var answers: [[String: Any]] = []
        while let line = try readLine() {
            answers.append(try #require(try JSONSerialization.jsonObject(with: line) as? [String: Any]))
        }
        return answers
    }

    func answers(toBatch items: [Any]) throws -> [[String: Any]] {
        try input.fileHandleForWriting.write(
            contentsOf: JSONSerialization.data(withJSONObject: items) + Data("\n".utf8))
        let line = try #require(try readLine(), "The server closed its output")
        return try #require(try JSONSerialization.jsonObject(with: line) as? [[String: Any]])
    }

    func stopReading() throws {
        try output.fileHandleForReading.close()
    }

    /// Ends the server's input, unless that is done, and returns its exit status.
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

    func send(_ message: [String: Any]) throws {
        try input.fileHandleForWriting.write(contentsOf: JSONSerialization.data(withJSONObject: message) + Data("\n".utf8))
    }

    func nextAnswer() throws -> [String: Any] {
        let line = try #require(try readLine(), "The server closed its output")
        return try #require(try JSONSerialization.jsonObject(with: line) as? [String: Any])
    }

    /// The next line of the server's output, or nil at its end.
    private func readLine() throws -> Data? {
        while true {
            if let newline = unread.firstIndex(of: UInt8(ascii: "\n")) {
                defer { unread = Data(unread[(newline + 1)...]) }
                return Data(unread[..<newline])
            }
            var descriptor = pollfd(fd: output.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0)
            let ready = Darwin.poll(&descriptor, 1, Int32(Self.hangLimit * 1000))
            if ready < 0, errno == EINTR { continue }
            guard ready > 0 else { throw Failure(description: "The server did not answer") }
            let chunk = output.fileHandleForReading.availableData
            guard !chunk.isEmpty else { return nil }
            unread.append(chunk)
        }
    }
}
