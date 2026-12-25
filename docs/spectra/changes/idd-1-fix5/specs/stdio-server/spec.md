## ADDED Requirements

### Requirement: Requests without an answer have no order

The server can carry out and answer the requests that have no answer yet in any order, also those of one batch, and also a request that comes after a batch. A request that the client sends after the answer to another one SHALL find what the other one has written.

#### Scenario: Requests that depend on each other

- **WHEN** a client waits for the answer to a request, and then sends one that needs what the first one has written
- **THEN** the server carries out the second request on what the first one has written

##### Example: An update after the answer

- **GIVEN** a server in a session of the version 2025-03-26, and an empty `.bib` file
- **WHEN** the client sends a batch that adds the entry `doe2020`, waits for its answer, and then calls `bib_update_entry` for that entry
- **THEN** the update succeeds, and the file holds the new title

## MODIFIED Requirements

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
