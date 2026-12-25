## Problem

The first review of issue 1 found that the move to `swift-sdk` 1.0.0 changed more than the idle server, and that the spec does not say so:

- Requests that arrive together with the end of the input get no answer. 1.0.0 cancels the running requests when the input ends; before, some were answered.
- A message longer than 16 MiB ends the server.
- The form of some errors, the status when the input cannot be read, and text arguments of the form `data:…,…` changed.

## Root Cause

`Server` runs until the message stream of its transport ends, and then cancels what still runs. `StdioTransport` ends that stream as soon as the input ends, or when a message is longer than its default limit. The other changes come from the SDK's stricter reading of messages and arguments.

## Proposed Solution

- A transport around `StdioTransport` that ends the stream when every request has its answer, after at most 30 seconds.
- No limit to the length of a message, as before.
- Requirements, tests and changelog lines for the changes that stay, which follow the protocol more closely than before.

## Non-Goals (optional)

- The old form of the errors: the new one is what the protocol asks for.
- Requests that are nested so deeply that decoding them ends the server (issue 3 of this repository).

## Success Criteria

- The tests of requests at the end of the input and of a long message fail before the change of the transport and pass after it.
- All tests pass.

## Impact

- Affected specs: stdio-server
- Affected code:
  - Modified: Package.swift, Sources/CheBiblatexMCPCore/Server.swift, Tests/CheBiblatexMCPTests/StdioServerProcessTests.swift, README.md, CHANGELOG.md
  - New: Sources/CheBiblatexMCPCore/AnsweringTransport.swift, Tests/CheBiblatexMCPTests/AnsweringTransportTests.swift
  - Removed: (none)
