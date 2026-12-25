# axiom-amendment Specification

## Purpose

Axioms are amended in place, like statutes, with one current text and the old text left to version control. This capability makes every amendment say what it does to the coverage of the axiom, so that nothing stops being covered without notice.

## Requirements

### Requirement: An axiom file is never deleted and an id is never reused

An axiom that no longer holds SHALL be repealed by setting `status: repealed` and `replaced_by`, and its file SHALL stay. `--base` SHALL compare the commits of the base and `HEAD`, not the working tree. Git's name for a folder it tracks SHALL be used, because the disk can write it in another case or with accents composed differently. When the base has no set in the folder, but has one in another folder that holds none at `HEAD`, and an axiom of it has the same id and the same one line or a same example as one here, the set was moved and SHALL be compared with that folder. With it, an id present at the base and absent at `HEAD` SHALL be reported with code `id-removed`. Returning a repealed axiom to `active` SHALL be reported with code `id-revived`.

#### Scenario: A file is deleted

- **WHEN** `A1_prose.qmd` exists at the base and no file at `HEAD` has the id `A1`
- **THEN** `axioms check --base <rev>` reports `id-removed` for `A1`

#### Scenario: A file is renamed

- **WHEN** `A1_prose.qmd` becomes `A1_text.qmd` with the same id
- **THEN** `axioms check --base <rev>` does not report `id-removed`

#### Scenario: The folder of the set is renamed

- **WHEN** `axioms/` at the base is `policy/` at `HEAD` and the file of `A2` is gone
- **THEN** `axioms check --dir policy --base <rev>` reports `id-removed` for `A2`

#### Scenario: Another set goes away

- **WHEN** the base has only a set in `demo/`, and `HEAD` has only one in `axioms/`, and their axioms share an id and nothing else
- **THEN** `axioms check --base <rev>` prints a `no-base-set` notice that names `demo`

#### Scenario: The disk writes the folder differently from git

- **WHEN** git knows the folder as `axioms/` and the disk has it as `Axioms/`
- **THEN** `axioms check --base <rev>` compares it as `axioms/`, whichever name is given

---
### Requirement: An amendment is recorded in a commit trailer

A change to an axiom that exists at the base SHALL be recorded by a trailer in a commit between the base and `HEAD`, in the form `Axiom-Amendment: <id> <kind> [<example id> ...]`. The kind SHALL be one of four, and the list is closed: `restate` (covers the same cases), `extend` (covers everything it did and more), `narrow` (stops covering some cases), `repeal` (withdrawn). A change is any difference in the axiom's fields after inheritance, its prose or its examples, ignoring white space. White space next to a Chinese or Japanese character SHALL count as none, because wrapping a line there adds a space that no reader sees. A change without a trailer SHALL be reported with code `no-amendment`, and a malformed trailer or an unknown id with code `amendment-form`. An id is known when an axiom, or an example of the axiom, had it at the base, at `HEAD`, in a commit between them, or where a branch of the range began; an id that only stands in the text is not. A new axiom SHALL need no trailer. A trailer SHALL say something about its own commit and those before it, never about a later one.

#### Scenario: A trailer names something that only stands in the text

- **WHEN** the trailer is `Axiom-Amendment: A2 restate` and the set has `A23` but never had `A2`
- **THEN** `axioms check --base <rev>` reports `amendment-form`

#### Scenario: Prose is edited without a trailer

- **WHEN** the one line of `A1` differs from the base and no commit in the range has a trailer for `A1`
- **THEN** `axioms check --base <rev>` reports `no-amendment` for `A1`

#### Scenario: Only white space differs

- **WHEN** a paragraph of `A1` is re-wrapped and nothing else changes
- **THEN** `axioms check --base <rev>` accepts it without a trailer

#### Scenario: A Chinese paragraph is re-wrapped

- **WHEN** a paragraph of Chinese text in `A1` gains a line break and nothing else changes
- **THEN** `axioms check --base <rev>` accepts it without a trailer

#### Scenario: An axiom is inserted between two others

- **WHEN** `A2-1` is added between `A2` and `A3`
- **THEN** `axioms check --base <rev>` accepts it without a trailer

---
### Requirement: A wrong or undone trailer is put right by a later commit

Commits that others already have are not rewritten, so nothing the check reports about a trailer SHALL need that.

- A trailer SHALL no longer count, neither for nor against a change, when a later commit gave the axiom back a form it had before the trailer's commit and not at it.
- A malformed trailer, or one that names an unknown example, SHALL not be reported when a later commit that does not change the axiom has a well-formed trailer for it. One that names no known axiom SHALL not be reported when a later commit has a well-formed trailer for an axiom that it does not change.
- A `narrow` or `repeal` trailer whose claim the axiom does not bear out SHALL no longer count when a later commit that does not change the axiom has a trailer for it that names at least the same examples. For `repeal`, a later `repeal` that is borne out does the same.

The correcting commit has to leave the axiom unchanged, and can be empty, because an amendment that merely comes later would hide what the wrong trailer was about.

#### Scenario: An amendment is reverted

- **WHEN** `A1` is repealed with its trailer and a later commit reverts that
- **THEN** `axioms check --base <rev>` accepts it, and a trailer for `A1` after that is judged as if it were the first

#### Scenario: A state between the base and HEAD comes back

- **WHEN** `A1` is restated, `A1-v2` is removed with a trailer, that commit is reverted, and `A1-v2` is removed again without one
- **THEN** `axioms check --base <rev>` reports `example-unnamed` for `A1-v2`

#### Scenario: An older amendment is reverted under a newer one

