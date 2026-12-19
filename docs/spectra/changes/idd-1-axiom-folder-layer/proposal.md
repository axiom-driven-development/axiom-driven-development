## Why

A repository that keeps its own axioms needs one place to edit each axiom, a short form that Claude Code loads on its own, and a way to change an axiom without silently dropping what it covered. An earlier three-layer system kept the long text, the structured file and the rule file by hand; its check could only remind people to update the other layers, not compare them. Issue #1 settled the source format and the amendment rule; this change turns them into a specification that the scaffold skill of issue #2 can implement.

## What Changes

- Each axiom is one `.qmd` file, the only place it is edited. Its fields sit under the `axiom` key of the YAML header, and its violation and compliant examples are blocks with fixed ids.
- The index and the files under `.claude/rules/` are generated from those files, and a check fails when they differ from a fresh generation.
- Axioms are amended in place. An amendment is one of four kinds (restate, extend, narrow, repeal) and names what is no longer covered; ids are never reused.
- A command-line tool, `axioms`, provides `init`, `build` and `check`. It reads the files through pandoc. Quarto is needed only to typeset them.
- Two skills, `axiom-init` and `axiom-amend`, call the tool.
- The repository addresses in the README files and the marketplace manifest change to the organization the repository now lives in.

## Non-Goals

- Content of any axiom set. The plugin ships no axioms.
- A shared cross-repository principles layer. A principle stays in the repository that uses it until a second repository needs it.
- Changing che-axiom-systems. Its revision rule is PsychQuant/che-axiom-systems#37.
- Reading `.qmd` files on screen. That is PsychQuant/macdoc#307.
- Blocking actions with hooks.
- Rejected: accepting both `.md` and `.qmd` (two behaviours to maintain); YAML as the source (prose in multi-line strings); one symlink per axiom under `.claude/rules/` (loads the full text instead of one line).

## Capabilities

### New Capabilities

- `axiom-source`: the folder, file format, fields, inheritance and derivation rules of an axiom set.
- `axiom-layers`: the index and rule files generated from the source, and the check that they are current.
- `axiom-amendment`: how an axiom is changed or repealed, how the amendment is recorded, and what is checked.
- `axiom-setup`: how a repository starts an axiom set, and the skills that guide setup and amendment.

### Modified Capabilities

(none)

## Impact

- Affected specs: axiom-source, axiom-layers, axiom-amendment, axiom-setup (all new)
- Affected code:
  - New: tools/axioms/Package.swift, tools/axioms/Sources/, tools/axioms/Tests/, plugins/axiom-driven-dev/skills/axiom-init/SKILL.md, plugins/axiom-driven-dev/skills/axiom-amend/SKILL.md, plugins/axiom-driven-dev/bin/axioms, .github/workflows/ci.yml
  - Modified: README.md, plugins/axiom-driven-dev/README.md, plugins/axiom-driven-dev/CHANGELOG.md, plugins/axiom-driven-dev/.claude-plugin/plugin.json, .claude-plugin/marketplace.json
  - Removed: (none)
- Dependencies: pandoc at run time; the Swift toolchain to build.
