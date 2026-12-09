---
id: aa084479-25cf-4486-9a98-c2609adbf9c7
---

:::success
**Version:** 1.5
:::

---

# GitHub Actions & Hooks Guide

This document describes all the Git hooks, validation scripts, and GitHub Actions workflows used in the Ascension project. These mechanisms enforce code quality, naming conventions, and automate the CI/CD pipeline.

---

## 1\. Overview

The Ascension project uses a two-layered enforcement strategy:

- **Local enforcement** via Git hooks (in `.github/hooks/`) that run on the contributor's machine before a commit or push is sent to the remote.
- **Remote enforcement** via GitHub Actions workflows (in `.github/workflows/`) that run on every push or pull request in the CI environment.

Both layers rely on the same shared Python validation scripts located in `.github/scripts/`.

```
.github/
├── agents/                   # GitHub Copilot coding agent instructions
├── hooks/
│   ├── pre-commit            # Runs before a commit is created
│   ├── commit-msg            # Validates the commit message format
│   └── pre-push              # Validates the branch and checks before a push
├── prompts/                  # Reusable prompt templates for Copilot agents
├── scripts/
│   ├── check_branch          # Validates the branch name format
│   ├── check_commit          # Validates the commit message format
│   ├── check_issue_dates     # Validates GitHub Project start/end dates on closed issues
│   ├── check_issue_dod       # Validates Definition of Done checkboxes on closed issues
│   ├── check_push            # Runs additional checks before a push
│   ├── gemini_commit         # Interactive AI commit assistant
│   ├── gemini_pr_review      # Automated PR review with Gemini API
│   ├── generate_wiki         # Converts docs/ into flat wiki pages
│   ├── get_commits_list      # Lists commits between dev and the current branch
│   └── reformat_code         # Formats all project code using moon
├── workflows/
│   ├── check-closed-issue.yml # Enforces DoD completion and Project dates when closing issues
│   ├── ci.yml                # Continuous Integration on every push / PR
│   ├── deploy.yml            # Build and publish artifacts on version tags
│   ├── detect-no-ci.yml      # Reusable workflow to detect no-ci prefix
│   ├── dev-to-staging.yml    # Auto create/update PR dev → staging
│   ├── docs-to-wiki.yml      # Sync docs/ to GitHub Wiki on staging-to-main completion
│   ├── gemini-pr-review.yml  # AI code review for pull requests
│   ├── mirror.yml            # Mirror repository to external targets
│   └── staging-to-main.yml   # Merge staging → main, tag semver, changelog
├── dependabot.yml            # Dependabot configuration
├── keywords.txt              # Allowed types for branch names and commit messages
└── pull_request_template.md  # Default pull request description template

```

---

## 2\. Keywords configuration

**File:** `.github/keywords.txt`

This file contains the list of allowed type keywords used to validate both branch names and commit messages. Each non-empty, non-comment line is treated as a valid keyword.

Current keywords:

| Keyword | Description |
| --- | --- |
| `feat` | New feature |
| `fix` | Bug fix |
| `docs` | Documentation changes |
| `style` | Code style / formatting, no logic change |
| `refactor` | Code refactoring |
| `test` | Adding or updating tests |
| `build` | Build system or dependency changes |
| `perf` | Performance improvements |
| `ci` | Continuous Integration configuration changes |
| `chore` | Maintenance tasks |
| `revert` | Reverting a previous commit |
| `add` | Adding new files |
| `remove` | Removing files or dead code |
| `rename` | Renaming files or classes |
| `move` | Moving files |
| `merge` | Merging branches |
| `init` | Initializing components or project structure |
| `details` | Detailed multi-line commits |

> ⚠️ Both the `check_branch` and `check_commit` scripts read this file at runtime. Keeping it up to date is critical — adding a new type here is enough to unlock it everywhere.

---

## 3\. Git hooks

