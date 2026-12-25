## Problem

When two servers change the same `.bib` file at about the same time, one of the changes can be lost, and both clients are told that they succeeded. Reproduce: start two servers and send each a `bib_add_entry` with its own key for the same file at the same moment. With release builds, one of the two entries was missing in 301 of 620 trials.

## Root Cause

A tool that writes reads the whole file, changes the text, and writes the whole file back. Nothing keeps another server out in between, so both start from the same text and the later write replaces the earlier one.

## Proposed Solution

Each tool that writes holds an exclusive lock on the `.bib` file from before it reads the file until after it has written it. A write puts a new file in the place of the old one, and the lock stays with the old one. So after a tool gets the lock, it checks that the path still leads to the locked file, and starts again when it does not. A tool that cannot get the lock within 10 seconds answers with an error and writes nothing.

## Non-Goals (optional)

- Programs that do not take the lock: editors, sync clients, and earlier versions of this server can still overwrite a change.
- A path that is a link to the `.bib` file: a write replaces the link (issue 8 of this repository).
- A change in `biblatex-apa-swift`: the lock is held around its calls.

## Success Criteria

- The test with two servers that add to one file fails before the change and passes after it.
- The measurement of the issue, repeated with the new build, loses no entry.

## Impact

- Affected specs: bib-file-changes (new)
- Affected code:
  - Modified: Sources/CheBiblatexMCPCore/Server.swift, CHANGELOG.md, README.md
  - New: Sources/CheBiblatexMCPCore/BibFileLock.swift, Tests/CheBiblatexMCPTests/BibFileChangeTests.swift
  - Removed: (none)
