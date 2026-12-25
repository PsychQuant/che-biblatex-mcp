## MODIFIED Requirements

### Requirement: The server answers what it has read before it ends

When its standard input ends while requests are running, the server SHALL answer them before it exits, except for the requests that the client has cancelled. It SHALL wait for these answers for at most 30 seconds and SHALL then exit with status 1, so that a request that does not end keeps no process running after its client is gone, not even one whose tool is blocked.

#### Scenario: The input ends while requests are running

- **WHEN** the standard input ends right after a client has sent requests
- **THEN** the server answers all of them, and then exits with status 0

##### Example: Requests and the end in one write

- **GIVEN** a server that has received nothing
- **WHEN** the client writes `initialize` and 20 `tools/list` requests at once and closes the input
- **THEN** the server writes 21 results and exits with status 0

#### Scenario: A request that does not end

- **WHEN** the standard input ends and a request gets no answer within the limit
- **THEN** the server stops waiting and reports the failure

##### Example: No answer within the limit

- **GIVEN** a transport with a limit of 20 milliseconds that has read one request, alone, next to a batch item that is not a message, or followed by a cancellation that the SDK does not accept
- **WHEN** the input ends and nothing answers the request
- **THEN** the end of the input arrives as an error

##### Example: A tool that does not end

- **GIVEN** a server that has finished the handshake, and a tool call that is blocked
- **WHEN** the client closes the input
- **THEN** the server exits with status 1 after the limit

##### Example: One answer for an id that is used twice

- **GIVEN** a transport with a limit of 20 milliseconds that has read two requests with the same id
- **WHEN** the input ends and one answer with that id is sent
- **THEN** the end of the input arrives as an error

#### Scenario: A cancelled request

- **WHEN** the client cancels a request and the standard input ends
- **THEN** the server does not wait for an answer to that request

##### Example: Cancelled before the input ends

- **GIVEN** a transport that has read one request and its cancellation, in two messages, or in one batch that has the cancellation first
- **WHEN** the input ends and nothing answers the request
- **THEN** the input ends without an error

### Requirement: Failures are reported in the answer

The result of a tool call that failed SHALL have `isError` set to true. A message that cannot be carried out SHALL be answered with a JSON-RPC error that has the id of the message, or null when the message has no id that can be read. This includes a request with the id of one that is still running. A message with a result or an error is itself an answer and gets none. None of these SHALL end the session.

#### Scenario: A tool call fails

- **WHEN** a client calls a tool and the tool fails
- **THEN** the result says so

##### Example: A call without its arguments

- **GIVEN** a server that has finished the handshake
- **WHEN** the client calls `bib_get_entry` with no arguments
- **THEN** the result has `isError` set to true

#### Scenario: A request cannot be carried out

- **WHEN** a client sends a message that cannot be read or asks for something that the server does not have
- **THEN** the server answers with an error, and answers the next request

##### Example: Messages and errors

| Message | Id in the answer | Error code |
| --- | --- | --- |
| Text that is not JSON | null | -32700 |
| `ping` with the id 1.5 | null | -32600 |
| `ping` without `jsonrpc` | that of the message | -32600 |
| A method that does not exist | that of the message | -32601 |
| `tools/call` without a name | that of the message | -32602 |
| `tools/list` for the protocol version 2026-07-28 in `_meta` | that of the message | -32022 |

#### Scenario: An id that is in use

- **WHEN** a client sends a request with the id of one that is still running
- **THEN** the server refuses the second one and answers the first

##### Example: Two requests with one id

- **GIVEN** a server with a tool call that is blocked
- **WHEN** the client sends a `ping` with the id of that call, and the tool call then goes on
- **THEN** the server answers the `ping` with the error -32600, and then the tool call with its result
