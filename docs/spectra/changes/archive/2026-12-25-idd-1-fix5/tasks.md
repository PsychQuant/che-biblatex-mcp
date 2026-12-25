## 1. The order of requests

- [x] 1.1 Requests without an answer have no order: the spec and `CHANGELOG.md` say it, and what a client does instead; verification: `A request sent after an answer sees what the answered one wrote` passes.

## 2. Tests that test what they say

- [x] 2.1 A cancelled request gets no answer, when its handler has started (`Tests/CheBiblatexMCPTests/CancellationTests.swift`) and when it is cancelled at once; verification: `A running request that is cancelled gets no answer` passes, with a run without the cancellation that gets an answer; `A call that is cancelled at once gets no answer` fails with the server of 0.11.0 and passes with this one.
- [x] 2.2 Messages that follow the protocol are covered, and all messages are passed on unchanged; verification: `Messages that break the protocol are passed on unchanged` passes.

## 3. Documents

- [x] 3.1 `CHANGELOG.md` says that the end of the input can cut off a cancelled call, and that `capabilities.experimental` with an object is accepted; the spec limits integers to 64 bits; verification: content review.
