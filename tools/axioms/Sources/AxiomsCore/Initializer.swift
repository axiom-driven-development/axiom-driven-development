import Foundation

/// Creates the folder of a new set, with its settings and a guide, and no axiom.
struct Initializer {
    let repository: Repository
    let folder: String

    /// Writes the files and runs the first build. When that fails, what was written is taken away again.
    func run(build: () throws -> [Finding]) throws -> [Finding] {
        let index = Repository.join(folder, "INDEX.md")
        let files = [
            GeneratedFile(path: Repository.join(folder, AxiomSet.configurationName), text: settings(index: index)),
            GeneratedFile(path: Repository.join(folder, "README.md"), text: Self.guide),
        ]
        let existing = (files.map(\.path) + [index]).filter { Repository.exists(repository.absolute($0)) }
        guard existing.isEmpty else {
            return existing.map { Finding($0, .exists, "the file exists already; nothing was changed") }
        }
        var succeeded = false
        defer { if !succeeded { remove(files.map(\.path)) } }
        for file in files { try Builder(repository: repository, git: nil).write(file) }
        let findings = try build()
        succeeded = !findings.contains { $0.level == .problem }
        return findings
    }

    /// Deletes these files, and their folders as far as nothing else is in them.
    private func remove(_ paths: [String]) {
        for path in paths { try? FileManager.default.removeItem(atPath: repository.absolute(path)) }
        var folder = folder
        while !folder.isEmpty, rmdir(repository.absolute(folder)) == 0 {
            folder = (folder as NSString).deletingLastPathComponent
        }
    }

    private func settings(index: String) -> String {
        """
        # Settings of this axiom set. Both paths are from the root of the repository.
        format: 1
        # The list of every axiom, for people and for looking one up.
        index: \(quoted(index))
        # Where the short files that Claude Code loads by itself are written.
        rules_dir: ".claude/rules/axioms"

        """
    }

    static let guide = """
        # Axioms of this repository

        Each axiom is one `.qmd` file in this folder. That file is the only place where the axiom is edited.
        `INDEX.md` and the files that Claude Code loads are generated from it.

        ```bash
        axioms build                    # write the index and the rule files again
        axioms check                    # find mistakes, and generated files that are out of date
        axioms check --base origin/main # also check how axioms were changed since that revision
        ```

        ## An axiom

        ````markdown
        ---
        axiom:
          id: A1
          kind: rule
          one_liner: Correct a wrong sentence in place; do not keep the old one beside it.
          when:
            - editing documentation
          paths:
            - "docs/**"
        ---

        Why the rule exists, and how to follow it.

        ::: {.violation #A1-v1}
        The wrong sentence is struck through and the new one is added after it.
        :::

        ::: {.compliant #A1-c1}
        The sentence is replaced. The old wording is in the history of the file.
        :::
        ````

        The file name begins with the id: `A1.qmd` or `A1_corrections.qmd`. Subfolders are allowed.

        | Field | Needed | Value |
        |---|---|---|
        | `id` | yes | capital letters and a number, such as `A2`; `A2-1` is one inserted after `A2` |
        | `kind` | yes | `principle` or `rule`; a principle outranks a rule when the two conflict |
        | `one_liner` | yes | one line of at most 200 characters, which Claude Code always sees |
        | `derives_from` | no | ids of the axioms it follows from; a rule without one is listed by every check |
        | `when` | no | situations in which the axiom is to be read |
        | `paths` | no | the files it is about, as patterns; it is then loaded only when Claude opens such a file, and not when a command deletes or moves one |
        | `scope` | no | where it holds, in words |
        | `status` | no | `active`, or `repealed` |
        | `replaced_by` | when repealed | a list of ids, or `none` |

        `paths`, `when` and `scope` can also be given for a whole folder, in the `axiom` map of a `_metadata.yml`.
        An active rule has at least one `.violation` and one `.compliant` example. Example ids are never changed.

        ## Changing an axiom

        Edit the text in place; the old wording stays in git. Never delete the file of an axiom and never use its id
        again. Each change of an existing axiom is one of four kinds, and the commit says which in its last paragraph:

        ```text
        Axiom-Amendment: A1 narrow A1-v2
        ```

        | Kind | What it does | Name these examples |
        |---|---|---|
        | `restate` | covers the same cases in other words | those whose text changed |
        | `extend` | covers everything it did, and more | those whose text or class changed |
        | `narrow` | stops covering some cases | those cases, and any other that changed |
        | `repeal` | the axiom is withdrawn: set `status` and `replaced_by` | those that changed |

        """
}
