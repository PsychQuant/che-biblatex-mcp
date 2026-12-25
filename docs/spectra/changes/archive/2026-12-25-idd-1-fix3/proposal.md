## Problem

The third review of issue 1 found two kinds of gaps:

- The spec, the changelog and the steps for other servers did not state all changes of behaviour that come with `swift-sdk` 1.0.0: a cancelled request gets no answer, some values in `_meta` and in the parameters of a tool call are refused, a batch with an item that cannot be read is carried out in part, and answers no longer mix when the client reads slowly.
- At the end of the input, `AnsweringTransport` took some messages that break the protocol for something else than `Server` does, so that an answer was lost or the server waited for nothing.

## Root Cause

The changes were collected from the migration guide of the SDK and from what the reviews met, not from the changelog of the SDK, which names more, and not by comparing the two versions. And `AnsweringTransport` had its own rules for reading a message, which differ from those of the SDK in cases that nobody had thought of.

## Proposed Solution

- `AnsweringTransport` decodes messages with the types of the SDK. A message with an id that can be read is waited for unless it is an answer, so a mistake makes the server wait and report it instead of dropping an answer without a word.
- A test sends random messages to a session whose input ends at once and to one whose input stays open, and requires every answer of the second from the first.
- The same 1,664 messages went to both versions of the server. The spec and the changelog name every kind of difference in the answers.

## Non-Goals (optional)

- Answering a last line that has no newline: the server did not do so before either.
- Stopping a tool whose request is cancelled.

## Success Criteria

- The random test and the new cases of the transport fail before the change and pass after it.
- Every kind of difference between the two versions is in the spec and in the changelog.

## Impact

- Affected specs: stdio-server
- Affected code:
  - Modified: Sources/CheBiblatexMCPCore/AnsweringTransport.swift, Tests/CheBiblatexMCPTests/AnsweringTransportTests.swift, Tests/CheBiblatexMCPTests/StdioServerProcessTests.swift, CHANGELOG.md
  - New: Tests/CheBiblatexMCPTests/AnsweringTransportRandomTests.swift
  - Removed: (none)
