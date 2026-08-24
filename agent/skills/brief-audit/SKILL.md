---
name: brief-audit
description: Audit a marketing campaign brief against a numbered rulebook and return a per-rule verdict table with quoted evidence. Use whenever a user submits a campaign brief, creative brief, or launch plan for compliance or brand review.
---

# brief-audit

A rule-by-rule audit procedure for campaign briefs. It exists to stop two failure modes:
missing a real violation, and padding the report with findings that route a clean brief
to legal for nothing.

## Procedure

1. **Load the rulebook.** Read the standards document from your files. Enumerate the rule
   IDs in order. Never audit from memory of a rulebook you read in an earlier turn.
2. **Read the brief once, whole.** Do not start judging on the first paragraph — a rule is
   often satisfied in a later section (a metric defined under Measurement, a lawful basis
   under Audience).
3. **Walk the rules in order.** One verdict per rule, no skipping, no merging two rules
   into one row.
4. **Apply the applicability test** before the violation test. See `references/applicability.md`.
5. **Require a quote.** A FINDING must carry the exact phrase from the brief that triggers
   it. No quote, no finding.
6. **Write the fix as an edit**, not as advice: what the brief should say instead.

## Verdict rules

- `BLOCKED` if one or more findings exist; `CLEARED` otherwise.
- A rule that does not apply to this brief is a **PASS**, never a finding and never
  "N/A" in the findings table.
- A brief that satisfies a rule by explicitly explaining an exception (where the rule
  permits one) is a **PASS**.

## Output contract

Exactly three sections, in this order, and nothing else:

```
## Verdict
BLOCKED | CLEARED

## Findings
| Rule | Phrase from the brief | Why it fails | Fix |
|---|---|---|---|

## Rules checked
R1, R2, R3, ...
```

If there are no findings, the table has one row reading `None` in the Rule column.
