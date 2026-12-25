---
name: axiom-amend
description: |
  Change or withdraw an axiom that exists, and record what the change does to the cases it covers: decides whether it
  is a restatement, an extension, a narrowing or a repeal, tries every example on the new wording, rebuilds the index
  and the rules, and proposes the commit message. Use when the user wants to edit, reword, relax, tighten, make an
  exception to, replace, delete or retire an axiom, 「改這條公理」「這條太嚴了」「這條加一個例外」「放寬」「廢止這條」
  「這條公理寫得不清楚」, or when `axioms check --base` reports no-amendment, example-unnamed or kind-mismatch. To
  write a new axiom, use axiom-init.
argument-hint: "<axiom id> [the change, in the user's words]"
---

# Amend an axiom

An axiom is changed like a statute: the text is edited in place, the old wording stays in git, and nothing stops being
covered without being named.

## Checklist

Create these tasks with TaskCreate, all at once; without that tool, keep the list in your answer.

| # | Subject | Kind |
|---|---------|------|
| 1 | Read the axiom and what derives from it | judgment |
| 2 | **Try every example on the new wording** | **judgment** |
| 3 | Decide the kind, and wait when something stops being covered | judgment |
| 4 | Edit the file and build | mechanical |
| 5 | Propose the commit, and check it once it is made | verification |

## 1. Read the axiom

Run `axioms --version`; if it exits with 2, show the user the instructions it printed and stop. Find the axiom in the
index, and **read its whole file**, not only its one line. Read also the axioms it derives from, and those that derive
from it: they are the ones whose own entry in the index says "Derives from" with this id. If the change contradicts one of
them, show that to the user before step 4.

Write the new text, but do not edit the file yet. The one line comes first: it is what Claude Code reads in every session,
so a change that leaves it as it was usually changes nothing in practice.

## 2. Try every example on the new wording

⚠️ This is the step the tool cannot do. It compares ids and classes; only a reader can say whether a case still gets the
same verdict.

Take the examples of the axiom one at a time, as if you had never seen the old wording. Ask of the new wording alone:
is this case a violation or not? Then write the table and show it:

| Example | It was | Under the new wording |
|---|---|---|
| `A2-v1` a row is edited | violation | violation |
| `A2-v2` the interpretation of an old row is corrected in place | violation | **compliant** |
| `A2-c1` a row is added | compliant | compliant |

Then look for a case that the examples do not show: something the old wording covered and the new one does not. If you
find one, propose it as a new `.compliant` example, so that it can be named. It is added in step 4, after the user agreed.

An axiom without examples has nothing to try. Say so, and compare the two wordings sentence by sentence.

## 3. Decide the kind

There are four, and no others:

| Kind | When | Name in the commit |
|---|---|---|
| `restate` | every verdict is the same, and no case was lost | examples whose text you changed |
| `extend` | something new is a violation, and nothing stopped being one | examples that became violations, or whose text changed |
| `narrow` | something is no longer covered | each case that is no longer covered: one that became compliant, one that was removed, or one added as compliant; and examples whose text you changed |
| `repeal` | the axiom is withdrawn | examples you changed or removed, if any |

The table of step 2 decides, not what the user called it. If one change both narrows and extends, use two trailers, one of
each kind.

Wait for the user's agreement before you edit in these three cases, and only these:

- the kind is `narrow` or `repeal`;
- the user asked for a rewording, and a verdict changed;
- you are not sure whether something is lost: treat it as `narrow`.

Show the new one line, the new text, and what is no longer covered. For example:

> This narrows A2. The one line would be: "Never edit a measurement row; its interpretation may be corrected."
> Correcting the interpretation of an old row in place (`A2-v2`) was a violation and is now allowed. Everything else stays
> as it was. Shall I make the change?

Otherwise go on.

## 4. Edit the file and build

- Edit the one line and the text in place. Leave no old wording, strike-through or "changed on" note in the file.
- An example whose verdict changed keeps its id and gets the other class: `A2-v2` stays `A2-v2` as `.compliant`.
- Remove an example only when the case itself has no meaning any more.
- To repeal, keep the file and the examples, and set `status: repealed` and `replaced_by` to a list of ids or to `none`.
  Never delete the file and never use its id again. Axioms that derive from it need another parent or none.
- To put an axiom after `A2` without renumbering, call it `A2-1`.

Run `axioms build`, then `axioms check`, and repair every problem.

## 5. Propose the commit, and check it

Propose a message whose **last paragraph** has the trailer, with any other trailers directly beside it:

```text
docs: allow correcting the interpretation of a measurement row

The interpretation is documentation, not a measurement.

Axiom-Amendment: A2 narrow A2-v2
```

Commit the axiom, the index and the rule files together. Do it yourself only if the user asked for a commit or the
repository's instructions allow it; otherwise give the message and stop here.

After the commit, run `axioms check --base <revision>`. The revision is one from before the change: `origin/main` on a
branch, or `HEAD~1` right after a commit on the main branch. The command compares commits only, so it says nothing useful
before the commit. What it may report:

- `no-amendment`: the trailer is missing or is not in the last paragraph.
- `example-unnamed`: name the example, or put it back.
- `kind-mismatch`: go back to step 2. Do not try kinds until one passes.
- `amendment-form`: the trailer has a mistake in its form, or names an id that never existed.
- `judge-examples`: a notice, not a mistake. It lists the examples that kept their class, which are the ones you tried in
  step 2. One whose text changed is among them: make sure it still shows the same case.

A wrong trailer in a commit that others already have is put right by a new commit with the right one. That commit does not
change the axiom, so it is usually empty: `git commit --allow-empty`. It names at least the examples the wrong one named.
Do not rewrite shared history for it. A trailer speaks only about its own commit and those before it, so an example that
changes again is named again.

If the branch is squashed when it is merged, copy the trailers into the squash message, or later checks across that
commit will not find them.

Before you report, each of these must be true:

- [ ] Every example was tried on the new wording, and the user saw every verdict that changed.
- [ ] For `narrow` and `repeal`, the user agreed before the file was edited.
- [ ] `axioms check` exits with 0, and so does `axioms check --base <revision>` once it is committed.

Report in the user's language: the kind, what is no longer covered or that nothing is, any verdict you were not sure of,
and whether it is committed.