- **WHEN** `A1-v2` is removed with a trailer, the prose is restated, the first commit is reverted, and `A1-v2` is removed again without a trailer
- **THEN** `axioms check --base <rev>` reports `example-unnamed` for `A1-v2`

#### Scenario: The base has part of the branch already

- **WHEN** a branch removes `A1-v2` with the right trailer, that commit is also picked onto the base, and the base is merged into the branch
- **THEN** `axioms check --base <rev>` accepts the branch

#### Scenario: An unrelated amendment follows a wrong trailer

- **WHEN** a commit exempts a case with the trailer `Axiom-Amendment: A1 narrow`, and a later one moves a comma with `Axiom-Amendment: A1 restate`
- **THEN** `axioms check --base <rev>` still reports `kind-mismatch`

#### Scenario: A wrong trailer is followed by a right one

- **WHEN** a commit rewords `A1` with the trailer `Axiom-Amendment: A1 reworded` and an empty commit has `Axiom-Amendment: A1 restate`
- **THEN** `axioms check --base <rev>` accepts it

---
### Requirement: Every example an amendment touches is named

An example that exists at the base and at `HEAD` is absent, has the other class, or has different text SHALL be named in a trailer of its axiom, in a commit in which it is as it is at `HEAD` and since which it has not been otherwise. One that is not SHALL be reported with code `example-unnamed`. The kind SHALL agree with what happened to the examples, and a disagreement SHALL be reported with code `kind-mismatch`:

| Kind | Examples removed | violation to compliant | compliant to violation | Names at least one example |
|---|---|---|---|---|
| `restate` | refused | refused | refused | no |
| `extend` | refused | refused | accepted | no |
| `narrow` | accepted | accepted | refused | yes, one removed, changed to compliant, or added as compliant |
| `repeal` | accepted | accepted | accepted | no |

An axiom that is new in the range needs no trailer, but a `narrow` trailer for it SHALL name an example too. The kind `repeal` SHALL be given in a commit in which the axiom is repealed and before which it was not, and an axiom that is active at the base and repealed at `HEAD` SHALL have one; either one without the other SHALL be reported with code `kind-mismatch`.

When one axiom has several trailers in the range, an action SHALL be accepted if the kind of one that names the example, in a commit since which the action has stood, accepts it. The same holds for the trailer of a repeal.

#### Scenario: A trailer comes before what it says

- **WHEN** an empty commit has the trailer `Axiom-Amendment: A1 repeal`, the next one corrects it, and a later commit repeals `A1` without a trailer
- **THEN** `axioms check --base <rev>` reports `kind-mismatch`

#### Scenario: An example is dropped under a restatement

- **WHEN** `A1-v2` is removed and the trailer is `Axiom-Amendment: A1 restate A1-v2`
- **THEN** `axioms check --base <rev>` reports `kind-mismatch`

#### Scenario: An example disappears unmentioned

- **WHEN** `A1-v2` is removed and the trailer is `Axiom-Amendment: A1 narrow A1-v1`
- **THEN** `axioms check --base <rev>` reports `example-unnamed` for `A1-v2`

#### Scenario: A narrowing names nothing

- **WHEN** the trailer is `Axiom-Amendment: A2 narrow` with no example id
- **THEN** `axioms check --base <rev>` reports `kind-mismatch`

#### Scenario: A repeal is announced but the axiom stays active

- **WHEN** the trailer is `Axiom-Amendment: A1 repeal` and `A1` is still active at `HEAD`
- **THEN** `axioms check --base <rev>` reports `kind-mismatch`

##### Example: narrowing the measurement rule

- **GIVEN** rule `A2` says measurement rows are only added to, never edited, and `A2-v2`, "the interpretation of an old row is corrected in place", is a violation
- **WHEN** the text now excludes interpretations, `A2-v2` becomes a `compliant` block, and the commit has `Axiom-Amendment: A2 narrow A2-v2`
- **THEN** `axioms check --base <rev>` accepts the change

---
### Requirement: The check says what it did not verify

`axioms check --base` SHALL list, as notices that do not change the exit code, each amended axiom with the examples that kept their class, which a reader has to judge against the new wording, including those whose text changed, with code `judge-examples`, and each amended axiom that had no example at the base, with code `no-base-example`. It SHALL also list what it did not compare: changes to the axiom files, the folder metadata or `axioms.yml` that are not committed, and axiom files in a repository inside the folder, with code `uncommitted`; a base without this set, with code `no-base-set`; and a file at the base with a mistake that kept part of it from being read, with code `unreadable-base`. It SHALL NOT state that coverage is preserved.

#### Scenario: A principle without examples is amended

- **WHEN** `P1` has no examples and is amended with `Axiom-Amendment: P1 restate`
- **THEN** the check exits 0 and prints a `no-base-example` notice for `P1`

#### Scenario: The amendment is not committed yet

- **WHEN** `A1` is edited in the working tree and not committed
- **THEN** `axioms check --base <rev>` prints an `uncommitted` notice

#### Scenario: The base has no set

- **WHEN** the set was created after the base revision
- **THEN** `axioms check --base <rev>` exits 0 and prints a `no-base-set` notice

---
### Requirement: A base that cannot be read stops the check

When the base revision is unknown, is not an ancestor of `HEAD`, or is missing from a shallow clone, `axioms check --base` SHALL exit 2 with code `base`, and SHALL NOT report the set as valid.

#### Scenario: The clone is shallow

- **WHEN** the base commit is not in the local history
- **THEN** the check exits 2, reports `base`, and says to fetch the history
