## Problem

The fifth review of issue 1 found that `swift-sdk` 1.0.0 carries out the requests of a batch at the same time and does not let later messages wait for the batch, while 0.11.0 carried them out in order. No document says so, and a client that follows the protocol can notice it: an update in the same batch as the addition of its entry can fail. It also found a test of a cancelled call that cancels the call before its tool starts, a requirement whose reason for having no check is wrong, and four smaller gaps in the documents.

## Root Cause

Neither the spec nor the changelog spoke about the order of requests. JSON-RPC 2.0 lets a server carry out a batch in any order, so the order of 0.11.0 was never promised. For separate requests there was no order before either: both versions start a task for each.

## Proposed Solution

- The spec says that requests without an answer have no order, and that a request sent after an answer finds what the answered one has written.
- The test of a cancelled call uses a handler that says when it has started. The test with the built server stays, for a call that is cancelled at once.
- An Example and a test for the messages that the transport passes on unchanged, instead of the line that said why there is none.
- The spec limits integers to 64 bits. The changelog names the order, the end of a cancelled call, and `capabilities.experimental`.

## Non-Goals

- Keeping the order of 0.11.0 for batches, or giving separate requests one.
- Any change of the program.

## Success Criteria

- The two tests of a cancelled request, the test of an update after an answer and the test of the messages passed on pass; the one with the built server fails with the server of 0.11.0.
- No requirement promises an order that the server does not keep.

## Impact

- Affected specs: stdio-server
- Affected code:
  - Modified: Tests/CheBiblatexMCPTests/StdioServerProcessTests.swift, Tests/CheBiblatexMCPTests/AnsweringTransportTests.swift, Tests/CheBiblatexMCPTests/AnsweringTransportRandomTests.swift, CHANGELOG.md
  - New: Tests/CheBiblatexMCPTests/CancellationTests.swift
  - Removed: (none)
