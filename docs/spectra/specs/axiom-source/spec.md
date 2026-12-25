# axiom-source Specification

## Purpose

An axiom set is a folder of `.qmd` files, one per axiom, that is the only place the axioms of a repository are edited. This capability fixes the folder, the fields, how fields are inherited, and which derivations are valid.

## Requirements

### Requirement: An axiom set is a visible folder described by axioms.yml

An axiom set SHALL be a folder that contains `axioms.yml`. The default folder SHALL be `axioms/` at the repository root, and `--dir` SHALL select another. `axioms.yml` SHALL hold exactly the keys `format` (the integer 1), `index` and `rules_dir`, the last two being paths relative to the repository root. A path that leaves the repository, directly or through a symbolic link, SHALL be refused with code `outside-repo`. A folder whose path from the repository root has a component that begins with a dot SHALL be refused with code `hidden-dir`, because Quarto skips hidden directories; an axiom file in a hidden subfolder SHALL be reported with the same code. A missing key or an unusable value in `axioms.yml` SHALL be reported with code `config-key`. A folder that git tracks SHALL go by git's name for it, and another by the name on disk, so that the generated files are the same on every machine. A symbolic link inside the folder SHALL be reported with code `symlink`, because git and the tool would read different things through it. Outside a git repository every command SHALL exit 2 with code `no-repo`, and without `axioms.yml` in the folder `build` and `check` SHALL exit 2 with code `no-set`.

#### Scenario: The folder is inside a hidden directory

- **WHEN** `axioms check --dir .claude/axioms` runs
- **THEN** it exits 2 and reports `hidden-dir`

#### Scenario: The folder is written in another case on disk

- **WHEN** the set is in `Axioms/` on a disk that ignores case, and `axioms check --base <rev>` runs without `--dir`
- **THEN** it finds the set and compares it with the base under the name that git has

#### Scenario: An unknown key in axioms.yml

- **WHEN** `axioms.yml` contains a key other than the three named here
- **THEN** `axioms check` exits 1 and reports `config-key` with that key

#### Scenario: An output path leaves the repository

- **WHEN** `axioms.yml` has `index: ../INDEX.md`
- **THEN** `axioms build` exits 1, reports `outside-repo`, and writes no file

#### Scenario: An output path leaves the repository through a link

- **WHEN** `rules_dir` names a symbolic link to a folder outside the repository
- **THEN** `axioms build` exits 1, reports `outside-repo`, and writes no file

#### Scenario: There is no set

- **WHEN** `axioms check` runs in a repository with no `axioms/axioms.yml`
- **THEN** it exits 2 and reports `no-set`

---
### Requirement: Each axiom is one qmd file with a closed set of fields

Every `.qmd` file in the folder or a subfolder SHALL define exactly one axiom, in the `axiom` map of its YAML header. The fields SHALL be exactly these; any other key in the map SHALL be reported with code `unknown-field`.

| Field | Required | Value |
|---|---|---|
| `id` | yes | matches `^[A-Z]+[1-9][0-9]*(-[1-9][0-9]*)?$`, unique in the set |
| `kind` | yes | `principle` or `rule` |
| `one_liner` | yes | one line of inline Markdown, at most 200 characters |
| `derives_from` | no | list of ids |
| `when` | no | list of situations in which the axiom is to be read |
| `paths` | no | list of glob patterns the axiom applies to |
| `scope` | no | free text naming where the axiom holds |
| `status` | no | `active` (the default) or `repealed` |
| `replaced_by` | for a repealed axiom | list of ids, or the word `none` |

The file name SHALL begin with the id followed by `.` or `_`. A missing or malformed field, a field that is given twice, a header that is not valid YAML, and a `replaced_by` that names an id not in the set or is given for an active axiom SHALL be reported with code `field`, a repeated id with `duplicate-id`, and a file name that does not match with `file-name`. Files with the extension `.md` SHALL be ignored. Id order SHALL compare the letters, then the number, then the suffix as a number, an id without a suffix coming first.

