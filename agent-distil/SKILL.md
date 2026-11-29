---
name: agent-distil
description: After an adjudicated round, turn evidence and failures into measured, reviewable workflow-skill changes.
---

# Distil a closed round

Run only after a complete `decision.md` exists. Read the brief, apply report, verification and
test reports, reviewer reports, decision, current skills, and the code or artifacts that support
each finding. Do not commit.

## Triage every blocking finding

Ask: **which existing workflow rule should have prevented this, and did it exist?**

- If the rule existed and was followed, edit the rule rather than adding a duplicate warning.
- If the rule existed and was not followed, make it an explicit obligation or promote it to a
  verifier.
- If no rule existed, add a rule with the measured case that produced the gap.

Move rules down the evidence ladder whenever possible:

```text
consider the risk → run and quote a measurement → make the build fail on the wrong shape
```

A script is preferable to prose when a rule can be enforced mechanically. If a checker is
written, include a counterexample proving it can fail before the repair.

## Output

Show the actual diff to the relevant skills and any verifier. For every edit, record the source
case, file or symbol, measured number, and what remains unverified. Merge or retire rules that
duplicate the same case; do not grow skills monotonically without a measured need. A lesson that a script check or
skill rule now enforces moves from `agent-audit/lessons.md` to `agent-audit/lessons-archive.md`; keep the active file
at or under 40 non-blank lines.

End with:

```text
## Findings Table
## Skill Diff
## Promotion
## Retirement
## Net Line Count
```

Return a rationale and an explicit "no promotion candidate" when no mechanical promotion is
justified.
