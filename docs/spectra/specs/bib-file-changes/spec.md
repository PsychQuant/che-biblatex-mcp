# bib-file-changes Specification

## Purpose

How the tools change a `.bib` file when several servers use the same file at the same time. Every client session starts a server of its own, so two sessions that work on one file are enough.

## Requirements

### Requirement: A change keeps the changes of other servers

A tool that changes a `.bib` file SHALL hold an exclusive lock (`flock`) on the file from before it reads the file until after it has written it. It SHALL start from the text that the file has once the tool holds the lock. The tools that change a file are `bib_add_entry`, `bib_update_entry`, `bib_delete_entry`, `bib_import` with a `file_path`, and `bib_fix_entry` and `bib_normalize` with `apply`.

This covers the programs that take the lock, and the path that they are given. It does not cover:

- A program that does not take the lock. It can overwrite a change. When it replaces the file while a tool works, two tools can also work at the same time, and one of their changes can be lost.
- A path that is a symbolic link to the file, or a hard link. A write puts a new file in the place of the link, so the two paths lead to different files afterwards. A path through a linked folder is covered.

#### Scenario: Two servers add to one file

- **WHEN** two servers get additions with different keys for the same file at the same time
- **THEN** every entry whose addition was answered with success is in the file

##### Example: Forty additions for each server

- **GIVEN** an empty file and two servers
- **WHEN** each server gets 40 additions with keys of its own, without waiting for the answers
- **THEN** the keys in the file are the keys of the additions that were answered with success

#### Scenario: Another program replaces the file while a tool waits

- **WHEN** a tool is called while another program holds the lock, and that program puts a new file with a change of its own in the place of the old one before it releases the lock
- **THEN** the file has both changes

##### Example: Each tool that writes

- **GIVEN** a file with an entry `old`, and a program that holds the lock on the file
- **WHEN** the tool of a row is called, and the program then replaces the file by one that also has an entry `other`, and releases the lock
- **THEN** the file has the entry `other` and the change of the tool

| Tool | Change |
| --- | --- |
| `bib_add_entry` | a new entry `new` |
| `bib_import` | a new entry `new` |
| `bib_update_entry` | `old` has the note `changed` |
| `bib_delete_entry` | `old` is gone |
| `bib_fix_entry` with `apply` | the field names of `old` are in upper case |
| `bib_normalize` with `apply` | the field names of `old` are in upper case |

#### Scenario: The file is reached through a linked folder

- **WHEN** a tool gets a path through a symbolic link to the folder of the file
- **THEN** it takes the same lock as a tool that gets the direct path

##### Example: The direct path is locked

- **GIVEN** a program that holds the lock on a file by its direct path
- **WHEN** a tool that writes is called with the path through a linked folder
- **THEN** the tool does not get the lock

#### Scenario: Several programs replace the file one after another

- **WHEN** programs that wait for the lock get it one after another, and each replaces the file
- **THEN** each starts from the text that the one before it has written

##### Example: Eight counters

- **GIVEN** a file with the number 0
- **WHEN** eight threads each take the lock 50 times, and each time read the number and replace the file by one with the next number
- **THEN** the number is 400

---
### Requirement: A tool that cannot get the lock writes nothing

A tool that changes a file SHALL answer with an error, and SHALL NOT write to the file, when it has not got the lock after 10 seconds, or when the file cannot be locked. While the tool waits, the server does not answer other tool calls of its client. Each call has 10 seconds of its own, so calls that wait do so one after another, also when they are for different files. A cancelled call can still wait.

A program needs only read access to the file to hold the lock.

#### Scenario: The file stays locked

- **WHEN** another program holds the lock for longer than the tool waits
- **THEN** the answer is an error that names the file, and the file has not changed

##### Example: An addition to a file that stays locked

- **GIVEN** a server, and a program that holds the lock on an empty file
- **WHEN** the server gets a `bib_add_entry` for the file
- **THEN** the answer comes after 10 seconds or more, it is an error, and the file is still empty

#### Scenario: Several calls wait

- **WHEN** a server gets several calls that have to wait
- **THEN** each of them waits for its own time, one after another

##### Example: Two calls for two locked files

- **GIVEN** a server in which a tool waits for at most half a second, and two files that stay locked
- **WHEN** it gets an addition for each of them at the same time
- **THEN** both have their error after one second or more

#### Scenario: The file cannot be locked

- **WHEN** the path leads to something that does not support the lock
- **THEN** the change is not carried out, and there is an error

##### Example: A named pipe

- **GIVEN** the path of a named pipe
- **WHEN** the lock for it is requested
- **THEN** there is an error, and nothing has been carried out under the lock

---
### Requirement: Reading does not wait

These calls SHALL NOT wait for the lock: `bib_list_entries`, `bib_get_entry`, `bib_search`, `bib_validate`, `bib_diff_zotero`, `bib_import` without a `file_path`, and `bib_fix_entry` and `bib_normalize` without `apply`. They get the text from before a change or from after it, because a change replaces the file in one step.

The other calls wait, also when it turns out that there is nothing to change: the tool only knows that after it has read the file.

#### Scenario: A tool reads a locked file

- **WHEN** one of these calls comes while another program holds the lock
- **THEN** the tool answers from the text that the file has

##### Example: The tools that read

- **GIVEN** a file with an entry `old`, and a program that holds the lock on the file
- **WHEN** each of the calls named above is made
- **THEN** it has the same answer as without the lock

#### Scenario: There is nothing to change

- **WHEN** a tool that writes is called for a locked file, and the file already is as the call wants it
- **THEN** the tool waits for the lock

##### Example: A key that is already there

- **GIVEN** a file with an entry `old`, and a program that keeps it locked
- **WHEN** `bib_add_entry` is called with the key `old`
- **THEN** the answer is an error, and not that the entry was skipped
