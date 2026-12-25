## 1. Tests

- [x] 1.1 A change keeps the changes of other servers, between two built servers: a test sends each server 40 additions for one file; verification: `Two servers that add to one file lose nothing` in `Tests/CheBiblatexMCPTests/BibFileChangeTests.swift` fails before 2.1 and passes after it.
- [x] 1.2 A change keeps the changes of other servers, for each tool that writes: a test holds the lock, calls the tool, and replaces the file before it releases the lock; verification: `A tool that waited keeps the change of the program it waited for` fails before 2.1 in all six cases and passes after it.
- [x] 1.3 A change keeps the changes of other servers, when the file is replaced again and again: eight threads count in one file; verification: `Changes one after another all count` fails before 2.1 and passes after it.
- [x] 1.4 A tool that cannot get the lock writes nothing: tests cover a file that stays locked and a named pipe; verification: `A tool gives up on a file that stays locked` and `What cannot be locked is not changed` fail before 2.1 and pass after it.
- [x] 1.5 Reading does not wait: a test calls six tools while the file is locked; verification: `Tools that only read do not wait` passes.

## 2. The lock

- [x] 2.1 [after: 1.1, 1.2, 1.3, 1.4, 1.5] The tools that write hold the lock (`Sources/CheBiblatexMCPCore/BibFileLock.swift`, `Sources/CheBiblatexMCPCore/Server.swift`); verification: all tests pass, the existing ones unchanged.
- [x] 2.2 [after: 2.1] The measurement of the issue is repeated with a release build; verification: no entry is lost in its four cases.

## 3. Documents

- [x] 3.1 [after: 2.1] `CHANGELOG.md` states what changes for a client, the wait and its limit, and what the lock does not cover; `README.md` says that several sessions can use one file; verification: content review against the spec.
