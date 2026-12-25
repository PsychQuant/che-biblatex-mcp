// BibFileChangeTests.swift
// #5: several servers, one for each client session, change the same .bib file at the same time.

import BiblatexAPA
import Darwin
import Foundation
import MCP
import Synchronization
import Testing
@testable import CheBiblatexMCPCore

struct BibFileChangeTests {
    private static let old = "@article{old,\n  author = {Doe, Jane},\n  title = {A made-up title},\n}\n"
    private static let other = "\n@article{other,\n  title = {Written by another program},\n}\n"

    // MARK: - Changes are kept

    // spectra-scenario: bib-file-changes / Two servers add to one file / Forty additions for each server
    @Test func `Two servers that add to one file lose nothing`() throws {
        try withBibFile("") { bibFile in
            let servers = try [ServerProcess(), ServerProcess()]
            for server in servers { try server.initialize() }
            // Alternating, so that both servers have work at any time. All of it fits into the pipes.
            for number in 0..<40 {
                for (index, server) in servers.enumerated() {
                    let key = "s\(index)n\(number)"
                    try server.send(["jsonrpc": "2.0", "id": key, "method": "tools/call", "params": [
                        "name": "bib_add_entry",
                        "arguments": ["file_path": bibFile, "key": key, "fields": ["title": "Title \(key)"]],
                    ]])
                }
            }
            var succeeded: Set<String> = []
            for server in servers {
                for _ in 0..<40 {
                    let answer = try server.nextAnswer()
                    let result = try #require(answer["result"] as? [String: Any], "\(answer)")
                    if result["isError"] as? Bool != true { succeeded.insert(try #require(answer["id"] as? String)) }
                }
            }
            #expect(!succeeded.isEmpty)
            #expect(Set(try BibParser.parse(filePath: bibFile).entries.map(\.key)) == succeeded)
            for server in servers { #expect(try server.finish() == 0) }
        }
    }

    /// A tool that writes, with a call for a file that has the entry `old`, and a text that only its change brings.
    struct Writer: CustomTestStringConvertible, Sendable {
        let tool: String
        let arguments: [String: Value]
        let changed: @Sendable (String) -> Bool
        var testDescription: String { tool }

        func call(_ bibFile: String) -> CallTool.Parameters {
            .init(name: tool, arguments: arguments.merging(["file_path": .string(bibFile)]) { $1 })
        }

        static let all = [
            Writer(tool: "bib_add_entry", arguments: ["key": "new", "fields": ["title": "New"]]) {
                $0.contains("@ARTICLE{new,")
            },
            Writer(tool: "bib_import", arguments: [
                "key": "new", "text": "Doe, J. (2020). A made-up title. Journal of Examples, 1(2), 3–4.",
            ]) { $0.contains("{new,") },
            Writer(tool: "bib_update_entry", arguments: ["key": "old", "fields": ["note": "changed"]]) {
                $0.contains("NOTE = {changed}")
            },
            Writer(tool: "bib_delete_entry", arguments: ["key": "old"]) { !$0.contains("{old,") },
            Writer(tool: "bib_fix_entry", arguments: ["key": "old", "apply": true]) { $0.contains("AUTHOR = {Doe, Jane}") },
            Writer(tool: "bib_normalize", arguments: ["apply": true]) { $0.contains("AUTHOR = {Doe, Jane}") },
        ]
    }

    /// The other program keeps the lock for a second, in which a tool that does not wait reads the file and answers.
    /// If the Mac is so busy that the tool starts later, this shows less, but does not fail.
    // spectra-scenario: bib-file-changes / Another program replaces the file while a tool waits / Each tool that writes
    @Test(.serialized, arguments: Writer.all)
    func `A tool that waited keeps the change of the program it waited for`(writer: Writer) async throws {
        try await withBibFile(Self.old) { bibFile in
            let server = try await CheBiblatexMCPServer(fileWait: .seconds(180))
            let program = try OtherProgram(locking: bibFile)
            async let replacement: Void = program.replaceAndRelease(bibFile, with: Self.old + Self.other, after: 1)
            let result = try await server.handleToolCall(writer.call(bibFile))
            let waited = program.isReplacing
            try await replacement
            #expect(waited)
            #expect(result.isError != true, "\(result.content)")
            let text = try String(contentsOfFile: bibFile, encoding: .utf8)
            #expect(text.contains("@article{other,") || text.contains("@ARTICLE{other,"), "\(text)")
            #expect(writer.changed(text), "\(text)")
        }
    }

    // spectra-scenario: bib-file-changes / The file is reached through a linked folder / The direct path is locked
    @Test func `A path through a linked folder has the same lock`() async throws {
        try await withBibFile(Self.old) { bibFile in
            let link = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
            let folder = URL(filePath: bibFile).deletingLastPathComponent()
            try FileManager.default.createSymbolicLink(at: link, withDestinationURL: folder)
            defer { unlink(link.path(percentEncoded: false)) }
            let throughLink = link.appending(path: URL(filePath: bibFile).lastPathComponent).path(percentEncoded: false)

            let server = try await CheBiblatexMCPServer(fileWait: .milliseconds(50))
            let lock = try OtherProgram(locking: bibFile)
            #expect(try await server.handleToolCall(Writer.all[0].call(throughLink)).isError == true)
            lock.release()
            #expect(try await server.handleToolCall(Writer.all[0].call(throughLink)).isError != true)
            #expect(Writer.all[0].changed(try String(contentsOfFile: bibFile, encoding: .utf8)))
        }
    }

    // spectra-scenario: bib-file-changes / Several programs replace the file one after another / Eight counters
    @Test func `Changes one after another all count`() throws {
        try withBibFile("0") { file in
            let lock = BibFileLock(limit: .seconds(180))
            let failures = Mutex<[String]>([])
            DispatchQueue.concurrentPerform(iterations: 8) { _ in
                for _ in 0..<50 {
                    do {
                        try lock.hold(file) {
                            let number = try #require(Int(try String(contentsOfFile: file, encoding: .utf8)))
                            try String(number + 1).write(toFile: file, atomically: true, encoding: .utf8)
                        }
                    } catch {
                        failures.withLock { $0.append("\(error)") }
                    }
                }
            }
            #expect(failures.withLock { $0 } == [])
            let number = try String(contentsOfFile: file, encoding: .utf8)
            #expect(number == "400")
        }
    }

    // MARK: - No lock, no change

    /// Takes as long as the server waits, 10 seconds.
    // spectra-scenario: bib-file-changes / The file stays locked / An addition to a file that stays locked
    @Test func `A tool gives up on a file that stays locked`() throws {
        try withBibFile("") { bibFile in
            let lock = try OtherProgram(locking: bibFile)
            defer { lock.release() }
            let server = try ServerProcess()
            try server.initialize()
            let start = ContinuousClock.now
            let answer = try server.request("tools/call", params: ["name": "bib_add_entry", "arguments": [
                "file_path": bibFile, "key": "new", "fields": ["title": "New"],
            ]])
            #expect(ContinuousClock.now - start >= .seconds(10))
            let result = try #require(answer["result"] as? [String: Any], "\(answer)")
            #expect(result["isError"] as? Bool == true)
            let text = try #require((result["content"] as? [[String: Any]])?.first?["text"] as? String)
            #expect(text.contains(bibFile))
            #expect(try String(contentsOfFile: bibFile, encoding: .utf8) == "")
            #expect(try server.finish() == 0)
        }
    }

    @Test func `A server waits for at most 10 seconds`() async throws {
        #expect(try await CheBiblatexMCPServer().fileLock.limit == .seconds(10))
    }

    // spectra-scenario: bib-file-changes / Several calls wait / Two calls for two locked files
    @Test func `Calls that wait do so one after another`() async throws {
        try await withBibFile(Self.old) { first in
            try await withBibFile(Self.old) { second in
                let locks = try [OtherProgram(locking: first), OtherProgram(locking: second)]
                defer { locks.forEach { $0.release() } }
                let server = try await CheBiblatexMCPServer(fileWait: .milliseconds(500))
                let start = ContinuousClock.now
                async let one = server.handleToolCall(Writer.all[0].call(first))
                async let other = server.handleToolCall(Writer.all[0].call(second))
                let failed = try await [one.isError, other.isError]
                #expect(ContinuousClock.now - start >= .seconds(1))
                #expect(failed == [true, true])
            }
        }
    }

    @Test(arguments: Writer.all)
    func `Every tool that writes gives up without a change`(writer: Writer) async throws {
        try await withBibFile(Self.old) { bibFile in
            let lock = try OtherProgram(locking: bibFile)
            defer { lock.release() }
            let server = try await CheBiblatexMCPServer(fileWait: .milliseconds(50))
            #expect(try await server.handleToolCall(writer.call(bibFile)).isError == true)
            #expect(try String(contentsOfFile: bibFile, encoding: .utf8) == Self.old)
        }
    }

    // spectra-scenario: bib-file-changes / The file cannot be locked / A named pipe
    @Test func `What cannot be locked is not changed`() throws {
        let pipe = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).path(percentEncoded: false)
        try #require(mkfifo(pipe, 0o600) == 0)
        defer { unlink(pipe) }
        var carriedOut = false
        let error = #expect(throws: BibFileLock.Failure.self) {
            try BibFileLock(limit: .seconds(180)).hold(pipe) { carriedOut = true }
        }
        #expect(error?.localizedDescription.contains(pipe) == true)
        #expect(!carriedOut)
    }

    // MARK: - Reading

    /// The server does not wait for a lock at all, so a tool that asks for one gets an error.
    // spectra-scenario: bib-file-changes / A tool reads a locked file / The tools that read
    @Test(arguments: [
        "bib_list_entries", "bib_get_entry", "bib_search", "bib_validate", "bib_diff_zotero", "bib_import",
        "bib_fix_entry", "bib_normalize",
    ])
    func `Calls that only read do not wait`(tool: String) async throws {
        try await withBibFile(Self.old) { bibFile in
            let server = try await CheBiblatexMCPServer(fileWait: .zero)
            var arguments: [String: Value] = [
                "file_path": .string(bibFile), "key": "old", "query": "made-up",
                "text": "Doe, J. (2020). A made-up title. Journal of Examples, 1(2), 3–4.",
                // Does not exist, so that no real database is read. The error for that comes after the .bib file is read.
                "zotero_db_path": .string(bibFile + ".sqlite"),
            ]
            if tool == "bib_import" { arguments["file_path"] = nil }
            let unlocked = try await server.handleToolCall(.init(name: tool, arguments: arguments))
            let lock = try OtherProgram(locking: bibFile)
            defer { lock.release() }
            let locked = try await server.handleToolCall(.init(name: tool, arguments: arguments))
            #expect(locked.content == unlocked.content)
            #expect(locked.isError == unlocked.isError)
            #expect((locked.isError == true) == (tool == "bib_diff_zotero"), "\(locked.content)")
        }
    }

    // spectra-scenario: bib-file-changes / There is nothing to change / A key that is already there
    @Test func `An addition of a key that is there waits as well`() async throws {
        try await withBibFile(Self.old) { bibFile in
            let server = try await CheBiblatexMCPServer(fileWait: .milliseconds(50))
            let call = CallTool.Parameters(name: "bib_add_entry", arguments: ["file_path": .string(bibFile), "key": "old"])
            let lock = try OtherProgram(locking: bibFile)
            #expect(try await server.handleToolCall(call).isError == true)
            lock.release()
            #expect(try await server.handleToolCall(call).isError == false)
        }
    }

    /// The lock must not change what a client is told about a path that cannot be read.
    @Test(arguments: Writer.all)
    func `A file that does not exist gives the error of a read`(writer: Writer) async throws {
        let path = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).bib").path(percentEncoded: false)
        let server = try await CheBiblatexMCPServer(fileWait: .seconds(180))
        let read = try #require(throws: (any Error).self) { try String(contentsOfFile: path, encoding: .utf8) }
        let result = try await server.handleToolCall(writer.call(path))
        #expect(result.isError == true)
        #expect(result.content == [.text("Error: \(read.localizedDescription)")])
        #expect(!FileManager.default.fileExists(atPath: path))
    }

