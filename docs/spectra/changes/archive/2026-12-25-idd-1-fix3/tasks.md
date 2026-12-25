## 1. The wait at the end of the input

- [x] 1.1 The server answers what it has read before it ends: `Sources/CheBiblatexMCPCore/AnsweringTransport.swift` reads messages with the types of the SDK; verification: the new cases in `Tests/CheBiblatexMCPTests/AnsweringTransportTests.swift` and the 300 random sessions in `Tests/CheBiblatexMCPTests/AnsweringTransportRandomTests.swift` fail before the change and pass after it.
- [x] 1.2 The server stops waiting after 30 seconds and leaves out a last line without its newline; verification: `The server gives up on a tool that does not end` and `A last line without its newline is not a message` pass, and the wait of the built server is measured.

## 2. What the SDK does

- [x] 2.1 A cancelled request gets no answer; verification: `A cancelled request gets no answer` passes.
- [x] 2.2 Every answer is a line of its own; verification: `Answers stay whole when the client reads late` passes; with 0.11.0, 4 of 60 answers could not be read.
- [x] 2.3 Failures are reported in the answer, for each kind of message that is refused and for one item of a batch; verification: `A message that cannot be carried out gets an error` and `The other items of a batch are carried out when one cannot be read` pass.

## 3. Documents

- [x] 3.1 `CHANGELOG.md` names every kind of difference between the answers of the two versions; verification: content review against the comparison of the two versions.
