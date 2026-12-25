## Problem

The fourth review of issue 1 found that a request in a batch that also has a `result` or `error` member is no longer carried out with `swift-sdk` 1.0.0, and that no document says so. It was the third round in a row that was blocked by a change of the SDK that the spec did not state. It also found that the server ends with SIGPIPE instead of status 1 when its client is gone and a tool is blocked, and two sentences on cancelled calls that are wrong.

## Root Cause

The spec tried to say what happens to messages that break the protocol. The SDK decides that, in more cases than a spec can list, so each review found one more. SIGPIPE: `main.swift` writes the error to standard error, and the default action of the signal ends the process before `exit(1)`.

## Proposed Solution

- The spec says which messages follow the protocol, and covers those. All others are left to the SDK, without a guarantee. The changelog lists the known differences for them and says that the list is not complete.
- `main.swift` ignores SIGPIPE before it writes the error.
- The spec and the changelog say what happens to a cancelled call that waits for another one, and at the end of the input.

## Non-Goals

- Any change to what the server does with messages that break the protocol. The tests that show what the SDK does with some of them stay, without a scenario of the spec.

## Success Criteria

- A test with a blocked tool and a client that has closed the output and the error output fails before the change and passes after it.
- A batch in a session of 2025-03-26 is answered, with a test.
- No requirement says what happens to a message that breaks the protocol.

## Impact

- Affected specs: stdio-server
- Affected code:
  - Modified: Sources/CheBiblatexMCP/main.swift, Sources/CheBiblatexMCPCore/AnsweringTransport.swift (a comment), Tests/CheBiblatexMCPTests/StdioServerProcessTests.swift, Tests/CheBiblatexMCPTests/AnsweringTransportTests.swift, CHANGELOG.md
  - New: (none)
  - Removed: (none)
