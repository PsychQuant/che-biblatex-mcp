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

The server SHALL exit with status 0 when its standard input ends, so that no process is left behind when the client is gone.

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