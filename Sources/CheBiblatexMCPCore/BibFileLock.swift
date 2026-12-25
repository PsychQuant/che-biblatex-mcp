// Sources/CheBiblatexMCPCore/BibFileLock.swift
// Keeps two servers from changing the same .bib file at the same time.

import Darwin
import Foundation

/// An exclusive lock on a file, for reading it, changing the text, and writing it back.
///
/// Every client session has a server of its own, so two of them can change one file at the same time. Without a lock,
/// both start from the same text, and the later write replaces the earlier one. The lock is `flock`, which is only
/// kept by programs that ask for it. It ends with the process that holds it, so nothing is left behind.
struct BibFileLock {
    struct Failure: LocalizedError {
        let errorDescription: String?
    }

    /// How long to wait for another program. The server does not run another tool in the meantime.
    let limit: Duration

    /// Runs `body` while this process alone holds the lock on the file at `path`.
    ///
    /// Throws without running `body` when the file cannot be opened or locked, or stays locked for longer than `limit`.
    func hold<T>(_ path: String, _ body: () throws -> T) throws -> T {
        let deadline = ContinuousClock.now + limit
        while true {
            if let file = try openedFile(at: path) {
                defer { close(file) } // Releases the lock.
                if flock(file, LOCK_EX | LOCK_NB) == 0 {
                    // Writing puts a new file at the path. If that happened since the file was opened, this is the
                    // lock of the old file, which nobody else asks for.
                    if isFile(file, at: path) { return try body() }
                } else if errno != EWOULDBLOCK, errno != EINTR {
                    throw Failure(errorDescription: "Nothing was written: "
                        + "\(path) could not be locked (\(String(cString: strerror(errno)))).")
                }
            }
            guard ContinuousClock.now < deadline else {
                throw Failure(errorDescription: "Nothing was written: "
                    + "another program is changing \(path), and has kept it locked. Try again.")
            }
            usleep(5_000)
        }
    }

    /// Nil when the file could not be opened but can be read, as when it has appeared just now.
    private func openedFile(at path: String) throws -> Int32? {
        // Without waiting for a writer, if this is a pipe.
        let file = open(path, O_RDONLY | O_NONBLOCK | O_CLOEXEC)
        if file >= 0 { return file }
        // Throws the error that a client gets from a tool that reads.
        _ = try String(contentsOfFile: path, encoding: .utf8)
        return nil
    }

    private func isFile(_ file: Int32, at path: String) -> Bool {
        var opened = stat(), current = stat()
        return fstat(file, &opened) == 0 && stat(path, &current) == 0
            && opened.st_dev == current.st_dev && opened.st_ino == current.st_ino
    }
}
