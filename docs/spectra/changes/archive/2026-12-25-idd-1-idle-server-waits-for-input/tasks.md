## 1. Tests of the built server

- [x] 1.1 An idle server waits for input: a test starts the built server and requires one interval without a context switch, then an answer to `ping`; verification: the test `An idle server stops being scheduled until input arrives` fails with swift-sdk 0.11.0 and passes with 1.0.0.
- [x] 1.2 The server ends with its input: tests close the input after the handshake and before any request; verification: `The server exits when its input ends` and `The server exits when its input ends before any request` pass.
- [x] 1.3 The server answers the handshake and tool requests: tests cover the table of versions, the list of tools and one call on a made-up file; verification: `Initialize negotiates the protocol version` and `Tools are listed and called` pass.

## 2. The new SDK

- [x] 2.1 [after: 1.1] The package builds with swift-sdk 1.0.0 (`Package.swift`, `Sources/CheBiblatexMCPCore/Server.swift`) and keeps the handshake behaviour; verification: `swift test` passes, the existing tests unchanged.

## 3. Documents

- [x] 3.1 [after: 2.1] A reader of `README.md` finds the requirements of the new version, and `CHANGELOG.md` states the change under an unreleased heading; verification: content review against `Package.swift`.