#### Scenario: Two files carry the same id

- **WHEN** `A1_first.qmd` and `rules/A1_second.qmd` both have `id: A1`
- **THEN** `axioms check` exits 1 and reports `duplicate-id` naming both files

#### Scenario: A misspelled field

- **WHEN** a file has `derive_from` in its `axiom` map
- **THEN** `axioms check` reports `unknown-field` with `derive_from`

#### Scenario: A quarto key beside the axiom map

- **WHEN** a file has `format: html` at the top level of its header
- **THEN** `axioms check` accepts the file

##### Example: ids

| id | Accepted |
|---|---|
| `A2` | yes |
| `MP12` | yes |
| `A2-1` | yes |
| `a2` | no |
| `A02` | no |
| `A2-1-1` | no |

##### Example: id order

- **GIVEN** the ids `A10`, `A2-1`, `P1`, `A2`
- **WHEN** they are put in id order
- **THEN** the order is `A2`, `A2-1`, `A10`, `P1`

---
### Requirement: Folder fields are inherited the way Quarto inherits them

The `axiom` map of a `_metadata.yml` SHALL apply to every axiom file in that folder and its subfolders, from the set's folder inward. For a scalar field the nearest value SHALL win, the file being nearest. A list field SHALL be the outer items followed by the inner items, a repeated item being kept once at its first place. Only `scope`, `paths` and `when` SHALL be accepted in a `_metadata.yml`; any other field there SHALL be reported with code `metadata-field`.

#### Scenario: A list field is given in both places

- **WHEN** the folder gives `paths: ["docs/**"]` and the file gives `paths: ["src/**"]`
- **THEN** the axiom's paths are `docs/**` followed by `src/**`

#### Scenario: A list item is given in both places

- **WHEN** the folder gives `paths: ["docs/**", "x/**"]` and the file gives `paths: ["src/**", "docs/**"]`
- **THEN** the axiom's paths are `docs/**`, `x/**` and `src/**`

#### Scenario: A scalar field is given in both places

- **WHEN** the folder gives `scope: repo` and the file gives `scope: plugin`
- **THEN** the axiom's scope is `plugin`

#### Scenario: An id in folder metadata

- **WHEN** a `_metadata.yml` gives `axiom.id`
- **THEN** `axioms check` reports `metadata-field`

---
### Requirement: Derivation agrees with kind and has no cycle

Each parent of a rule SHALL be a principle or a rule. A principle SHALL derive only from principles. An absent or empty `derives_from` is valid for both kinds. Every id in `derives_from` SHALL exist in the set. An active axiom SHALL NOT derive from a repealed one. The graph SHALL have no cycle. Violations SHALL be reported with the codes `parent-kind`, `unknown-parent`, `repealed-parent` and `cycle`.

#### Scenario: A principle derives from a rule

- **WHEN** principle `P1` lists rule `A1` in `derives_from`
- **THEN** `axioms check` reports `parent-kind` for `P1`

#### Scenario: A parent has been repealed

- **WHEN** active rule `A3` derives from `A1` and `A1` has status `repealed`
- **THEN** `axioms check` reports `repealed-parent` for `A3`

#### Scenario: Two rules derive from each other

- **WHEN** `A1` derives from `A2` and `A2` derives from `A1`
- **THEN** `axioms check` reports `cycle` naming both ids

---
### Requirement: A rule without a parent is accepted and listed

An active rule with no parent SHALL be valid. Every run of `axioms check` SHALL list each such rule as a notice with code `no-parent`, until the rule names a parent or is repealed. The notice SHALL NOT change the exit code. A principle without a parent, and a repealed rule, SHALL NOT be listed.

#### Scenario: A rule is written before its principle

