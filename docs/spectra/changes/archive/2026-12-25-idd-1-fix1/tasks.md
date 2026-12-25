## 1. The end of the input and long messages

- [x] 1.1 The server answers what it has read before it ends: a test sends 21 requests and the end of the input in one write; verification: `Requests are answered when the input ends right after them` fails before 1.3 and passes after it.
- [x] 1.2 Messages have no length limit: a test sends a `ping` of more than 17 MiB; verification: `A message longer than 16 MiB is answered` fails before 1.3 and passes after it.
- [x] 1.3 [after: 1.1, 1.2] The transport of the server (`Sources/CheBiblatexMCPCore/AnsweringTransport.swift`, `Sources/CheBiblatexMCPCore/Server.swift`) ends the input when every request has its answer or after the limit, and does not wait for a cancelled request; verification: both tests above and the two tests in `Tests/CheBiblatexMCPTests/AnsweringTransportTests.swift` pass.

## 2. Behaviour that came with the SDK

- [x] 2.1 The server ends with its input: tests cover an input that cannot be read and a client that closes only the output; verification: `The server reports an input that it cannot read` and `The server stays until its input ends when nobody reads its output` pass.
- [x] 2.2 Failures are reported in the answer: tests cover a failed tool call and the table of messages and errors; verification: `A tool call that fails says so in its result` and `A message that cannot be carried out gets an error` pass.
- [x] 2.3 Text arguments are used as sent: a test adds an entry whose title looks like a `data:` URL; verification: `A title that looks like a data URL is written as sent` passes, and the same call loses the title with swift-sdk 0.11.0.

## 3. Documents and small corrections

- [x] 3.1 [after: 1.3] `CHANGELOG.md` states each change of behaviour, and `README.md` names the last version for macOS 14; verification: content review against the spec.
- [x] 3.2 The idle test says which servers it does not notice, the tool test passes an unencoded path, and `Package.swift` asks for one minor version of the SDK; verification: content review, and `swift test` passes.
