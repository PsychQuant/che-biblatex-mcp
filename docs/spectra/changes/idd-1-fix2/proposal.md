## Problem

The second review of issue 1 found cases in which the wait at the end of the input does not do what the spec says:

- In a debug build, the server stays for as long as a tool is blocked, not for 30 seconds.
- Some messages that break the protocol make the server lose an answer, or wait for one that never comes: an id that is used twice, a cancellation that the SDK does not accept, a batch with an item that is not a message, an answer that has a method.
- The spec does not say that a request with the id of a running one is refused, which is new with `swift-sdk` 1.0.0.

## Root Cause

`run()` belongs to the actor on which the tools run. When the transport stops waiting, `run()` cannot return before the tool leaves that actor. And `AnsweringTransport` kept a set of ids and read the messages more simply than `Server` does.

## Proposed Solution

- `run()` leaves the actor.
- `AnsweringTransport` counts the answers that each id still gets, and reads requests, answers, cancellations and batches as `Server` does.
- The spec, the tests and the changelog state the refused id.

## Non-Goals (optional)

- Running the tools off the actor, so that one does not hold up another: they ran one at a time before as well.

## Success Criteria

- The new tests of the transport and of the blocked tool fail before the change and pass after it, except the one of the refused id, which describes the SDK.

## Impact

- Affected specs: stdio-server
- Affected code:
  - Modified: Sources/CheBiblatexMCPCore/AnsweringTransport.swift, Sources/CheBiblatexMCPCore/Server.swift, Tests/CheBiblatexMCPTests/AnsweringTransportTests.swift, Tests/CheBiblatexMCPTests/StdioServerProcessTests.swift, CHANGELOG.md
  - New: (none)
  - Removed: (none)