- **WHEN** active rule `A1` has no `derives_from`, and the set is otherwise valid and current
- **THEN** `axioms check` exits 0 and prints a `no-parent` notice for `A1`

#### Scenario: The rule gains a parent

- **WHEN** principle `P1` is added and `A1` lists it in `derives_from`
- **THEN** `axioms check` prints no `no-parent` notice for `A1`

#### Scenario: A principle stands on its own

- **WHEN** principle `P1` has no `derives_from`
- **THEN** `axioms check` prints no `no-parent` notice for `P1`

---
### Requirement: Examples are blocks with fixed ids

An example SHALL be a fenced div with exactly one of the classes `violation` and `compliant` and an id made of the axiom's id followed by `-v` or `-c` and a number, `v` for a violation and `c` for a compliant example when the example is first written. Every active rule SHALL have at least one example of each class. A missing class SHALL be reported with code `no-example`, and a missing, malformed or repeated id with code `example-id`. A div with both classes, a div without either that has the id of an example of any axiom, and another element that has the id of an example of this axiom, SHALL be reported with code `example-class`. A line that begins with `:::` and that pandoc reads as text or, because it is indented, as code, and a fence or an HTML element that is not closed, SHALL be reported with code `fence`, because the reader of the source sees an example there and the tool does not. A later change of class SHALL NOT require a change of id.

#### Scenario: A rule without a compliant example

- **WHEN** active rule `A1` has one violation block and no compliant block
- **THEN** `axioms check` reports `no-example` for `A1`

#### Scenario: A fence is not read as a block

- **WHEN** `::: {.violation #A1-v2}` follows a line of text with no blank line between them
- **THEN** `axioms check` reports `fence`

#### Scenario: The class of an example is misspelled

- **WHEN** the file of `A1` contains `::: {.violaton #A1-v2}`
- **THEN** `axioms check` reports `example-class`

#### Scenario: An example id belongs to another axiom

- **WHEN** the file of `A1` contains a block with id `A2-v1`
- **THEN** `axioms check` reports `example-id`

#### Scenario: A principle without examples

- **WHEN** principle `P1` has no example blocks
- **THEN** `axioms check` accepts it

---
### Requirement: Files are read through pandoc

The tool SHALL read headers and blocks from pandoc's JSON output. Pandoc reads the strings of a header as Markdown, which removes the `*` and `_` of a glob pattern and the `- ` at the beginning of a line, so the tool SHALL keep every header string as it is written, except white space at its ends. Nothing in an axiom file SHALL make pandoc run a program or read another file. It SHALL use `pandoc` from `PATH`, and when that is absent `quarto pandoc`. With neither, every command that reads axioms SHALL exit 2 with code `no-pandoc` and a message that says how to install pandoc. The same SHALL happen when the one that is found does not run, does not keep the strings of a defaults file as they are, or does not warn of a repeated key, which pandoc does since 3.6.

#### Scenario: Neither program is installed

- **WHEN** neither `pandoc` nor `quarto` is on `PATH` and `axioms check` runs
- **THEN** it exits 2 and reports `no-pandoc`

#### Scenario: The pandoc that is found cannot do what is needed

- **WHEN** `pandoc` on `PATH` gives no warning of a repeated key
- **THEN** `axioms check` exits 2 and reports `no-pandoc`, and no mistake in a file

#### Scenario: A path pattern holds Markdown characters

- **WHEN** an axiom has `paths: ["src/*_a_*.md", "**/__init__.py"]`
- **THEN** the generated rule file carries both patterns unchanged

#### Scenario: A header tries to name a pandoc filter

- **WHEN** a header holds a carriage return, or another character that YAML takes for a line break, followed by `filters:` and a program
- **THEN** the program does not run and `axioms check` reports `field`

#### Scenario: Only quarto is installed

- **WHEN** `quarto` is on `PATH` and `pandoc` is not
- **THEN** `axioms check` reads the files through `quarto pandoc`
