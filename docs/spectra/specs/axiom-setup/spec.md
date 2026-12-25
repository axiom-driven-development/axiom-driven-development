# axiom-setup Specification

## Purpose

A repository starts an axiom set the same way every time, and people change it through a guided procedure. This capability covers the `init` command and the two skills of the plugin.

## Requirements

### Requirement: Init creates an empty valid set

`axioms init` SHALL create the folder with `axioms.yml` and a `README.md` that explains the fields, the four kinds of amendment and the commands, and SHALL then run the build. The result SHALL pass `axioms check`. It SHALL NOT create any axiom. When the folder already contains `axioms.yml`, or its `README.md` or index exists, it SHALL change nothing, exit 1 and report `exists`. When git never knew a set in the folder, a rule file that says it was generated from it is that of another repository, and SHALL be reported with code `not-generated`. When the first build fails, it SHALL take away what it wrote and report what the build reports.

#### Scenario: A repository without axioms

- **WHEN** `axioms init` runs in a repository with no `axioms/` folder
- **THEN** the folder and the index exist and `axioms check` exits 0

#### Scenario: Init runs twice

- **WHEN** `axioms init` runs in a repository that already has a set
- **THEN** it exits 1, reports `exists`, and no file changes

#### Scenario: The rules of another repository are there already

- **WHEN** `.claude/rules/axioms/` was copied from another repository, whose set is in `axioms/` too, and `axioms init` runs
- **THEN** it exits 1, reports `not-generated`, and no file changes

#### Scenario: The first build fails

- **WHEN** the folder already holds an axiom and a hand-written file is where its rule file would go
- **THEN** `axioms init` exits 1, reports `not-generated`, and no file changes

---
### Requirement: The init skill sets up a repository and adds its first axioms

The `axiom-init` skill SHALL run `axioms init`, SHALL look for checks in the repository that read `.claude/rules/` and show the user any that read only its top level before choosing `rules_dir`, and SHALL offer to write axioms the user states. It SHALL NOT invent an axiom, including a principle to stand above a rule the user states, and SHALL NOT move or rewrite existing rule files without the user's agreement. Claude Code loads a rule file with `paths` only when it reads, edits or writes a matching file, so the skill SHALL give no `paths` to an axiom about deleting, moving, running or creating files.

No executable check: a model reads the text of the skill, so no automatic test observes it; it was checked by reading the skill against the scenarios, by trial runs, and by the owner setting up a repository and amending an axiom.

#### Scenario: The repository already has hand-written rules

- **WHEN** `.claude/rules/` holds hand-written files
- **THEN** the skill leaves them in place and lists them as candidates for conversion

#### Scenario: The user states no axiom

- **WHEN** the user asks only for the folder
- **THEN** the skill stops after `axioms check` passes and creates no axiom file

#### Scenario: The axiom forbids deleting files

- **WHEN** the user states that nothing under `data/` is to be deleted without asking
- **THEN** the skill writes the axiom without `paths`, so that it is loaded in every session

#### Scenario: The user states a rule and no principle

- **WHEN** the user states one rule and names no principle behind it
- **THEN** the skill writes the rule without `derives_from`, shows the `no-parent` notice, and creates no principle

---
### Requirement: The amend skill takes an amendment through every layer

The `axiom-amend` skill SHALL determine which of the four kinds an amendment is, SHALL put each existing example of the axiom to the new wording and show the user every verdict that changes, SHALL edit the file, run `axioms build`, and propose a commit message with the trailer. For `narrow` and `repeal` it SHALL show what is no longer covered and wait for the user's agreement before editing.

No executable check: a model reads the text of the skill, so no automatic test observes it; it was checked by reading the skill against the scenarios, by trial runs, and by the owner setting up a repository and amending an axiom.

#### Scenario: A rewording changes a verdict

- **WHEN** the user asks for a restatement and `A1-v2` is no longer a violation under the new wording
- **THEN** the skill says that the amendment narrows `A1`, names `A1-v2`, and waits for the user's agreement before editing

---
### Requirement: The plugin finds the tool or says how to get it

The plugin SHALL provide a launcher named `axioms`. The launcher SHALL run an installed binary of the version the plugin expects. When none is found it SHALL exit 2 and print how to build the tool from source with the Swift toolchain. It SHALL NOT download or build anything by itself.

#### Scenario: The binary is missing

- **WHEN** the launcher runs on a machine without the binary
- **THEN** it exits 2 and prints the build instructions
