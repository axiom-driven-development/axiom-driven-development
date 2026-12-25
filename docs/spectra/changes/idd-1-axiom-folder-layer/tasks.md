## 0. Defaults

- [x] 0.1 The owner confirms or changes the six entries of the design section Defaults of this proposal; verification: a decision comment on issue #1 answers each of the six.

## 1. Reading an axiom set

- [x] 1.1 [after: 0.1] Create the Swift package with the `axioms` executable, the problem and notice formats (`<file>: <code>: <message>`, `<file>: notice: <code>: <message>`, `--json`, exit codes 0, 1 and 2) and pandoc discovery; verification: tests for every scenario of "Files are read through pandoc", run with a `PATH` that lacks pandoc.
- [x] 1.2 [after: 1.1] Load `axioms.yml`, the axiom files and the inherited folder fields into one model (design: One qmd file per axiom is the only source); verification: tests for every scenario, the id table and the id order of "An axiom set is a visible folder described by axioms.yml", "Each axiom is one qmd file with a closed set of fields" and "Folder fields are inherited the way Quarto inherits them" (design: Ids allow insertion without renumbering).
- [x] 1.3 [after: 1.2] Report derivation and example problems; verification: tests for every scenario of "Derivation agrees with kind and has no cycle", "A rule without a parent is accepted and listed" (design: A rule may stand without a parent, and the check lists it) and "Examples are blocks with fixed ids".

## 2. Generated layers

- [x] 2.1 [after: 1.3] `axioms build` writes the index and the rule files, refuses unmarked targets and deletes marked leftovers; verification: tests for "Build writes one index of the whole set", "Build writes rule files holding one line per active axiom" and "Generated files are marked and never overwrite a file that is not", and a test that two builds give identical bytes.
- [x] 2.2 [after: 2.1] `axioms check` reports `stale` without writing; verification: tests for "Check compares the generated files with a fresh generation", including one that the folder's modification times do not change.
- [x] 2.3 [after: 2.2] `axioms init` creates an empty valid set; verification: tests for "Init creates an empty valid set".

## 3. Amendments

- [x] 3.1 [after: 2.2] `axioms check --base` compares two revisions and reads the trailers (design: The amendment record is a commit trailer); verification: tests for "An axiom file is never deleted and an id is never reused", "An amendment is recorded in a commit trailer", "A wrong or undone trailer is put right by a later commit" and "A base that cannot be read stops the check", on temporary git repositories, for `id-removed`, `id-revived`, `no-amendment`, `amendment-form` and `base`, including a shallow clone.
- [x] 3.2 [after: 3.1] Check examples against the kind of the amendment and print the notices (design: Coverage is checked through example ids); verification: tests for "The check says what it did not verify", one test for every cell of the table in "Every example an amendment touches is named", and the measurement example.

## 4. Plugin

- [x] 4.1 [after: 2.3] Add the launcher `axioms`; verification for "The plugin finds the tool or says how to get it": a test runs it with no binary installed and checks exit code 2 and the printed instructions.
- [x] 4.2 [after: 4.1] Write the `axiom-init` skill; verification: content review against "The init skill sets up a repository and adds its first axioms", and one run in a temporary repository that holds hand-written rules.
  - spectra-exclude: axiom-setup / The repository already has hand-written rules | the text of a skill is read by a model, so no automatic test observes it; checked by reading the skill against the scenario, and by a trial run on 2026-12-25
  - spectra-exclude: axiom-setup / The user states no axiom | the text of a skill is read by a model, so no automatic test observes it; checked by reading the skill against the scenario
  - spectra-exclude: axiom-setup / The axiom forbids deleting files | the text of a skill is read by a model, so no automatic test observes it; checked by reading the skill against the scenario, and by a trial run on 2026-12-25
  - spectra-exclude: axiom-setup / The user states a rule and no principle | the text of a skill is read by a model, so no automatic test observes it; checked by reading the skill against the scenario, and by a trial run on 2026-12-25
- [x] 4.3 [after: 3.2, 4.1] Write the `axiom-amend` skill; verification: content review against "The amend skill takes an amendment through every layer", and one run of the measurement example that ends with `axioms check --base` passing.
  - spectra-exclude: axiom-setup / A rewording changes a verdict | the text of a skill is read by a model, so no automatic test observes it; checked by reading the skill against the scenario, and by a trial run on 2026-12-25

## 5. Repository

- [ ] 5.1 [after: 1.1] Run the tests on macOS and Linux for every pull request; verification: both jobs pass on the pull request of this change.
- [x] 5.2 [after: 4.2, 4.3] Update the README files, the changelog, the version and the repository address; verification: a search for the old owner name finds nothing outside the changelog, and `claude plugin validate` passes.

## 6. Owner acceptance

- [ ] 6.1 [after: 5.2] The owner sets up one repository with the two skills and amends one axiom; verification: the owner confirms that the generated rule file loads in a new session.
