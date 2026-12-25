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

The server SHALL answer `initialize` with the requested protocol version when it supports that version, and with 2025-11-25 when it does not. It SHALL list its tools and SHALL run them on request. In a session of a version that has batches, it SHALL answer each request of a batch.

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

#### Scenario: A batch

- **WHEN** a client sends several requests as one batch
- **THEN** the server answers each of them, in one batch

##### Example: Two requests in a batch

- **GIVEN** a server in a session of the version 2025-03-26, and an empty `.bib` file
- **WHEN** the client sends a batch of a `ping` and a call of `bib_add_entry`
- **THEN** the answer is a batch of two results, and the file holds the entry

---
### Requirement: The server answers what it has read before it ends

When its standard input ends while requests are running, the server SHALL answer them before it exits, except for the requests that the client has cancelled. It SHALL stop waiting after 30 seconds and SHALL then exit with status 1, so that a request that does not end keeps no process running after its client is gone, not even one whose tool is blocked. The status SHALL be the same when nobody reads its output or its error output any more.

Text after the last newline is not a message, and the server SHALL NOT answer it.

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
- **THEN** the end of the input arrives as an error

##### Example: A tool that does not end

- **GIVEN** a server that has finished the handshake, and a tool call that is blocked
- **WHEN** the client closes the input
- **THEN** the server exits with status 1 after the limit

##### Example: A tool that does not end and a client that is gone

- **GIVEN** a server that has finished the handshake, and a tool call that is blocked
- **WHEN** the client closes the output, the error output and the input
- **THEN** the server exits with status 1 after the limit

#### Scenario: Messages of every kind

- **WHEN** the standard input ends right after requests, cancellations and batches, also when messages that break the protocol are among them
- **THEN** each request that follows the protocol, and that is not cancelled, gets its answer

##### Example: Random sessions

- **GIVEN** 300 sessions of up to 6 messages or batches, generated from the seeds 0 to 299: requests that are still running at the end, cancellations, and requests and cancellations with members changed at random
- **WHEN** each session runs once with the input kept open and once with the input ending after the last message
- **THEN** no id has fewer answers in the second run, and the second run ends without an error

#### Scenario: A message without its newline

- **WHEN** the standard input ends in the middle of a line
- **THEN** the server answers the messages before it, and exits with status 0

##### Example: The end in the middle of a line

- **GIVEN** a server that has received nothing
- **WHEN** the client writes `initialize` with a newline and a `ping` without one, and closes the input
- **THEN** the server answers `initialize` only, and exits with status 0

#### Scenario: A cancelled request

- **WHEN** the client cancels a request and the standard input ends
- **THEN** the server does not wait for an answer to that request

##### Example: Cancelled before the input ends

- **GIVEN** a transport that has read one request and its cancellation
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

The result of a tool call that failed SHALL have `isError` set to true; the result of any other call SHALL NOT have it. A call of a tool that the server does not have is a failed call. A request with a method, or for a protocol version, that the server does not have SHALL be answered with a JSON-RPC error that has the id of the request, and SHALL NOT end the session.

#### Scenario: A tool call fails

- **WHEN** a client calls a tool and the tool fails
- **THEN** the result says so

##### Example: A call without its arguments

- **GIVEN** a server that has finished the handshake
- **WHEN** the client calls `bib_get_entry` with no arguments
- **THEN** the result has `isError` set to true

#### Scenario: A request cannot be carried out

- **WHEN** a client sends a request with a method, or for a protocol version, that the server does not have
- **THEN** the server answers with an error, and answers the next request

##### Example: Requests and errors

| Request | Error code |
| --- | --- |
| A method that does not exist | -32601 |
| `tools/list` for the protocol version 2026-07-28 in `_meta` | -32022 |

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

---
### Requirement: A cancelled request gets no answer

The server SHALL NOT answer a request that the client has cancelled while it was running. The cancellation may come too late for the tool of the request, also when that still waits for the tool of another one: the tool can still run, and what it writes stays.

#### Scenario: A request is cancelled while its tool runs

- **WHEN** a client cancels a request that is running
- **THEN** the client gets no answer to that request

##### Example: The tool ends after the cancellation

- **GIVEN** a server that has started to carry out a request
- **WHEN** the client cancels the request, and the request then goes on to its end
- **THEN** the request gets no answer; without the cancellation it gets one

#### Scenario: A request is cancelled before its tool runs

- **WHEN** a client cancels a tool call right after it has sent it
- **THEN** the client gets no answer to that call, and the server goes on with the next one

##### Example: The next call is answered first

- **GIVEN** a server that has finished the handshake
- **WHEN** the client sends a tool call and its cancellation, and then calls `bib_list_entries`
- **THEN** the next answer of a tool call is the one of `bib_list_entries`

---
### Requirement: Every answer is a line of its own

The server SHALL write each answer as one line that no other answer interrupts, also when the client reads more slowly than the server writes. When the input ends, the answer to a request that has been cancelled while it was being written can be cut off.

#### Scenario: A client that reads late

- **WHEN** a client sends so many requests that their answers do not fit into the pipe, and starts to read later
- **THEN** it can read every answer

##### Example: Sixty lists of the tools

- **GIVEN** a server that has finished the handshake
- **WHEN** the client sends 60 `tools/list` requests and starts to read one second later
- **THEN** it reads 60 lines, and each is a result

---
### Requirement: Messages that follow the protocol are covered

The other requirements hold for messages that follow the protocol. A message follows it when it is one JSON-RPC 2.0 request, notification or answer, or a batch of them, and its members have the types that the protocol gives them, in the version of the session or in the version that defines the member. A request uses an id that the client has not used before in the session. A cancellation names a request that the client has sent before.

The server reads integers of 64 bits. The protocol sets no limit, but a message with a larger integer as an id or a progress token is not covered either.

The SDK reads the messages and carries them out. In between, the server SHALL NOT change them, not even one that is not covered. What the SDK does with a message that is not covered is not guaranteed, and can change with the version of the SDK. `CHANGELOG.md` names the changes that are known; its list is not complete.

#### Scenario: A message that breaks the protocol

- **WHEN** a client sends a message that breaks the protocol
- **THEN** the server leaves it to the SDK

##### Example: Passed on as it came

- **GIVEN** the text `not JSON`, a number, an empty batch, a request without `jsonrpc`, one with an id of `1.50`, and one that names two methods
- **WHEN** `AnsweringTransport`, which stands between the reading and the carrying out, gets them
- **THEN** it passes each of them on byte for byte

---
### Requirement: Requests without an answer have no order

The server can carry out and answer the requests that have no answer yet in any order, also those of one batch, and also a request that comes after a batch. A request that the client sends after the answer to another one SHALL find what the other one has written.

#### Scenario: Requests that depend on each other

- **WHEN** a client waits for the answer to a request, and then sends one that needs what the first one has written
- **THEN** the server carries out the second request on what the first one has written

##### Example: An update after the answer

- **GIVEN** a server in a session of the version 2025-03-26, and an empty `.bib` file
- **WHEN** the client sends a batch that adds the entry `doe2020`, waits for its answer, and then calls `bib_update_entry` for that entry
- **THEN** the update succeeds, and the file holds the new title
