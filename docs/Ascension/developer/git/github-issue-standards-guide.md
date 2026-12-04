---
id: 52e0d98a-3575-43ea-95e9-c2259d44dda4
---

:::success
**Version:** 1.1
:::

---

# GitHub Issue Standards Guide

This document defines the official standards for creating, writing, updating, and closing GitHub issues in the Ascension repository.

---

## 1\. Purpose

The goal of this policy is to keep the backlog consistent, actionable, and maintainable.

Every issue must:

- describe a clear problem or objective;
- be added to the **Ascension** GitHub Project;
- include measurable completion criteria;
- remain synchronized with the real implementation state.

---

## 2\. Language and Tone

- All issue content must be written in English.
- Titles and descriptions must be concise, specific, and technical.
- Avoid vague wording such as "done", "works", or "improve" without measurable criteria.

---

## 3\. Title Convention

Use the following format:

`<DOMAIN>: <short action-oriented summary>`

Recommended domains:

- `AI`
- `SERVER`
- `MOBILE`
- `SETUP`
- `CI/CD`
- `SECURITY`
- `DOCS`
- `BENCHMARK`
- `OBJECTIVES`
- `INFRASTRUCTURE`
- `PROFESSIONAL`
- `RNCP`

Examples:

- `SERVER: enforce auth middleware on protected routes`
- `MOBILE: improve analysis result empty states`
- `CI/CD: add Go backend test job`

---

## 4\. Labels, Issue Metadata, and GitHub Project Fields

### 4.1 Repository Metadata

- **Labels:** Each standard issue should include at least one domain label (`AI`, `Server`, `Mobile`, `CI/CD`, `Documentation`, `Infrastructure`, etc.).
  - **Exception:** `Epic` issues do **not** use labels; they are classified via the **Type** field (`Epic`) and linked to their **Milestone**.
- **Type (native GitHub Issue Type):** Set the issue `Type` parameter (`Feature`, `Fix`, `Bug`, `Document`, `Epic`).
- **Milestone:** Assign the target milestone (e.g., `BTP`, `GreenLight Training`, `GreenLight Jury | RNCP Block 5 & 6`, `WarmUp Day`, `EPITECH Summit | RNCP Block 7`).

### 4.2 GitHub Project (`Ascension`) Fields

Every issue **must** be added to the **Ascension** GitHub Project. Priority, status, scheduling, and tracking are managed through the project's fields (not via extra labels):

| Field | Purpose |
| --- | --- |
| `Sub-issues progress` | Automatically tracks completion of linked sub-issues (especially on `Epic` and cross-stack issues). |
| `Status` | Current workflow state of the issue in the project board. |
| `Current priority` | Execution priority in the backlog/sprint. |
| `Estimate (days)` | Estimated effort in days. |
| `Start date` | Date when work started (required before closing). |
| `End date` | Date when work ended (required before closing). |
| `Iteration (when issue is done)` | Iteration/sprint in which the issue was completed. |
| `Phases (sub-milestones)` | Sub-milestone phase alignment. |
| `Pedagogical follow-up` | Pedagogical follow-up cycle tracking. |
| `Mentoring follow-up` | Mentoring follow-up cycle tracking. |
| `Prototype Pool (sprints)` | Sprint tracking for Prototype Pool phases. |

---

## 5\. Required Issue Template

Use this structure for all new issues.

```md
Description

## Definition of Done

- [ ] Objective, testable criterion 1
- [ ] Objective, testable criterion 2
- [ ] Objective, testable criterion 3
```

Optional sections can be added when relevant:

```md
## Context

Briefly explain why this issue exists and what problem it solves.

## Goal

Describe the expected end state in one paragraph.

## Scope

- In scope item 1
- In scope item 2

## Out of Scope

- Explicitly excluded item 1
- Explicitly excluded item 2

## Dependencies

- Related issue/PR/doc links

## Endpoints

Describe any API endpoints added/modified by this issue, with request/response examples.

## Validation

- [ ] Tests added/updated
- [ ] Documentation updated if behavior changed
```

---

## 6\. Definition of Done Rules

A valid Definition of Done must be:

- observable in code, CI, runtime behavior, or documentation;
- unambiguous and testable;
- complete for both happy path and key failure scenarios.

Do not:

- check boxes without verifiable evidence;
- keep outdated criteria after architecture changes;
- mark an issue as done if critical security requirements are not met.

---

## 7\. Automated GitHub Actions Checks

The repository enforces issue hygiene automatically via the `ascension-check-closed-issue` workflow (`.github/workflows/check-closed-issue.yml`) whenever an issue is closed:

1. **Definition of Done verification (`.github/scripts/check_issue_dod`):**
   - Inspects the `Definition of Done` (or `DoD`) section of the issue body.
   - If checkboxes are present and **any checkbox remains unchecked (`- [ ]`)**, the workflow **automatically reopens the issue** and posts a comment listing the remaining tasks.
   - Issues with no DoD checkboxes or all checkboxes checked (`- [x]`) pass this check.
2. **GitHub Project & Dates verification (`.github/scripts/check_issue_dates`):**
   - Verifies that the issue is linked to a GitHub Project (such as **Ascension**) and that both **`Start date`** and **`End date`** are populated.
   - If the issue is not in a project, or if `Start date` or `End date` is missing, the workflow **automatically reopens the issue** and posts a comment requesting the missing fields.

---

## 8\. Lifecycle Rules

1. **Creation:**
   - Create the issue with complete structure, `Type`, `Milestone`, and domain label (unless `Epic`).
   - Add the issue to the **Ascension** GitHub Project and set `Status`, `Current priority`, and `Start date` when work begins.
2. **Triage:**
   - Validate duplicate risk;
   - Validate roadmap alignment;
   - Add dependencies and link sub-issues to their parent issue/`Epic`.
3. **Execution:**
   - Update issue text when scope or implementation changes;
   - Keep endpoints, schemas, and status names up to date.
4. **Closure:**
   - Verify all Definition of Done checkboxes are checked (`- [x]`);
   - Ensure the issue is in the **Ascension** GitHub Project with both `Start date` and `End date` set (otherwise CI will reopen it);
   - Add a final comment with PR/commit references;
   - If no longer relevant, close with an explicit reason (`obsolete`, `duplicate`, `superseded`).

---

## 9\. Anti-patterns to Avoid

1. Open issue with 100% completed DoD checkboxes.
2. Closing an issue without adding it to the **Ascension** GitHub Project or without `Start date` / `End date`.
3. Issue body containing outdated endpoints or payloads.
4. Truncated Markdown blocks (for example, unclosed code fences).
5. Multiple issues with the same implementation scope.
6. Security claims marked as done while implementation does not satisfy them.

---

## 10\. Quality Checklist Before Creation

Before creating an issue, verify:

- [ ] Title follows `<DOMAIN>: ...`
- [ ] `Type` and `Milestone` are set (and domain label if not an `Epic`)
- [ ] Issue is added to the **Ascension** GitHub Project with `Status` and `Current priority`
- [ ] Mandatory sections are present
- [ ] DoD is measurable and testable
- [ ] Endpoints and schemas are accurate
- [ ] No overlapping duplicate exists

---

## 11\. Quick Issue Snippet

```md
...

## Definition of Done

- [ ] ...
- [ ] ...
- [ ] ...
```
