# Changelog

## [Unreleased]

### Fixed
- An idle server no longer wakes up every 10 ms to look for input: `swift-sdk` 1.0.0 waits until there is some. Measured over 60 seconds without a request, the mean CPU time per server went from 375 ms to 0.09 ms.
- Requests that arrive together with the end of the input are answered before the server exits. It stops waiting after 30 seconds, and then exits with status 1.
- Answers no longer run into each other when the client reads more slowly than the server writes.
- A text argument of the form `data:…,…` is used as sent. It was dropped without a message: `bib_add_entry` with such a title wrote an entry without a title.
- `initialize` is accepted when `capabilities.experimental` holds an object. It was refused with -32603.
- Two servers that change the same `.bib` file at the same time no longer lose a change. The tools that write now lock the file (`flock`) from before they read it until they have written it. Without the lock, when two servers each added an entry at about the same time, one of the two was missing in 453 of 932 trials, although both were reported as added. With the lock, none was missing in 932 trials.

### Changed
- A tool that writes waits while another program keeps the file locked. After 10 seconds it answers with an error and has not written anything. The server does not answer other tool calls in the meantime, and several calls that have to wait do so one after another. Tools that read do not wait.
- A tool that writes answers with an error when the file cannot be locked, as on a volume without `flock`.
- The lock only works between programs that take it. An editor, a program that syncs files, or an earlier version of this server can still overwrite a change.
- The lock does not help when a session opens the file through a symbolic or hard link to it: as before, a write puts a new file in the place of the link, and the two sessions then work on different files. A path through a linked folder is fine.
- Requires macOS 15 and, to build, Swift 6.2.3, as `swift-sdk` 1.0.0 does. The protocol versions that clients can use are the same as before. 0.4.0 is the last version for macOS 14.
- `isError` is left out when a tool call has not failed.
- A request that the client cancels gets no answer; it used to get one. As before, its tool can still run, also when the call was waiting for another one, and what the tool writes stays. When the input ends, the server does not wait for such a tool and can cut it off.
- The requests of a batch are carried out at the same time, and messages after a batch do not wait for it. They were carried out in order. An update in the same batch as the `bib_add_entry` of its entry can now fail with "Entry not found". Only the protocol version 2025-03-26 has batches.
- No order is guaranteed for requests that have no answer yet, in a batch or not: wait for the answer to a request before you send one that depends on it. For separate requests this is not new. When an update was sent right after the `bib_add_entry` of its entry, without waiting for the answer, it failed in 61 of 900 cases with 0.4.0 and in 75 of 900 now, measured on a very busy Mac. No entry was lost in 1,200 cases of up to 8 additions at once, with either version.
- A request that names a protocol version in `_meta` that the server does not have, 2026-07-28 included, gets -32022. The name was ignored, and the request was answered.
- The server exits with status 1 when it cannot read its input (was 0). When a client closes only the output, the server runs on until its input ends; it used to end with SIGPIPE at the next answer.
- What happens to a message that breaks the protocol is left to `swift-sdk`, is not guaranteed, and can change with its version. These changes from 0.4.0 are known; the list is not complete:
  - A request with the id of one that is still running gets -32600; both were answered.
  - A request is refused with -32602 when `progressToken` in its `_meta` is not a string or an integer, when the protocol version in its `_meta` is not a string or is empty, or when `task`, `inputResponses` or `requestState` of a tool call has the wrong type. These were ignored, and the request was answered. Other parameters that cannot be read give -32602 (was -32603).
  - A message that is JSON but breaks the protocol gives -32600: without `jsonrpc` or `method` (was -32700), or with an id that is null (was answered), or a fraction or of another type (was ignored).
  - An error for a message without an id that can be read has a null id (was a random one). So has the error for a message with a `result` or an `error`, but no method, that cannot be read (had the id of the message).
  - In a batch with an item that cannot be read, that item gets -32600 and the others are carried out. The whole batch was refused. An item with a `result` or an `error` that can be read, but no method, gets no answer; it made the whole batch fail.
  - A request in a batch that also has an `error` that cannot be read, null included, gets -32600, and one that also has an `error` that can be read, or a `result`, null included, gets no answer. Neither is carried out; both were.

