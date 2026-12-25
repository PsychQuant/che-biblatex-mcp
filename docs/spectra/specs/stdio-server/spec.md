# stdio-server Specification

## Purpose

How the server process behaves towards the MCP client that starts it and talks to it over standard input and output: when it runs, when it ends, and what it answers.

## Requirements

### Requirement: An idle server waits for input

While no request is running, the server SHALL wait until its standard input is readable. It SHALL NOT wake up at intervals to look for input.

#### Scenario: No input after the handshake

- **WHEN** the handshake is finished and the client sends nothing
- **THEN** the server goes quiet, and it answers the next request

##### Example: One quiet interval

- **GIVEN** a server that has finished the handshake
- **WHEN** its context switches are counted over up to 20 intervals of 0.5 seconds without input
- **THEN** the count does not change in at least one interval, and a `ping` sent afterwards is answered


<!-- @trace
source: idd-1-idle-server-waits-for-input
updated: 2026-12-25
code:
  - CHANGELOG.md
  - Package.swift
  - README.md
  - Sources/CheBiblatexMCPCore/Server.swift
  - Tests/CheBiblatexMCPTests/StdioServerProcessTests.swift
-->

---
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

---
### Requirement: The server answers the handshake and tool requests

The server SHALL answer `initialize` with the requested protocol version when it supports that version, and with 2025-11-25 when it does not. It SHALL list its tools and SHALL run them on request.

#### Scenario: Protocol version

- **WHEN** a client sends `initialize`
- **THEN** the answer names the protocol version of the session

##### Example: Requested and answered versions

| Requested | Answered |
| --- | --- |
| 2024-11-05 | 2024-11-05 |
| 2025-03-26 | 2025-03-26 |
| 2025-06-18 | 2025-06-18 |
| 2025-11-25 | 2025-11-25 |
| 2026-07-28 | 2025-11-25 |
| 1999-01-01 | 2025-11-25 |

#### Scenario: Tools

- **WHEN** a client lists the tools and calls one
- **THEN** the server answers both requests

##### Example: List the entries of a file

- **GIVEN** a `.bib` file with one entry, `doe2020`
- **WHEN** the client sends `tools/list`, and then calls `bib_list_entries` with that file
- **THEN** the list holds the 11 `bib_` tools, and the answer of the call names `doe2020` and its title

<!-- @trace
source: idd-1-idle-server-waits-for-input
updated: 2026-12-25
code:
  - CHANGELOG.md
  - Package.swift
  - README.md
  - Sources/CheBiblatexMCPCore/Server.swift
  - Tests/CheBiblatexMCPTests/StdioServerProcessTests.swift
-->

---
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

---
### Requirement: Messages have no length limit

The server SHALL read a message whatever its length. The default limit of the SDK, 16 MiB, SHALL NOT apply.

#### Scenario: A long message

- **WHEN** a client sends a message that is longer than the SDK's default limit
- **THEN** the server answers it

##### Example: Longer than the SDK's default limit

- **GIVEN** a server that has finished the handshake
- **WHEN** the client sends a `ping` of more than 17 MiB
- **THEN** the server answers it, and exits with status 0 when the input ends

---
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

---
### Requirement: Text arguments are used as sent

The server SHALL use the text of an argument as the client sent it, also when the text has the form of a `data:` URL.

#### Scenario: Text that looks like a data URL

- **WHEN** a client passes such a text to a tool
- **THEN** the tool gets the whole text

##### Example: The title of a new entry

- **GIVEN** an empty `.bib` file
- **WHEN** the client calls `bib_add_entry` with the title `data: survey of mothers, 2020`
- **THEN** the file holds an entry with that title
