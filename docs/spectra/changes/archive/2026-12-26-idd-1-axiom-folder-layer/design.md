## Context

The repository holds a plugin skeleton and no behaviour. Issue #1 records the measured facts this design rests on (F1 to F15 in its Diagnosis). The ones that shape the design:

- Claude Code loads every `.md` file under `.claude/rules/`, recursively, with its whole body, and reads only `paths` from the header. It does not rank rules against each other.
- Quarto skips hidden directories, so an axiom folder under `.claude/` is invisible to it (measured 2026-12-20, Quarto 1.10.19).
- Quarto merges `_metadata.yml` into each file: for a scalar the file wins; a list is the folder's items followed by the file's items (measured 2026-12-20).
- pandoc's JSON output carries both the YAML header and the example blocks. Under the same machine load, reading 16 files with pandoc directly was about 17 times faster than through the `quarto` command (measured; absolute times were not usable because the machine was busy).

## Goals / Non-Goals

**Goals:**

- One place to edit an axiom; every other form generated and mechanically comparable.
- An amendment cannot drop coverage without saying so.
- Usable by anyone with their own axioms, without che-axiom-systems and without Quarto.

**Non-Goals:**

- Deciding by machine whether an example still gets the same verdict under new wording. The tool guarantees that a changed example is named; a reader judges the verdict.
- Signing, notarizing and releasing the binary. That needs the owner's credentials and is a separate release step.

## Decisions

### One qmd file per axiom is the only source

Settled by the maintainer in issue #1. The fields live under one top-level key, `axiom`, so they cannot collide with Quarto's own keys.

### The tool reads through pandoc

pandoc gives the header and the example blocks as JSON, so the project does not write a Markdown or YAML parser. It is found as `pandoc` on `PATH`, then as `quarto pandoc`. With neither, the tool stops and says how to install one. Pandoc parses the strings of a YAML header as Markdown and takes only the metadata of a defaults file literally (its manual says so; measured 2026-12-25, pandoc 3.10). The tool therefore passes the header as a temporary defaults file, and in the same call as a header, because pandoc warns of a repeated key only there. A defaults file can also name programs to run, so the header is indented below `metadata`, and a header with a line break other than a line feed, which could leave that indentation, is refused before pandoc sees it.

### The folder is axioms at the repository root by default

It must be outside hidden directories. `axioms/axioms.yml` holds the two output locations, so a repository whose own checks read only the top level of `.claude/rules/` can write there.

### An axiom declares its kind

There are two kinds, `principle` and `rule`. Kind is not computed from depth: depths on different branches are not comparable, so ranking by depth gives arbitrary results. A principle outranks a rule when they conflict. A conflict inside one kind is a defect, repaired by narrowing one of the two. The generated rule file states this, because Claude Code itself applies no order.

### A rule may stand without a parent, and the check lists it

A rule is often written right after something went wrong, before the principle behind it is clear. Refusing such a rule would make people write an empty principle to satisfy the tool. The rule is therefore valid, and every check lists it, so the missing principle stays visible. It is a notice and not a problem, because a repository in this state is still usable and its continuous integration has to pass.

### The amendment record is a commit trailer

The text of an axiom says what holds now, and history belongs to version control, so the record of a change goes in the commit: `Axiom-Amendment: A2 narrow A2-v1`. git reads trailers natively. Alternatives: a field in the axiom file puts history back into the document; a separate change log is a second hand-kept file.

### Coverage is checked through example ids

An example that disappears, changes class or changes wording must be named in the trailer. Because every rule must carry at least one example of each class, there is always something to check against. Principles may have none; amending such a principle still needs a trailer, and the tool reports that no example was available to check.

A trailer speaks for an example, or for a repeal, only while that stands as the trailer's commit left it. A revert therefore needs no trailer, and a loss that comes back after a revert has to be announced again. A trailer that was wrong when it was written is put right by a later commit that leaves the axiom as it is, so nobody has to rewrite commits that others already have.

### Ids allow insertion without renumbering

An id is capital letters and a number, with one optional suffix: `A2`, then `A2-1` for one inserted after it. The device follows Article 10 of the Central Regulation Standard Act of Taiwan, which keeps the number of a deleted article and numbers an inserted one after its predecessor.

### Defaults of this proposal

The maintainer has settled the source format and the amendment rule. The following are this proposal's defaults; each can change without touching the two settled points. The second one changed on 2026-12-25 from "a rule must derive from at least one axiom"; the note of that date on issue #1 records the maintainer's answer.

| Default | Alternative |
|---|---|
| Two kinds, `principle` and `rule` | a third kind above principle |
| A rule may have no parent, and every check lists it | refuse a rule with no parent |
| The amendment record is a commit trailer | a field in the file, or a change log |
| Every rule has at least one violation and one compliant example | examples optional, unchecked amendments reported |
| Rule files go to `.claude/rules/axioms/` | the top level of `.claude/rules/` |
| The tool is named `axioms` | another name |

## Implementation Contract

**Behavior.** `axioms init` creates a folder that passes `axioms check`. `axioms build` writes the index and rule files. `axioms check` exits 0 when the set is valid and current, 1 when it found problems, and 2 when it could not run. `axioms check --base <rev>` also checks amendments between that revision and `HEAD`.

**Interface.** Every problem is one line on standard error: `<file>: <code>: <message>`, where `<code>` is one of the codes named in the specs. A notice is one line in the form `<file>: notice: <code>: <message>` and never changes the exit code. `--json` prints problems and notices as one JSON array on standard output, each with a `level` of `problem` or `notice`.

**Failure modes.** Missing pandoc, an unreadable folder, an unknown base revision a shallow clone without the base, a wrong command line (code `usage`) and a file that cannot be read or written (code `io`) are exit 2, never exit 0. Generated files are replaced only when they carry the marker line; a file without it is refused and left alone.

**Acceptance criteria.** Each scenario in the specs has a test. `axioms build` run twice produces identical bytes. The worked example (one principle with two rules) passes `check`, and each refused edit in the amendment spec is rejected with its code.

**In scope.** The four capabilities, the Swift package, the two skills, continuous integration on macOS and Linux, and the address update. **Out of scope.** The non-goals above and the signed release.

## Risks / Trade-offs

- [GitHub shows `.qmd` as raw text] → the generated index is Markdown and lists every axiom with its one line.
- [A squash merge can drop trailers] → `check --base` runs on the pull request's own commits, before the merge; the default branch is checked for validity and currency only.
- [pandoc versions could differ in JSON output] → the tool reads only block class and id, header values and inline text; the tests run against the pandoc that continuous integration installs.
- [A generated file does not say which repository it came from, because many sets are in `axioms/`] → the build deletes only rule files with the names it gives, in its own `rules_dir`, and lists every other; `init` stops at generated files when git never knew a set there.
- [Rules are context, not enforcement] → stated in the skill; hooks stay out of scope.
