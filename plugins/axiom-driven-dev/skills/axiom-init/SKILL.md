---
name: axiom-init
description: |
  Set up a folder of axioms in a repository and write the first ones: one .qmd file per axiom, with an index and
  short rules for Claude Code generated from them. Use when the user wants to start using axiom-driven development
  (ADD), says "set up axioms here", "create the axioms folder", "write this down as an axiom", "add a new axiom",
  "turn our rules into axioms", 「建立公理資料夾」「這個 repo 要開始用公理」「把這條寫成公理」「新增一條公理」
  「把現有的規則改成公理」. To change or withdraw an axiom that exists, use axiom-amend.
argument-hint: "[folder] [the axioms, in the user's words]"
---

# Set up the axioms of a repository

The user decides what the axioms are. You write down what they said, in the form the `axioms` tool checks.

**Never make up an axiom.** That includes a principle to stand above a rule the user stated: a rule often comes
right after something went wrong, before the principle behind it is clear. Such a rule is valid, and `axioms check`
lists it until a principle is found.

## Checklist

Create these tasks with TaskCreate, all at once. Mark a task completed with a note when its condition says to skip it.

| # | Subject | Kind | Skip when |
|---|---------|------|-----------|
| 1 | Check that the axioms tool runs | mechanical | never |
| 2 | Read the rules and checks the repository already has | judgment | never |
| 3 | Create the set | mechanical | `axioms.yml` exists already |
| 4 | **Write the axioms the user stated** | **judgment** | the user stated none |
| 5 | Build, check, and read the result | verification | never |

## 1. Check that the tool runs

Run `axioms --version`. If it exits with 2, show the user the build instructions it printed and stop. Do not build or
install anything unless the user asks for it.

## 2. Read what the repository already has

1. List `.claude/rules/`, with its subfolders. Read each hand-written file. **Leave all of them where they are and as
   they are**; moving or rewriting one needs the user's agreement.
2. Search the repository for what reads those files: scripts, tests, hooks, and CI that mention `.claude/rules`. Open
   each one and read how it lists the files. A pattern such as `.claude/rules/*.md`, or a listing that does not go into
   subfolders, sees only the top level.
3. If there is such a check, show it to the user before step 3 and ask where the generated rules should go:
   - `.claude/rules/axioms/` (the default): they are kept apart from hand-written rules, and that check does not see them;
   - `.claude/rules`: that check sees them.

   If there is none, use the default and do not ask.

## 3. Create the set

Run `axioms init`, or `axioms init --dir <folder>` when the user named a folder. If the user chose another place for the
rules in step 2, change `rules_dir` in the new `axioms.yml`. Then read the `README.md` it wrote: it lists the fields, and
it is the form to follow in step 4.

If it reports `exists`, a set or one of its files is there already. Change nothing and tell the user which file.

## 4. Write the axioms the user stated

⚠️ This is the step that matters. If the user asked only for the folder, skip it: no axiom file is created.

For each axiom:

1. **Kind.** It is a `rule` when it says what to do or not to do in a case you could point at. It is a `principle` when
   it is a reason that several rules can follow from. When it could be either, ask.
2. **Id.** Capital letters and the next free number. Follow the ids in the set; in an empty one use `P1` for a principle
   and `A1` for a rule.
3. **One line.** What to do, in the user's language and as close to their words as a rule can be. Claude Code reads this
   line in every session and nothing else of the axiom, so it has to stand on its own.
4. **Text.** Why the axiom exists and how to follow it: the event the user described, if they described one. Write only
   what the user said or what you read in the repository.
5. **Examples**, for a rule: one `.violation` and one `.compliant`. Take the violation from what happened, when
   something did. An example that you thought of yourself is shown to the user in step 5 as yours.
6. **`derives_from`** only for an axiom that is in the set and that the user confirms it follows from. Otherwise leave
   it out.
7. **`paths`** when the axiom is about certain files only; without it, the line is loaded in every session.

For example, the user says: "Yesterday you added a correction under the wrong sentence in the docs. Just fix the
sentence."

**Bad**: it invents a principle, and its one line leaves out what to do.

```yaml
axiom:
  id: P1
  kind: principle
  one_liner: Documentation should be accurate and clean.
```

**Good**: `axioms/A1_corrections.qmd`

```markdown
---
axiom:
  id: A1
  kind: rule
  one_liner: Correct a wrong sentence in place; do not add a correction under it.
  paths:
    - "docs/**"
---

A correction was once added under a wrong sentence, and the reader met both.

::: {.violation #A1-v1}
The wrong sentence stays, and a line below it says that it is wrong.
:::

::: {.compliant #A1-c1}
The sentence now says what is right. The old wording is in the history of the file.
:::
```

## 5. Build, check, and read the result

1. Run `axioms build`, then `axioms check`. Repair every problem; each one is a line `<file>: <code>: <message>`.
2. A `no-parent` notice is not a mistake. Show it. Do not add a principle to make it go away.
3. Open the generated file in `rules_dir` and read each one line as someone who sees only that line.

Before you report, each of these must be true:

- [ ] `axioms check` exits with 0.
- [ ] No file that existed before has changed, except those the user agreed to.
- [ ] Every axiom can be traced to something the user said.

Report in the user's language:

- what was created, and that nothing is committed yet;
- each axiom with its one line, and the examples that are yours and not the user's, for them to correct;
- rules without a parent;
- the hand-written rule files you read, as candidates for conversion, with one line on what each one is about.