## [0.4.0] - 2026-03-06

### Changed
- **Architecture: shared `biblatex-apa-swift` module** — Extracted 6 core files (`BibParser`, `BibWriter`, `BibValidator`, `APADataModel`, `APARuleEngine`, `ZoteroDiff`) into the [`biblatex-apa-swift`](https://github.com/kiki830621/biblatex-apa-swift) Swift package. This shared module is now also used by `che-zotero-mcp`, eliminating code duplication between the two servers.
- Server.swift uses `@_exported import BiblatexAPA` to re-export all symbols — existing tool behavior is fully backward-compatible.
- Version bump: 0.3.1 → 0.4.0

## [0.3.1] - 2026-03-06

### Fixed
- `countBraces` now skips `\"` (LaTeX umlaut) instead of treating it as a BibTeX quote delimiter — fixes parser merging multiple entries when author names contain `G\"{u}ltas`, `M\"{u}ller`, etc.
- `extractValue` quoted-value branch now handles `\"` inside `"..."` delimited values

### Added
- 3 new parser tests for LaTeX diacritical handling (`\"`, `\'`, `\~`, `\^`, `` \` ``)

## [0.3.0] - 2026-03-06

### Added
- Idempotent `bib_add_entry`: checks for existing citation key before adding; returns "Skipped (duplicate)" if key already exists
- Idempotent `bib_import`: inherits duplicate detection from `addEntry` when appending to file
- `AddEntryResult` struct with `isDuplicate` flag for programmatic status reporting

## [0.2.1] - 2026-03-06

### Changed
- Normalize all entry types and field names to UPPERCASE per biblatex-apa convention (`@article` → `@ARTICLE`, `author` → `AUTHOR`)
- `bib_normalize` / `bib_fix_entry` now uppercase all field keys, not just aliased ones
- `bib_add_entry` / `bib_update_entry` now auto-uppercase entry type and field keys on write
- `BibWriter.serialize` always outputs UPPERCASE entry types and field names
- `BibEntry` accessors use case-insensitive lookup via `OrderedDict.caseInsensitiveValue`

## [0.2.0] - 2026-03-06

### Added
- `bib_fix_entry` — auto-fix entry to APA 7 format (type upgrades, field normalization, author/date formatting)
- `bib_normalize` — batch normalize all entries in a .bib file
- `bib_import` — import plain-text APA citation into BibEntry
- APA 7 data model hardcoded from official `apa.dbx` (v9.17) — 30+ entry types, field definitions
- APA section classifier — identify which APA 7 manual section (10.1–11.10) an entry belongs to (96.5% accuracy on official examples)
- Context-aware PRESENTATION validation: symposium (MAINTITLE) vs standalone (TITLEADDON)
- Official biblatex-apa test suite (382 entries) as reference data
- 20 comprehensive tests covering parser, validator, rule engine, and section classification

### Changed
- BibValidator now uses context-aware recommended fields for @PRESENTATION
- APARuleEngine Phase 8 uses symposium-aware logic

## [0.1.0] - 2026-03-06

### Added
- `bib_list_entries` — list all entries with optional type filter
- `bib_get_entry` — get entry by citation key
- `bib_search` — keyword search across key, title, authors, type
- `bib_validate` — APA 7 field validation (required + recommended fields)
- `bib_add_entry` — add new entry to .bib file
- `bib_update_entry` — update fields on existing entry
- `bib_delete_entry` — delete entry by key
- `bib_diff_zotero` — compare .bib against Zotero SQLite (read-only)
- BibLaTeX parser with nested brace handling and ordered field preservation
- Zotero field mapping (meetingName→EVENTTITLE, presentationType→TITLEADDON, etc.)
