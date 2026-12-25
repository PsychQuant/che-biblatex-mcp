## 1. Tests

- [x] 1.1 A change keeps the changes of other servers, through a linked folder: verification: `A path through a linked folder has the same lock` in `Tests/CheBiblatexMCPTests/BibFileChangeTests.swift` passes.
- [x] 1.2 A tool that cannot get the lock writes nothing: tests cover the limit of 10 seconds and two calls that wait; verification: `A server waits for at most 10 seconds` and `Calls that wait do so one after another` pass, and the second fails when the calls wait at the same time.
- [x] 1.3 Reading does not wait: the test covers all calls that the requirement names and compares their answers, and a second one covers a key that is already there; verification: `Calls that only read do not wait` and `An addition of a key that is there waits as well` pass.

## 2. The error and the documents

- [x] 2.1 The error for a file that stays locked says that another program has kept it locked (`Sources/CheBiblatexMCPCore/BibFileLock.swift`); verification: content review, and all tests pass.
- [x] 2.2 [after: 2.1] `CHANGELOG.md` and `README.md` state the limits of the lock, and the README says from which version on there is one; verification: content review against the spec.
