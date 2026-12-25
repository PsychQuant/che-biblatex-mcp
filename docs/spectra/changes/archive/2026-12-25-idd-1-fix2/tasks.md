## 1. The wait at the end of the input

- [x] 1.1 The server answers what it has read before it ends, also with a blocked tool (`Sources/CheBiblatexMCPCore/Server.swift`): a test blocks a tool of the built server and closes the input; verification: `The server gives up on a tool that does not end` fails before the change and passes after it.
- [x] 1.2 The transport (`Sources/CheBiblatexMCPCore/AnsweringTransport.swift`) waits for exactly the answers that `Server` sends; verification: the three tests in `Tests/CheBiblatexMCPTests/AnsweringTransportTests.swift` fail before the change in the new cases and pass after it.

## 2. What the SDK refuses

- [x] 2.1 Failures are reported in the answer: a test sends two requests with one id; verification: `An id is refused while its request is running` passes.

## 3. Documents

- [x] 3.1 [after: 1.1, 1.2] `CHANGELOG.md` states the refused id, the error -32602 for every request, and the CPU time measured with the final code; verification: content review against the spec and the measurement.
