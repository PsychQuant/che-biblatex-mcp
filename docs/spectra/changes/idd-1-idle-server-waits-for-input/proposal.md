## Problem

Every idle server keeps using the processor. Reproduce: start the server, finish the handshake, send nothing. Measured with five processes over the same 60 seconds: 347 ms of CPU time and 274 context switches per second in each.

## Root Cause

The stdio transport of `swift-sdk` before 1.0.0 sleeps for 10 ms and reads again when there is no input. This package asks for 0.11.x, so it always gets that loop.

## Proposed Solution

Require `swift-sdk` 1.0.0, which waits until the input is readable instead of polling. That removes the loop itself. The server keeps the handshake configuration, so clients see the same protocol versions as before.

## Non-Goals (optional)

- The protocol version 2026-07-28, which 1.0.0 also offers: a change of what clients see, not part of this fix.
- Requests that are still running when the input ends: both SDK versions leave them unanswered (tracked in issue 2 of this repository).
- A timing test: on a busy Mac it fails without a defect. The check counts context switches instead.

## Success Criteria

- The test of an idle server fails with `swift-sdk` 0.11.0 and passes with 1.0.0.
- All tests pass, the existing ones without changes.

## Impact

- Affected specs: stdio-server
- Affected code:
  - Modified: Package.swift, Sources/CheBiblatexMCPCore/Server.swift, README.md, CHANGELOG.md
  - New: Tests/CheBiblatexMCPTests/StdioServerProcessTests.swift
  - Removed: (none)
