## Problem

Round 1 of the review of issue 5 found that the documents promise more than the lock does. When one session opens the file through a symbolic or hard link, a change can still be missing from the file of the other session, and no document that stays says so. The spec also says that every call that does not change a file does not wait, which is not true for an addition of a key that is already there.

## Root Cause

The limits of the lock were written in the proposal and in comments, and not in the spec, the changelog and the README.

## Proposed Solution

State the limits in the three documents. Name the calls that do not wait, instead of describing them. Say that waiting calls wait one after another. The error for a file that stays locked no longer says that the other program is changing the file, because it may only read it. The way the lock works does not change.

## Non-Goals (optional)

- A write through a link that keeps the link (issue 8 of this repository).

## Success Criteria

- Each statement that is new in the spec is true of the program; those with an Example have a test.

## Impact

- Affected specs: bib-file-changes (modified)
- Affected code:
  - Modified: Sources/CheBiblatexMCPCore/BibFileLock.swift, Sources/CheBiblatexMCPCore/Server.swift, Tests/CheBiblatexMCPTests/BibFileChangeTests.swift, CHANGELOG.md, README.md
  - New: (none)
  - Removed: (none)