    // MARK: - Helpers

    private func withBibFile<T>(_ text: String, _ body: (String) throws -> T) throws -> T {
        let path = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).bib").path(percentEncoded: false)
        defer { unlink(path) }
        try text.write(toFile: path, atomically: true, encoding: .utf8)
        return try body(path)
    }

    private func withBibFile<T>(_ text: String, _ body: (String) async throws -> T) async throws -> T {
        let path = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).bib").path(percentEncoded: false)
        defer { unlink(path) }
        try text.write(toFile: path, atomically: true, encoding: .utf8)
        return try await body(path)
    }
}

/// A program that has locked a file. A lock belongs to an open file, so one in this process keeps out others here too.
private final class OtherProgram: Sendable {
    private let file: Int32
    private let replacing = Atomic(false)
    /// Whether this is about to replace the file, or has done so. The lock does not cover the new file, so from then on
    /// others can lock it.
    var isReplacing: Bool { replacing.load(ordering: .sequentiallyConsistent) }

    init(locking path: String) throws {
        file = open(path, O_RDONLY | O_CLOEXEC)
        try #require(file >= 0)
        try #require(flock(file, LOCK_EX | LOCK_NB) == 0)
    }

    func release() { close(file) }

    /// On a thread of its own, so that a tool that waits cannot keep this from running.
    func replaceAndRelease(_ path: String, with text: String, after delay: TimeInterval) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            Thread.detachNewThread {
                Thread.sleep(forTimeInterval: delay)
                self.replacing.store(true, ordering: .sequentiallyConsistent)
                let result = Result { try text.write(toFile: path, atomically: true, encoding: .utf8) }
                self.release()
                continuation.resume(with: result)
            }
        }
    }
}
