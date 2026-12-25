## 1. The client that is gone

- [x] 1.1 The server answers what it has read before it ends, and exits with status 1 also when nobody reads its error output (`Sources/CheBiblatexMCP/main.swift`); verification: `The server reports a tool that does not end when its client is gone` fails before the change and passes after it.

## 2. What the spec covers

- [x] 2.1 Messages that follow the protocol are covered, and no requirement is about others; verification: content review of `docs/spectra/specs/stdio-server/spec.md`.
- [x] 2.2 The server answers the handshake and tool requests, also in a batch; verification: `Each request of a batch is answered` passes.
- [x] 2.3 Failures are reported in the answer, for requests that follow the protocol; verification: `A request that cannot be carried out gets an error` passes.

## 3. Documents

- [x] 3.1 A cancelled request gets no answer, every answer is a line of its own: the spec and `CHANGELOG.md` say what the end of the input does to a cancelled call; `CHANGELOG.md` lists the known differences for messages that break the protocol, and says that the list is not complete; verification: content review.
