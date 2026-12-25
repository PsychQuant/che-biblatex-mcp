## ADDED Requirements

### Requirement: The server answers what it has read before it ends

When its standard input ends while requests are running, the server SHALL answer them before it exits, except for the requests that the client has cancelled. It SHALL wait for these answers for at most 30 seconds and SHALL then exit with status 1, so that a request that does not end keeps no process running after its client is gone.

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

- **GIVEN** a transport with a limit of 20 milliseconds that has read one request
- **WHEN** the input ends and nothing answers the request
- **THEN** the end of the input arrives as an error, which ends the server with status 1

#### Scenario: A cancelled request

- **WHEN** the client cancels a request and the standard input ends
- **THEN** the server does not wait for an answer to that request

##### Example: Cancelled before the input ends

- **GIVEN** a transport that has read one request and its cancellation
- **WHEN** the input ends and nothing answers the request
- **THEN** the input ends without an error

### Requirement: Messages have no length limit

The server SHALL read a message whatever its length. The default limit of the SDK, 16 MiB, SHALL NOT apply.

#### Scenario: A long message

- **WHEN** a client sends a message that is longer than the SDK's default limit
- **THEN** the server answers it

##### Example: Longer than the SDK's default limit

- **GIVEN** a server that has finished the handshake
- **WHEN** the client sends a `ping` of more than 17 MiB
- **THEN** the server answers it, and exits with status 0 when the input ends

### Requirement: Failures are reported in the answer

The result of a tool call that failed SHALL have `isError` set to true. A message that cannot be carried out SHALL be answered with a JSON-RPC error that has the id of the message, or null when the message has no id that can be read. Neither SHALL end the session.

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

### Requirement: Text arguments are used as sent

The server SHALL use the text of an argument as the client sent it, also when the text has the form of a `data:` URL.

#### Scenario: Text that looks like a data URL

- **WHEN** a client passes such a text to a tool
- **THEN** the tool gets the whole text

##### Example: The title of a new entry

- **GIVEN** an empty `.bib` file
- **WHEN** the client calls `bib_add_entry` with the title `data: survey of mothers, 2020`
- **THEN** the file holds an entry with that title

## MODIFIED Requirements

### Requirement: The server ends with its input

The server SHALL run until its standard input ends, also when the client no longer reads its output. It SHALL then exit with status 0 once every request has its answer, so that no process is left behind when the client is gone. It SHALL exit with status 1 when it cannot read its input.

#### Scenario: The input ends while the server is idle

- **WHEN** the standard input of an idle server ends
- **THEN** the server exits with status 0

##### Example: End after the handshake

- **GIVEN** a server that has finished the handshake
- **WHEN** the client closes the input
- **THEN** the server exits with status 0

##### Example: End before any request

- **GIVEN** a server that has received nothing
- **WHEN** the client closes the input
- **THEN** the server exits with status 0

#### Scenario: The client stops reading

- **WHEN** the client closes the output of the server and keeps the input open
- **THEN** the server runs on until the input ends

##### Example: A request after the output is closed

- **GIVEN** a server that has finished the handshake, and whose output the client has closed
- **WHEN** the client sends a `ping` and closes the input
- **THEN** the server exits with status 0

#### Scenario: The input cannot be read

- **WHEN** reading the standard input fails
- **THEN** the server exits with status 1

##### Example: A directory as the input

- **GIVEN** a server whose standard input is a directory
- **WHEN** it starts
- **THEN** it exits with status 1