Git hooks are shell scripts stored in `.github/hooks/`. They are **not** active by default; contributors must enable them manually (see [section 3.4](#34-enabling-hooks-locally)).

### 3.1 `pre-commit`

**Triggered:** Before a commit is recorded.

**Behaviour:**

1. If the `docs` submodule has unstaged changes, it is automatically staged.
2. All currently staged files are formatted via `.github/scripts/reformat_code`.
3. The formatted files are re-staged so the commit includes the clean version.

```bash
# Simplified flow
git diff --quiet HEAD -- docs || git add docs
.github/scripts/reformat_code
echo "$FILES" | xargs git add

```

### 3.2 `commit-msg`

**Triggered:** After the developer writes a commit message, before the commit is stored.

**Behaviour:**

- Reads the commit message from the temporary file provided by Git (`$1`).
- Passes it to `.github/scripts/check_commit` for format validation.
- If the message is invalid, the commit is aborted and an error is printed.

### 3.3 `pre-push`

**Triggered:** Before commits are sent to the remote.

**Behaviour on** `main` **branch:**

- Allows the push only if it is a merge commit whose parent is from the `dev` branch.
- Any other direct push to `main` is rejected with an error message.

**Behaviour on other branches:**

1. Validates the branch name via `.github/scripts/check_branch`.
2. Runs additional checks via `.github/scripts/check_push`.
3. If all checks pass, runs `git pull` before pushing to reduce conflicts.

```
pre-push
├── branch == main?
│   ├── parent in dev? → ✔ allow
│   └── else          → ❌ reject
└── branch != main
    ├── check_branch  → ❌ reject on invalid name
    ├── check_push    → ❌ reject on failed checks
    └── git pull + push

```

### 3.4 Enabling hooks locally

The hooks are stored in `.github/hooks/` instead of `.git/hooks/` so they are tracked by version control. To activate them on your local machine, run:

```sh
git config core.hooksPath .github/hooks

```

> ℹ️ This command only needs to be run once per clone. After that, all hooks are applied automatically.

---

## 4\. Validation scripts

All scripts are stored in `.github/scripts/` and are executable Python or Bash scripts. They can be invoked both locally (by hooks) and remotely (by GitHub Actions).

### 4.1 `check_branch`

**Language:** Python 3 **Usage:** `.github/scripts/check_branch <branch_name>`

Validates that a branch name follows the project conventions:

- Branches named `main` or `dev` are always accepted.
- All other branches must follow the format `<type>/<description>` where:
  - `type` is one of the keywords in `.github/keywords.txt`.
  - `description` is non-empty and in **kebab-case** (lowercase letters, digits, and single hyphens).

The script is GitHub Actions-aware: when run inside a workflow (`GITHUB_ACTIONS=true`), it outputs annotations in the GitHub format (`::error title=...::`) so errors appear directly in the workflow summary.

**Exit codes:**

| Code | Meaning |
| --- | --- |
| `0` | Branch is valid |
| `1` | Branch is invalid or configuration error |

### 4.2 `check_commit`

**Language:** Python 3 **Usage:** `.github/scripts/check_commit "<commit_message>"`

Validates that a commit message follows the Conventional Commits format:

```
<type>(<scope>): <description>

```

- `type` must be one of the keywords in `.github/keywords.txt`.
- `scope` is optional.
- `description` must not be empty.
- Merge commits (starting with `Merge`) are automatically accepted without validation.

Like `check_branch`, the script outputs GitHub Actions annotations when run inside a workflow.

**Exit codes:**

| Code | Meaning |
| --- | --- |
| `0` | Commit is valid |
| `1` | Commit is invalid or configuration error |

### 4.3 `check_push`

**Language:** Bash **Usage:** `.github/scripts/check_push`

A placeholder script intended for additional pre-push validations (e.g., running tests locally before pushing). Currently validates branch format using `check_branch`.

### 4.4 `reformat_code`

**Language:** Bash **Usage:** `.github/scripts/reformat_code`

Runs the code formatters for each application using the `moon` task runner:

```bash
moon run server:format   # Go (go fmt)
moon run mobile:format   # Dart (dart format)
# moon run ai:format     # Python (disabled)

```

This script is called automatically by the `pre-commit` hook and can also be run manually to format the entire codebase.

### 4.5 `get_commits_list`

**Language:** Bash **Usage:** `.github/scripts/get_commits_list`

A utility script that prints the list of commits between `origin/dev` and the current branch.

### 4.6 `generate_wiki`

**Language:** Python 3 **Usage:** `.github/scripts/generate_wiki`

Converts the contents of the `docs/` directory into flat wiki pages in a `wiki/` directory, ready to be published to GitHub Wiki.

---

## 5\. GitHub Actions workflows

All workflows are in `.github/workflows/`. They share the following common configuration:

- `GITHUB_ACTIONS: true` is set as an environment variable so validation scripts output GitHub-formatted annotations.
- **Concurrency** is configured per workflow and branch: a new run cancels any in-progress run for the same branch (where applicable).

### 5.1 CI workflow (`ci.yml`)

**Name:** `ascension-ci` **Triggers:** Every `push` and `pull_request` event (ignoring `docs/**` and `*.md`).

This workflow enforces code quality across all services. It is composed of four jobs:

Job: `detect_no_ci`

Calls `detect-no-ci.yml` to check if the latest commit message contains a `[no-ci]` skip tag.

Job: `check_commit_and_branch`

Runs if CI is not skipped.

| Step | Description |
| --- | --- |
| Checkout (full history) | Fetches all history to allow `git log` inspection |
| Launch commit checker | Runs `check_commit` on the latest commit message |
| Launch branch checker | Runs `check_branch` on the current branch (skipped for tags) |

Job: `check_server` (needs: `detect_no_ci`, `check_commit_and_branch`)

Validates the Go server application.

| Step | Description |
| --- | --- |
| Checkout | Full history + recursive submodules |
| Set up Go | Installs Go 1.27.1 and caches dependencies |
| Install moon | Sets up the moon task runner |
| Cache moon store | Caches `.moon/cache` |
| Format check | `moon run server:format` — fails if code is not formatted |
| Lint | `moon run server:lint` — runs `go vet` |
| Build | `moon run server:build` — compiles server binary |
| Test | `moon run server:test` — runs unit tests |

Job: `check_mobile` (needs: `detect_no_ci`, `check_commit_and_branch`)

Validates the Flutter mobile application.

| Step | Description |
| --- | --- |
| Checkout | Full history + recursive submodules |
| Set up Flutter | Installs Flutter 3.47.2 (stable channel) with cache |
| Cache pub dependencies | Caches `~/.pub-cache` and `.dart_tool` |
| Install moon | Sets up the moon task runner |
| Cache moon store | Caches `.moon/cache` |
| Format check | `moon run mobile:format` — fails if code is not formatted |
| Lint | `moon run mobile:lint` — runs `dart analyze` |
| Test | `moon run mobile:test` — runs unit tests |

Job: `check_ai` (needs: `detect_no_ci`, `check_commit_and_branch`)

Validates the Python AI application.

| Step | Description |
| --- | --- |
| Checkout | Full history + recursive submodules |
| Install uv | Sets up `uv` with Python 3.11 |
| Install moon | Sets up the moon task runner |
| Cache moon store | Caches `.moon/cache` |
| Cache uv environment | Caches `apps/ai/.venv` |
| Install dependencies | `moon run ai:install` — syncs uv dependencies |
| Lint | `moon run ai:lint` — runs ruff check |
| Test | `moon run ai:test` — runs pytest |

---

### 5.2 No-CI detection workflow (`detect-no-ci.yml`)

**Name:** `ascension-detect-no-ci` **Triggers:** Reusable `workflow_call`.

Detects if the commit message starts with `[no-ci]`, `[skip-ci]`, etc. Outputs `skip=true` to allow calling workflows to skip subsequent jobs.

---

### 5.3 Deploy workflow (`deploy.yml`)

**Name:** `ascension-deploy` **Triggers:** Push of a tag matching the pattern `v*` (e.g., `v0.1.0`).

Builds and publishes production artifacts:

- `build_and_push_server`: Builds `apps/server/Dockerfile` (Go server) and pushes to GHCR.
- `build_and_push_ai`: Builds `apps/ai/Dockerfile` (Python AI worker) and pushes to GHCR.

:::note
These images are release artifacts only. Production is deployed by Coolify, which builds `main` on every push: see the [API Deployment Guide](../architecture/deployment/api-deployment-guide.md).
:::
- `build_and_push_mobile`: Builds Android APK using Flutter 3.47.2 and uploads build artifact.
- `create_release`: Downloads the APK artifact and creates a GitHub Release for tag `v*`.

---

### 5.4 Dev-to-staging workflow (`dev-to-staging.yml`)

**Name:** `ascension-dev-to-staging` **Triggers:**

- Scheduled cron: every Monday at midnight (`0 0 * * 1`).
- Manual dispatch (`workflow_dispatch`).

Creates or updates an automated Pull Request from `dev` to `staging`, lists included commits, and assigns `@toro-nicolas`.

---

### 5.5 Staging-to-main workflow (`staging-to-main.yml`)

**Name:** `ascension-staging-to-main` **Triggers:** Manual dispatch (`workflow_dispatch` with `version_bump` input: `patch`, `minor`, `major`).

1. Merges `staging` into `main`.
2. Computes the next semantic version tag (`vX.Y.Z`).
3. Generates and commits `CHANGELOG.md` via `git-cliff`.
4. Pushes the new version tag to `main` (triggering `deploy.yml`).
5. Creates a GitHub Release with release notes.

---

### 5.6 Docs-to-wiki workflow (`docs-to-wiki.yml`)

**Name:** `ascension-docs-to-wiki` **Triggers:**

- `workflow_run` after successful completion of `ascension-staging-to-main`.
- Manual dispatch (`workflow_dispatch`).

Runs `.github/scripts/generate_wiki` and pushes the flattened Markdown documentation to the repository's GitHub Wiki.

---

### 5.7 Gemini PR review workflow (`gemini-pr-review.yml`)

**Name:** `ascension-gemini-pr-review` **Triggers:**

- `pull_request` (opened, reopened).
- `issue_comment` (created with `/gemini-review` or `/review`).
- Manual dispatch (`workflow_dispatch`).

Executes `.github/scripts/gemini_pr_review` using Gemini API to perform automated AI code reviews on active pull requests.

---

### 5.8 Mirror workflow (`mirror.yml`)

**Name:** `ascension-mirror` **Triggers:**

- `workflow_run` after successful completion of `ascension-deploy`.
- Manual dispatch (`workflow_dispatch`).

Parses `MIRROR_REPOSITORY_URL` into a dynamic matrix and mirrors all branches, tags, and history to each target repository using `pixta-dev/repository-mirroring-action@v1`. By running only after `ascension-deploy` succeeds, it ensures only validated, building releases are mirrored.

---

### 5.9 Check closed issue workflow (`check-closed-issue.yml`)

**Name:** `ascension-check-closed-issue` **Triggers:**

- `issues` (`closed`).

Runs two independent validation jobs whenever an issue is closed:

- `check_definition_of_done` (`.github/scripts/check_issue_dod`): Checks the `Definition of Done` / `DoD` checklist in the issue body. If a DoD section with checkboxes is present and any item remains unchecked (`- [ ]`), the issue is automatically reopened and a comment mentioning the closer (`@<user>`) lists the remaining unchecked items. Issues without a DoD section pass automatically.
- `check_project_dates` (`.github/scripts/check_issue_dates`): Queries the GitHub GraphQL API for the issue's GitHub Project v2 fields and verifies that both **Start Date** and **End Date** are filled in. If the issue is not linked to a project or either date is missing, the issue is automatically reopened with a comment mentioning the closer.

---

## 6\. Secrets and variables

The following secrets and variables are configured at the **Organization** level (`Ascension-EIP → Settings → Secrets and variables → Actions`):

| Name | Type | Used in | Description |
| --- | --- | --- | --- |
| `GITHUB_TOKEN` | Built-in Secret | `ci.yml`, `deploy.yml`, `check-closed-issue.yml` | Automatic GitHub Actions token for CI, GHCR auth, GitHub releases, and fallback |
| `APP_ID` | Organization Secret | `dev-to-staging.yml`, `staging-to-main.yml`, `gemini-pr-review.yml`, `check-closed-issue.yml` | Client ID of the organization GitHub App (`Ascension EIP Bot`) |
| `APP_PRIVATE_KEY` | Organization Secret | `dev-to-staging.yml`, `staging-to-main.yml`, `gemini-pr-review.yml`, `check-closed-issue.yml` | Private key (`.pem`) of `Ascension EIP Bot` |
| `MIRROR_SSH_KEY` | Organization Secret | `mirror.yml` | SSH private key for external mirror repositories |
| `GEMINI_API_KEY` | Organization Secret | `gemini-pr-review.yml` | Google Gemini API key (managed under `ascension.eip@gmail.com`) |
| `MIRROR_REPOSITORY_URL` | Organization Variable | `mirror.yml` | Comma-separated list of target repositories to mirror to |

:::note
**Required permissions for `Ascension EIP Bot` (Organization GitHub App):**

- **Repository permissions:** `Contents` (Read & write), `Issues` (Read & write), `Pull requests` (Read & write), `Workflows` (Read & write), `Metadata` (Read-only).
- **Organization permissions:** `Projects` (Read-only) — required by `check-closed-issue.yml` to read GitHub Project v2 Start/End Date fields.
:::
