# aiCrew

<p align="center"><img src="assets/banner.png" alt="aiCrew, part of AICosystem: a project workflow from idea to release candidate" width="100%"></p>

<p align="center">
  <a href="LICENSE"><img alt="License: MIT" src="https://img.shields.io/badge/license-MIT-38bdf8?style=flat-square"></a>
  <a href="https://github.com/goeroeku/aicrew/actions/workflows/tests.yml"><img alt="Tests" src="https://github.com/goeroeku/aicrew/actions/workflows/tests.yml/badge.svg?branch=main"></a>
  <img alt="Claude Code plugin" src="https://img.shields.io/badge/Claude%20Code-plugin-a78bfa?style=flat-square">
  <img alt="AICosystem" src="https://img.shields.io/badge/AIC-osystem-0ea5e9?style=flat-square">
  <img alt="Gates manual by default" src="https://img.shields.io/badge/gates-manual%20by%20default-34d399?style=flat-square">
</p>

> [!NOTE]
> **aiCrew** is part of **AICosystem**.

A Claude Code plugin that runs a project workflow from idea to release candidate: **kickoff → PRD → breakdown into issues → parallel execution by roles**
(principal, senior-coder, qa, security, perf, devops, ui-ux), each on a model sized to the weight of the task. Commands, options, keys and labels are English; skills, agents and script messages are still written in Indonesian (English by default is planned, see issue #64). See [`CHANGELOG.md`](CHANGELOG.md) for history.

Principle: **every gate is manual by default (the owner decides)**; each can be switched to automatic in your project's `docs/WORKFLOW.md`.

## 🧭 Flow

```mermaid
flowchart TD
  A["kickoff<br/>docs/WORKFLOW.md"] --> B["prd"]
  B --> C["breakdown<br/>issues, labels, waves"]
  C --> D["orchestrate<br/>one worktree per issue"]
  D --> E{"QA passes?"}
  E -- no --> D
  E -- yes --> F["merge into integration branch<br/>card Done"]
  F --> G["release candidate<br/>release-report"]
  G --> H["integration PR into main<br/>the owner merges"]
  classDef biru fill:#0c4a6e,stroke:#38bdf8,color:#e0f2fe
  classDef cerah fill:#0369a1,stroke:#7dd3fc,color:#f0f9ff
  classDef ungu fill:#6d28d9,stroke:#c4b5fd,color:#f5f3ff
  classDef hijau fill:#047857,stroke:#6ee7b7,color:#ecfdf5
  class A,B,C biru
  class D cerah
  class E ungu
  class F,G hijau
  class H cerah
```

Real (trimmed) output from the test project `aicrew-uji`; script output is in Indonesian. Autopilot log for an issue that finished on its own:
```
2026-10-28 11:50:55 putaran 1: 1 issue terbuka (0 needs-principal)
2026-10-28 11:53:22 autopilot: semua issue selesai (putaran 1)
```
Release-candidate report (`release-report.sh`):
```
# Laporan calon rilis: uji-integrasi -> main
**Vonis fakta: SIAP**
## Suite penuh (salinan segar uji-integrasi)
`node --test` -> exit 0: ℹ tests 14 ℹ pass 14 ℹ fail 0
## PR ter-merge ke uji-integrasi
- #17 Tes regresi: pesan kesalahan CLI untuk operasi tak dikenal
- #15 README: bagian Batasan
```

## 📦 Requirements
- Claude Code, `git`, `jq`, and `gh` (logged in; GitHub backend). GitLab (`glab`, logged in) is supported for the autopilot path: set `Forge: gitlab` in `docs/WORKFLOW.md` (or let it be detected from the remote). The GitHub Projects board, epics (sub-issues) and release reports are GitHub-only for now and exit with a clear message on GitLab.
- Optional: `codex` (the senior-coder writes code through Codex; otherwise Claude subagents are used; `scripts/codex-probe.sh`, `codex-prompt.sh` and `codex-result.sh` probe, feed the issue and fall back to a Claude subagent on an empty diff), the `gh` `project` scope (kanban), `caffeinate` (macOS, keeps the Mac awake during autopilot).

## 🚀 Install and try
No clone or fork needed (Claude Code downloads this repository itself as a marketplace):
```
claude plugin marketplace add goeroeku/aicrew
claude plugin install aicrew@aicrew
```
Inside a Claude Code session the forms are `/plugin marketplace add goeroeku/aicrew` and `/plugin install aicrew@aicrew`. If SSH to GitHub is not set up,
use the full URL: `claude plugin marketplace add https://github.com/goeroeku/aicrew.git`. Installed: 5 skills, 8 agents, 2 hooks.
To try a local copy without installing: `claude --plugin-dir /path/to/aicrew`.

**Download without the marketplace:** every release (tag `vX.Y.Z`) on the Releases page contains `aicrew-X.Y.Z.zip`, `.tar.gz` and `SHA256SUMS`. Verify, then use:
```
shasum -a 256 -c SHA256SUMS
unzip aicrew-X.Y.Z.zip
claude --plugin-dir ./aicrew-X.Y.Z
```

Then, in your project: `/aicrew:kickoff` (writes `docs/WORKFLOW.md`), `/aicrew:prd`, `/aicrew:breakdown`, `/aicrew:orchestrate`.

## ⚙️ Configuration (`docs/WORKFLOW.md`)
`kickoff` writes `docs/WORKFLOW.md` from `templates/WORKFLOW.md`; scripts read it (from the integration branch when one exists, via `scripts/workflow.sh`). Keys and values are English (the Indonesian forms from 1.0 are still accepted as deprecated aliases; see Stability). The most used:

| Key (as written in the file) | Meaning |
|---|---|
| `Integration branch: <name>` | Integration branch where dependent issues pile up instead of `main` |
| `Worktree:` / `Worktree base:` | Who creates worktrees; absolute base path (e.g. Orca workspaces) |
| `Done card: owner \| agent-after-merge` | Who moves a card to Done |
| `Close issues after integration merge: yes \| no` | `board.sh --sync` closes issues proven to be on the integration branch |
| `Clean up after merge: yes \| report \| no` | Cleanup of orchestrator-owned branches and worktrees after a verified merge (default `yes`) |
| `CVE check: no` | Turns the dependency CVE gate off |
| `Private packages: <patterns>` | Packages that are never sent to OSV |
| `Release notes: CHANGELOG.md \| external \| none` | Opt-in release notes built from PR bodies (default `none`) |
| `Integrated label:` and other `Label …:` lines | Rename the default labels (`integrated`, `auto-decision`, `unsplit`, `no-parent`, `awaiting-release`) |
| `Artifact language` | Language of code, comments, commits and labels (default English) |

## 🎛️ Automatic options (all manual by default)
| Gate | Default | Option |
|---|---|---|
| Merge PR into the integration branch | owner | `agent-after-qa` (green suite + QA passes + no `needs-principal`) |
| Card Done on the board | owner | `agent-after-merge` |
| `needs-principal` level 1 (design decision within the PRD) | owner | `principal-auto` (recorded as `auto-decision`) |
| `needs-principal` level 2 (contradicts the PRD, auth/money/personal data, hard to reverse) | owner | no automatic option |
| Merge into `main` | owner | none yet |

## 🤖 Autopilot (days-long, limit-tolerant)
`bash scripts/autopilot.sh [--sleep 1800] [--max-total N]` from the project's repository root: runs `claude -p` with the orchestrate skill repeatedly
(a fresh session each round; state lives on GitHub and in `.aicrew/`), sleeps and retries when a usage limit is hit, and stops when done (exit 0),
after consecutive errors (1), when stuck (2), when only waiting for the owner (3), at the total limit (4), when restarted while still stuck (5), or when `gh` could not be read five times in a row (6, transient: autostart retries on the next tick; 6 is also used when another autopilot already runs in the repo). When it starts waiting for the owner it writes `.aicrew/owner-actions.md` (one line per item: the issue or PR, the single action, the command, and why an agent may not do it), prints the path in `autopilot.log` and sends it through the notifier; agents add their own items with a comment `owner-action: <action> | <command> | <why>`. When it stops as stuck it records the state in `.aicrew/stuck` (the issue/PR list plus a hash of `docs/WORKFLOW.md` and of the effective permission files `.claude/settings.json`, `.claude/settings.local.json` and `~/.claude/settings.json`); a restart (for example from a supervisor loop) that finds the same state exits 5 immediately and starts no model round, until something changes (including editing those files) or you pass `--retry-stuck`. Exit 5 logs the reason (`state unchanged since <time>; changed inputs: none`) and the `--retry-stuck` hint, once per backoff period (`AICREW_STUCK_BACKOFF`, default 900 s) rather than once per attempt. A supervisor should therefore back off for about 15 minutes after exit 5 instead of restarting every minute. Log: `.aicrew/autopilot.log`.
`--max-total` counts across runs; `--reset-total` starts from zero.

**Waiting for the owner.** When a round changes nothing and every remaining issue only waits for a human (`needs-principal`, an open PR waiting for merge, or a `## Blocked by` chain ending in one of those),
autopilot stops running `claude` and polls through `gh` every `--wait` seconds (default 600) without spending tokens. As soon as something changes (e.g. you merge a PR),
the next round runs and Resume finishes the rest; you do not need to tell it through chat. The wait limit `--wait-max` (default 7 days) ends with exit 3 and one notification. The last round's fingerprint is kept in `.aicrew/`, so after a laptop restart autopilot waits right away instead of burning a round.

**Single instance.** `autopilot.sh` keeps one lock per repo, `.aicrew/autopilot.lock` (pid and start time). A second start, including `--retry-stuck`, while the first is alive exits 6 with `autopilot already running (pid N, started T)` and changes nothing. A lock whose process is gone is taken over, and the lock is released on normal exit and on Ctrl-C (a run killed by SIGTERM or SIGKILL leaves a dead-pid lock that the next start takes over), so a supervisor restart after a normal exit is never refused.

**Idle watchdog.** A `claude -p` round that sits idle (no transcript file changed and no non-helper child process, apart from MCP/LSP helpers) for `--idle-limit` seconds (default 1800; 0 disables; also `AICREW_IDLE_LIMIT`) is ended by `autopilot.sh` with SIGINT; a session that holds on gets SIGTERM after a grace period (never SIGKILL), then the next round starts with a fresh issue list. `--round-timeout` (default 0) adds a wall-clock limit per round, and three idle rounds in a row without change stop through `--stuck` (exit 2). Your own Ctrl-C still stops autopilot. `.aicrew/autopilot.json` holds the phase (`putaran`, `menunggu-owner`, `tidur-limit`, `idle-diinterupsi`, `selesai`), round number and a heartbeat. A wrapper in `AICREW_CLAUDE` must `exec claude ...`.

### Resume after a laptop sleeps or restarts (macOS)
`bash scripts/autostart.sh install <repo> --max-total N` installs a per-project LaunchAgent (at login and every 15 minutes) that runs `autopilot.sh` when it is not already running.
`--max-total` is required (cost cap); the permissions from `scripts/install-permissions.sh` must be installed first. Safeguards: `.aicrew/PAUSE` skips ticks; `.aicrew/halted` (autopilot stopped
with an exit other than 0/3/4) blocks later ticks until `autostart.sh resume <repo>`; a PID lock prevents duplicate autopilots; without `gh`/network the tick is skipped.
The Telegram token is read from `~/.config/aicrew/env` (`export AICREW_TG_TOKEN=... AICREW_TG_CHAT=...`, mode 600), not from the plist. See `autostart.sh status|uninstall <repo>`.

> [!IMPORTANT]
> `-p` sessions cannot ask for approval, so tool permissions must be installed first. Minimal list: `templates/autopilot-permissions.json`;
> install it into the project's `.claude/settings.local.json` with `bash scripts/install-permissions.sh` (merges, never overwrites; fills in your paths).
> Do not use `--dangerously-skip-permissions`. Extra arguments go through `AICREW_CLAUDE_ARGS` (e.g. `--max-budget-usd 3`).
>
> The template allows `git push` for issue branches but denies the common forms of a direct push to the default branch (`git push origin main`, `master`, `-u origin main`, `origin HEAD:main`, `origin refs/heads/main`, and their `rtk` variants). This is a prefix match, not a guarantee (for example `git push origin issue-1:main` is not matched), so keep GitHub branch protection on `main` as the real guard.
>
**Round log.** After every round `.aicrew/autopilot.log` gets one `putaran N: ringkasan:` line observed by the script through `gh`: duration, exit code, PRs merged during the round, open PRs with their head SHA (7 characters), and the `--max-total` counter (`used/limit`, or just `used` without a limit). `autopilot.status` is not overwritten by it.

> **Limit detection.** A limit is recognized when its text is in the last 20 lines **and** (the `claude -p` exit code is not 0, or the output is short, at most 3 lines). A normal, long orchestrator report may contain a sentence such as "No agent hit a usage limit" without triggering a 30-minute sleep. Each round's exit code is logged in `.aicrew/autopilot.log` (`putaran N: rc=...`), and output that mentions a limit or has a non-zero exit code is archived in `.aicrew/archive/round-<run>-<round>-rc<code>.log` (the last 20), so the next real limit is captured in full. The limit message pattern is a guess not yet proven with a real limit: whether the exit code is non-zero is unverified (an API error has been reported to end with code 0), so short output is still treated as a limit; if the pattern misses, the round counts as an error and autopilot stops safely after 3.

## 📋 Release candidate and release notes
`bash scripts/release-report.sh --test-cmd "<full test command>" --dry-run` writes `.aicrew/release-report.md`: a factual verdict READY/NOT READY
(suite in a fresh copy, PRs without evidence, issues not yet integrated, `needs-principal`). `--open-pr` (without `--dry-run`) opens the integration PR into main when READY. It never merges.

**Release notes (opt-in).** With `Release notes: CHANGELOG.md` in `docs/WORKFLOW.md`, PR authors put one line per entry in the PR body (`Release note: Fixed - …`, `Behavior change: …`, or `Release note: -` for an internal PR; example in `templates/pull_request_template.md`). `scripts/release-notes.sh --version X.Y.Z [--write]` builds the `CHANGELOG.md` section (Keep a Changelog) from those lines of the PRs merged since the previous tag, deterministically (no model). `release.yml` uses that section as the release description; the PR gate and `check-version.sh` only warn when a line or section is missing. Only marked lines are used, so a public release never leaks the rest of a PR body.

## 🧭 Journeys and epics (for the lead)
A lead usually asks per journey ("when can users sign in with SSO?"), not per task. The hierarchy:
```
Journey / epic   J1: users can sign in with SSO            <- read by the lead (issue labeled epic, "4/7 done")
  └ FR / NFR     R3, R4, N1 (Requirements section of PRD)  <- verifiable criteria
       └ Issue   #12, #13, #14                             <- small tasks done by agents
```
The PRD has *Journeys* and *Non-functional requirements* sections; breakdown creates one epic per journey (`templates/EPIC.md`) with a checklist of child issues.
In a running project, creating epics does not edit old issues (they are only referenced); anything that does not fit goes into the epic `[J0] Unassigned`.
Journey = epic = parent; work issues are native sub-issues of the epic (`scripts/epic-link.sh <epic> <children...>` links them through the checklist and native sub-issues, idempotently; `--inherit <source> <child>` makes a follow-up issue inherit its source epic; `--check` lists open non-epic issues without a parent, exit 3 if any).
**On the kanban:** epics sit on the board with a status computed from their children by `board.sh <owner> <number> --sync`: Backlog (no child running), In progress (a child running or some children Done), In review (all children done, at least one non-discovery child, epic not labeled `unsplit`; ready for the owner to close), Done (closed by the owner). Progress ("6/9 Done, 1 In progress") is written to a single marked epic comment. Epics are not work: agents and scripts skip them.
With `Close issues after integration merge: yes`, an issue counts as *on the integration branch, not yet released*; the release marker is the integration PR into `main` and the `integrated` label, not the closed state. **Integration is verified:** the label, closing and card Done are only given when `scripts/integrated.sh <pr>` proves the PR reached the integration branch (a stacked PR merged into a parent branch does not qualify).
**One-time manual UI steps** (no API for project views): on the kanban view, add the *Parent issue* column and set *Group by → Parent issue*; create a saved view "Journeys" with the filter `label:epic`.

**Scheduled workflows and Dependabot.** GitHub only runs `schedule`, `workflow_dispatch` and `dependabot.yml` from the default branch. `pr-merge-check.sh` warns (never blocks) when a PR adds such files to a non-default branch; the issue gets the `awaiting-release` label (`scripts/awaiting-release.sh`) and is closed only once the files exist on the default branch. `cve-audit.sh` reports scheduled workflows that exist only on the integration branch; the `cve-audit` skill documents a bridge pattern for repositories released from a non-default branch, and `templates/dependabot.yml` groups action updates.

## 🛡️ Dependency CVE check
`scripts/cve-check.sh <lockfile> [--base <base>]` checks `package-lock.json` (npm), `go.mod` (Go) and `requirements*.txt` (PyPI, `name==version` only) against OSV: package, version, ID, CVE, severity, scope (`prod|dev`), target, advice (`patch|minor|major|tanpa-perbaikan`) and exposure (`baru|lama`). The target is the lowest version that closes every vulnerability of that package; an empty severity on Go/PyPI records is borrowed from the GHSA twin, and anything still unranked (`UNKNOWN`) is treated like HIGH.
**PR gate:** when the diff touches a manifest or lockfile, `pr-merge-check.sh` checks only packages that are new or changed compared with the merge-base, and blocks new HIGH/CRITICAL/UNKNOWN exposure on `prod` dependencies unless there is an owner waiver `(cve)` (`Pengecualian disetujui owner (cve): <reason> (Commit: <sha>)`); old vulnerabilities, `dev`, MODERATE and LOW only warn. OSV unreachable means reject (fail-closed), which a `(cve)` waiver also closes. An incomplete lockfile only warns (the gate does not reject because of it). The opt-out `CVE check: no` is read from the target branch, not from the PR.
**Repository audit:** the `cve-audit` skill (`scripts/cve-audit.sh [--dry-run]`) creates one issue per vulnerable package over REST (`needs-security`; `major` or no-fix advice also `needs-principal`), without duplicates; schedule it with `/schedule`. There are no automatic updates, and the report never says "CVE-free": only "no known vulnerabilities in OSV as of `<date>`".
**Private packages:** list them in `WORKFLOW.md` with `Private packages: @company/*, git.company.com/team` (other sources: `GOPRIVATE`, project `.npmrc` scopes mapped to non-public registries). They are never sent to OSV and are reported as "not checked", by count and never by name. Patterns are read from the target branch and the gate fails closed when they cannot be read.
Only the ecosystem, package name and version go to OSV (see [`PRIVACY.md`](PRIVACY.md)). Not covered yet: Docker/OS base images, transitive dependencies without a lockfile, `yarn.lock`, `pnpm-lock.yaml`, `Cargo.lock`, `Pipfile.lock`, `poetry.lock`, and `package.json` without a lockfile; npm lockfile v1 and requirements lines using `>=` or `-r` are skipped and reported as `PERINGATAN: cve (<file>) tidak lengkap`.

**CI infrastructure failures.** `gh api repos/<owner>/<repo>/commits/<sha>/check-runs | scripts/ci-classify.sh` prints `infrastructure`, `code`, `pending` or `none`. A failed check is `infrastructure` when its text matches an account-level message (payments failed, spending limit, billing) or it has no runner and ran under 5 s; any other failed check makes the verdict `code`, and unparseable input exits 2 (never `infrastructure`). For `infrastructure` it also prints `owner-action: CI cannot start: <annotation>. Fix account/runner; waiting.`; the orchestrator re-runs no job and opens no fix attempt, and keeps working on items that need no CI. The autopilot applies it to every open issue PR: on `infrastructure` it writes one `owner-action: CI cannot start` line to `.aicrew/owner-actions.md` and waits for the owner (exit 3) without starting a round; any error falls back to the normal flow.

**Self-hosted runners.** `scripts/runner-check.sh [<test-log>...]` prints the tools missing on this machine, taken from "not installed" lines in test logs and from tools used in `.github/workflows/*.y*ml` (exit 1 if any is missing); run it on a fresh runner before the first job. The `devops` role lists what a runner needs.

## 🧹 Branch and worktree cleanup
`scripts/cleanup.sh` reports local and `origin` branches and worktrees that are **proven** merged: the tip is an ancestor of the default or integration branch, or a merged PR has the same `head.sha` (detects squash/rebase merges). By default it only reports (TSV: kind, name, SHA, evidence, action); `--apply` removes in order: worktree (never `--force`), local branch, then remote with `--force-with-lease`, and prints the tip SHA so everything can be restored (`git branch <name> <sha>`). It never touches the default or integration branch, branches that are the `head` or `base` of an open PR, branches still checked out, dirty/locked/detached worktrees, or `~/orca/workspaces/`. Evidence from a merged PR only counts when its base is the default or integration branch. A new branch with no commits (tip equal to its base) is never deleted, and an unreadable `WORKFLOW.md` or option means report-only.
**Automatic for orchestrator-owned artifacts:** after a verified merge, `orchestrate` calls `cleanup.sh --after-merge --issue <n>`, which removes the worktree `<repo>-wt-<n>` and branch `issue-<n>` according to `Clean up after merge: yes|report|no` (a missing line means `ya`). Branches with other names are never removed automatically. `preflight.sh` warns when the GitHub setting `delete_branch_on_merge` is false (fix: `gh api -X PATCH repos/<r> -F delete_branch_on_merge=true`; the plugin never changes that setting itself) and shows the number of merged branches from offline evidence. It also checks that the settings files contain the Bash rules unattended subagents need (`git worktree`, `git commit`, `git push`, plus `gh pr`/`gh issue` for GitHub, `make` when a `Makefile` exists, `go test` when `go.mod` exists) and names the missing ones; it does not spawn probe subagents, and it skips the check when `bypassPermissions` is set. With merge mode `agent-after-qa` (from `docs/WORKFLOW.md` or `AICREW_MERGE_MODE`) a missing `gh pr merge` rule is an `AWAS`; with mode `owner` it stays an `info`.
**Note:** `git worktree remove` (without `--force`) refuses worktrees with uncommitted changes, but still removes git-ignored files inside the worktree (e.g. `.env.local`, a local database); save them first if needed. GitHub only (other backends exit 0 with a message); no `git gc`.

## 🧱 Quota outages (tiered backend)
The autopilot keeps working when the GitHub quota runs out, in three tiers: GraphQL, then REST (with ETag, so a `304` costs nothing; below `AICREW_QUOTA_FLOOR` percent, default 5, it switches before the quota is gone), then local. Quota state lives in `.aicrew/backend/` (`graphql.until`, `rest.until`; the gate ignores it).
- **Writes** that cannot be sent (labels, comments, closing, body edits, board cards) are queued one file per operation in `.aicrew/backend/outbox/` and sent by `scripts/backend-sync.sh` at the start of each autopilot round after the reset. They are idempotent (labels already present, comments with an `aicrew-op:<id>` marker, closed issues); if the issue was closed upstream meanwhile the owner's action wins: the operation is skipped, logged in `conflicts.log`, and `notify.sh` is called.
- **Merging** goes through `scripts/merge-pr.sh <pr> <branch> --branch issue-<n>`. Only when a live probe proves GraphQL and REST are both exhausted, and the gate refused because of the quota, it uses `scripts/local-merge.sh`: L0/L1 only, labels from a cache younger than 10 minutes, the tests (`Test command:` in `docs/WORKFLOW.md` of the target branch) are run by the script itself on the merge result in a clean worktree (`scripts/evidence.sh`, audit trail in `.aicrew/evidence/`), then the exact tested commit is pushed. Anything that needs GitHub proof (L2, grants, owner approvals, security/perf verdicts, dependency changes, existing-test edits, `docs/WORKFLOW.md`) waits. `Quota mode: github` disables the local path. Local evidence is not an independent CI: the GitHub CI on `main` is the cross-check after the reset; an agent with shell access could still tamper with the local files, so this guards against accidents and prompt injection, not a malicious agent.

## 📊 One-command tick status (#157)
`bash scripts/tick-status.sh [--header] [--gate <target-branch>]` is a read-only, REST-only (no GraphQL, so it works while the GraphQL quota is exhausted) overview for the orchestrator cycle: one TSV line per open `issue-<n>` PR with the columns `pr issue head7 ci qa security perf executor gate`. `ci` comes from `ci-classify.sh` (`none` = all checks completed without failure, `pending`, `code`, `infrastructure`, `no-checks`, `?`); `qa`/`security`/`perf` show the last trusted (OWNER/MEMBER/COLLABORATOR) `Laporan ...: lulus|gagal` verdict for exactly that head sha, `stale` when only older heads have a verdict and `-` when there is none; `executor` is `running`/`dead` when `.aicrew/executors/issue-<n>.pid` (or `.aicrew/executor-<n>.pid`) exists; `gate` is `-` unless `--gate <branch>` runs `pr-merge-check.sh --auto` for each PR. In `Quota mode: local` the rows come from the `issue-<n>` branches and the local comments.
## 🔒 Fixed-path scripts to close issues and remove labels (#155)
GitHub does not close issues through `Closes #N` when a PR merges into a branch other than the default one, so with an integration branch finished issues stay open. `scripts/issue-close.sh <n> [--comment <text>]` and `scripts/label-remove.sh <n> <label>` do it over REST with fixed command paths, so you can allow exactly those (`Bash(bash <plugin>/scripts/issue-close.sh *)`, `Bash(bash <plugin>/scripts/label-remove.sh *)`; the default permission template already allows the plugin's `scripts/*`) without a wide `gh api` rule. Both refuse issues labelled `epic`, `needs-principal` or `owner-hold`, locked issues, pull requests and unreadable issues (fail closed); `label-remove.sh` never removes `owner-hold`. They work in `Quota mode: local` too and queue the change when the REST quota is exhausted. For a no-agent alternative copy `templates/close-on-integration-merge.yml` to `.github/workflows/`: it closes the issues named in a merged PR body when the PR merges into the integration branch, with the body passed only through an environment variable.

## 🏠 Standalone local mode (no GitHub)
`Quota mode: local` in `docs/WORKFLOW.md` (committed on the default branch) runs the whole flow without GitHub, a remote or `gh`:
- **Issues** are files in `.aicrew/issues/` (`scripts/issue.sh create|list|view|comment|label|edit|close|reopen`, `gh issue list --json` shaped output); `ghx.sh` routes issues, labels, comments, bodies and closing there, so the autopilot, `blocked-mark.sh`, `blocked-list.sh`, `integrated.sh`, `resume.sh`, `owner-actions.sh`, `codex-prompt.sh` and `blocked-note.sh` work unchanged.
- **PR = branch `issue-<n>`** (number = issue number). `ghx_prs` reports it OPEN while it has commits outside the checked-out default branch and MERGED once a recorded merge commit is an ancestor.
- **Merging**: `scripts/merge-pr.sh <n> <default> --branch issue-<n>` runs the checks of the quota-outage path (L0/L1 only, tests that already exist must not change, no test/CI config or dependency manifest changes, baseline scan), runs your `Test command:` itself on the merge result in a clean worktree (`evidence.sh --local`) and fast-forwards the default branch to exactly that commit (the main checkout must be clean), then closes the issue.
- **Owner approval**: anything that would wait for GitHub proof (risk:L2, needs-*, edited tests/config/manifests, `docs/WORKFLOW.md`, owner-only items) waits for `bash scripts/owner-local.sh approve <n>` in an interactive terminal; the approval is HMAC-signed with `~/.config/aicrew/owner.key` and bound to that commit and to the issue's labels and body. `owner-hold` and `blocked` can never be approved. `scripts/owner-actions.sh` lists what waits. Agents are denied the approve command, the key and `owner.log` by `templates/autopilot-permissions.json`, but an agent with full shell access as your user could still read the key: this guards accidents and prompt injection, not a malicious agent, and there is no remote CI cross-check.
- **GitHub-only scripts** (`board.sh`, `board-init.sh`, `epic-link.sh`, `release-report.sh`, `release-notes.sh`, `cve-audit.sh`, `scheduled-workflow.sh`, `awaiting-release.sh`) exit 2 with a clear message; `cleanup.sh` is skipped; `preflight.sh` checks `openssl`, `Test command:` and the committed mode.

## 🔁 REST fallback
GitHub's GraphQL limit (5,000 points/hour) is shared by every tool on one account. When `board.sh` or `epic-link.sh` hits it (`scripts/ghx.sh` detects it), they retry once through REST (issues, sub-issues, comments and Project v2 cards) and announce `mode cadangan REST` on stderr, with no retry loop; the reset time is read from the GraphQL response headers, not from `gh api rate_limit`, which can mislead. `board.sh --sync` reads children from native sub-issues (fallback: the checklist). Steps that need GraphQL-only data are skipped, not guessed: `board.sh --sync` still exits 0 and prints `PERINGATAN: N langkah dilewati (batas GraphQL), jalankan --sync lagi setelah reset`. Cards need the `project` scope; on REST 403/404 the card operations are skipped with the same warning. `pr-merge-check.sh` deliberately keeps refusing when it cannot read a PR (an issue closed through the sidebar only exists in GraphQL); the refusal now names the GraphQL limit and the reset time (UTC). `scripts/lock.sh <name> [--wait seconds] -- command...` runs a command under a named lock (atomic `mkdir`, a dead holder is taken over, timeout = exit 75) for tests that share a Docker/Keycloak stack. Issues that intentionally have no parent get the label `no-parent` and are skipped by `epic-link.sh --check`.

**File overlap.** `scripts/file-overlap.sh` (also run by `breakdown`) reads the `Expected to touch` lines of the issues and reports two issues that create or edit the same file without a `Blocked by` chain between them (`overlap: <file> #a #b`); epics and unfilled placeholders are ignored. Exit 1 on overlap, 2 on unreadable input.

## 🗂️ Kanban (optional)
`scripts/board-init.sh` creates a GitHub Project, links it to the repository, normalizes the statuses and creates a board view (`createProjectV2View` with `BOARD_LAYOUT`; a new project only has a table view). `scripts/board.sh` moves cards; `board.sh <owner> <number> --sync` moves issues closed without a PR to Done when `Done card: agent-after-merge`. Needs the `gh` `project` scope.

**Card sync.** `board.sh <owner> <number> --sync-cards [--dry-run]` moves task cards from labels, PRs, worktrees and blockers; the autopilot runs it (after `--sync`) once per loop when `Kanban board: GitHub Project <owner>/<number>` is set (`AICREW_BOARD_SYNC=0` turns it off). Labels stay the source of truth; the board only mirrors them. First match wins:

| Condition (open, non-epic issue that has a card) | Card status |
|---|---|
| labeled `integrated` | skipped (`integrated`) |
| more than one merged PR from `issue-<n>` | skipped (`multi-merged-pr`) |
| open non-draft PR from `issue-<n>` | In review |
| label `in-progress`, a `<repo>-wt-<n>` worktree, or a draft PR | In progress |
| an open blocker in `## Blocked by` | Backlog |
| `needs-principal` | skipped (`needs-principal`) |
| otherwise | Ready |

Cards only move forward (Backlog/Ready → In progress → In review); only Backlog ↔ Ready move both ways. Issues without a card are skipped (`no-card`), never added. It skips (exit 0, one log line) when the remaining GraphQL budget is below `AICREW_BOARD_MIN_GRAPHQL` (default 1500). PRs are read through REST (latest 100).
> [!NOTE]
> The built-in "Item closed" workflow (card moves to Done automatically when an issue closes) **cannot be enabled through the API**: GraphQL only has `deleteProjectV2Workflow`. Enable it once in the UI: Project → Workflows → Item closed → Enable. Without it, use `--sync`.

## 🧩 Orca and labels
- **Orca**: `AICREW_NOTIFY=orca` (or `both`, or the plugin option `notify`) marks the workspace unread through `orca worktree set --worktree path:<dir> --unread --comment ...`. Orca launches agents with `--dangerously-skip-permissions` by default (deny rules are not enforced); `preflight.sh` warns about it. Set `Worktree base:` (an absolute path) in `docs/WORKFLOW.md` so `install-permissions.sh` grants the right read permissions.
- **Risk**: breakdown labels `risk:L0|L1|L2`; auto-merge (`pr-merge-check.sh --auto`) refuses L2.
- **Blocked by permission**: when a command is denied on a PR, `scripts/blocked-note.sh <pr> "<command>"` posts one `blocked-by-permission: <command>` comment (never repeated for the same command) and prints the `Bash(<command>:*)` rule to add.
- **Permissions**: `gh pr merge` is only installed for the `agent-after-qa` mode; `gh repo delete`, `gh ssh-key`, `gh gist` and `gh auth` (except `status`) are denied.
- **Label names**: `integrated` and `auto-decision` can be renamed through `Integrated label:` / `Auto-decision label:` in `WORKFLOW.md` or `AICREW_LABEL_INTEGRATED` / `AICREW_LABEL_AUTO` (see `scripts/label.sh`).
- `kickoff` adds `.aicrew/` and `.claude/settings.local.json` to `.gitignore` (`scripts/ensure-gitignore.sh`).

The `owner-hold` permission deny rules cover `gh issue edit * --remove-label owner-hold*`, `--remove-label=owner-hold*`, and their `rtk` variants. These are prefix matches: flag order changes, `bash -c` wrappers and comma-separated label lists can evade them. They are a guardrail, not a security boundary; agents must never execute removal in any form.

## 🔔 Notifications and data sent (optional)
By default this plugin **sends nothing off your machine**. The only outbound network is the `Notification` hook (`scripts/notify.sh`) and the CVE check (`api.osv.dev`, ecosystem, package name and version only).
Telegram is only active when **you** fill in your own bot token and chat ID: through the plugin settings (`tg_token`, `tg_chat`; the token is kept in Claude Code's secure storage) or the environment variables `AICREW_TG_TOKEN` and `AICREW_TG_CHAT`. Do not keep the token in repository files.
When active it sends one message to `api.telegram.org` containing the notification text (e.g. "issue #N needs a decision") and the project folder name. No code, issue or conversation content.
Otherwise, scripts call `gh` and `git` on your behalf against your own project repository. Details: [`PRIVACY.md`](PRIVACY.md).

### Temporary grants

**Verdict comments the gate reads.** For `needs-security`, `needs-perf` and (with `--auto`, on any PR that is not documentation-only) QA, the gate needs a PR comment `Laporan security: lulus` / `Laporan perf: lulus` / `Laporan qa: lulus` plus `Commit: <head sha>`, either on its own line or on the same line (`Laporan qa: lulus Commit: abc1234`). The label, the verdict word (`lulus` pass, `gagal` fail) and `Commit` are case-insensitive; the last verdict for the head wins. Documentation-only means every changed file (and the old name of a renamed one) is under `docs/`, or is a top-level `README`, `CHANGELOG` or `PRIVACY` file with a `.md`, `.txt` or `.rst` extension, or `LICENSE`; a file list the gate cannot parse counts as not documentation. Manual merges by the owner do not require the QA verdict. **Merge result against the current target (`--auto`).** On a PR that is not documentation-only, `--auto` refuses when the PR is behind the target branch (`compare` `behind_by` > 0: update the branch, then wait for CI on the new head; green CI on the old head proves nothing about the merged result) and when CI is not green for the head: a failed or pending check, an infrastructure failure (reported as such, never as a code verdict), all checks `skipped`/`neutral`, a check that is `action_required` or `stale`, a workflow run for the head that has not finished (even if the checks registered so far are green), or no check-run while the repo has workflows. The latest run per check name and app wins (a run without a start time counts as the newest), so a green re-run replaces an old failure. A repo with no workflows passes. Documentation-only PRs are exempt, and a manual merge by the owner is never blocked (it only prints `PERINGATAN: PR tertinggal N commit`). Fork PRs fail closed. Semantic conflicts between two PRs are caught because the second PR must be updated first, so CI runs on the combined code.

**Owner holds and approvals.** Skip `owner-hold` issues during selection and resume, even when they have an open PR or unsatisfied blockers. Only the owner may remove `owner-hold`; general approval or bulk removal of `needs-principal` never releases it. Autopilot exits 3 when all remaining issues await the owner. `owner-actions.md` lists held issues separately with `gh issue edit N --remove-label owner-hold`. The automatic merge gate rejects holds on the PR, linked issues, or the issue named by an `issue-N` branch; manual owner merges remain available. If an issue has acceptance criteria marked `owner only`, write `Refs #N` instead of `Closes #N` in the PR body; the merge gate now enforces it: --auto refuses a PR that closes an issue with an unchecked owner only criterion, manual mode warns. Known limits: only unchecked checklist lines in the issue body are read (not headings, continuation lines or comments), and when GraphQL is exhausted every `#N` in the PR body counts as closed, so use `Refs` for mentions.

For changes to existing tests, request `Owner approval (scope: test-change <path>[, <path>...]): <text> (Commit: <sha>)`. A test file that only gains lines (`modified`, `additions` above 0, `deletions` 0, no `previous_filename`) needs no approval; edits, deletions, renames, removals, binary and mode-only changes still do. Known limit: added lines can still weaken an old test (an early `exit`), so the QA verdict must read the test diff. Each changed test needs an exact current path or a directory prefix ending in `/`; an empty list approves nothing. The gate reads any line, case-insensitively, only in unedited comments on the PR itself from OWNER/MEMBER/COLLABORATOR, excluding machine-prefixed comments. The SHA is informational. Added test files need no approval. `scope-extension` and `waiver` approvals are read by the orchestrator only; they never bypass the test-change gate. Agents must never write owner approvals themselves or reuse approval for a different scope.

Agents open no notifications of their own: add the waiting label and one `owner-action: <action> | <command> | <reason>` comment only. Autopilot collects the questions in one `owner-actions.md` and posts one note per state, rather than one notification per issue.

**Owner decisions after the last verdict (`--auto`).** A comment from an `OWNER`, `MEMBER` or `COLLABORATOR` on the PR or on a linked issue that is newer than the newest QA/security/perf verdict for the head (or, with no verdict, than the PR's creation) blocks the merge and is printed, until the PR author writes `Decision applied: <summary>` after it. Verdicts, waivers, `Decision applied:` and `owner-action:` notes do not count; orchestrator stop notes (`terblokir:`, `blocked-by-permission:`) do. A manual merge by the owner is never blocked.

**Reads through REST.** `pr-merge-check.sh` reads the PR, its comments, issue labels and diff through the REST API, so a green PR can still be merged while the GraphQL budget is exhausted. Only `closingIssuesReferences` is GraphQL-only: when GraphQL is exhausted the gate falls back to every `#N` in the PR body (stricter than the closing keywords) and prints a warning, fails closed on cross-repo or URL closing references, and fails closed if the REST timeline shows a Development-sidebar link it cannot resolve. If REST is exhausted too, it refuses and prints the reset time. Only comments whose `authorAssociation` is `OWNER`, `MEMBER` or `COLLABORATOR` count, for verdicts and for owner waivers alike; comments from anyone else (or with no association) are ignored. Baseline-scan warnings name `file:line`.

`pr-merge-check.sh <pr> <branch> --auto` never auto-merges `risk:L2`, unless the owner committed a structured grant to `docs/WORKFLOW.md` on the **target branch** (read over REST from `refs/heads/<branch>`, fail-closed):

```
## Temporary grants
- Grant: scope=merge; risk=L2; branch=integration; expires=2026-11-03T04:00:00+07:00; note=free text, last, no semicolons
```

Rules: only `scope=merge` and `risk=L2`; `branch` is an exact name and never the default branch; `expires` is ISO 8601 with a zone and at most 7 days ahead; unknown keys (for example `ci=`), duplicate keys, spaces around `=`, control characters, or lines inside code fences/HTML comments/other sections are not grants. A PR that touches `docs/WORKFLOW.md` (also by rename) is never auto-merged, so an agent cannot grant itself anything through a PR. All other gate conditions (CI, labels, QA evidence, CVE) still apply. A grant dated more than 7 days ahead is inactive until it is within 7 days of expiry (it becomes valid without a new commit). Only the first `## Temporary grants` section counts and any other heading ends it. The gate prints the grant it used; run it again right before `gh pr merge`. **Requirement:** protect `docs/WORKFLOW.md` on the integration branch (branch protection or CODEOWNERS); the gate is a convention for anyone who can push or merge directly.

**Local suite instead of CI (`scope=ci-local`).** When CI cannot start (billing, no runner: `ci-classify.sh` says `infrastructure`) the owner may write `- Grant: scope=ci-local; branch=<branch>; expires=<time>; note=<text>` in `docs/WORKFLOW.md` of the target branch. The gate then accepts a trusted `Laporan ci-lokal: lulus` + `Commit: <head>` comment (full local suite output) in place of green CI, prints a warning, and never does so for a code failure, pending CI, the default branch, or an expired grant. Limit: the gate cannot verify that the suite was really run; it trusts the OWNER/MEMBER/COLLABORATOR comment, as with QA verdicts (the PR author may be one of them). The grant is bound to the branch, not to one PR: every non-docs PR to that branch whose CI is classified as infrastructure qualifies until it expires, and only then if every other check finished, none was cancelled, and each failed check comes from GitHub Actions.

**Message language (`scripts/lib/msg.sh`).** Script messages are catalogued in two languages. The language is `AICREW_LANG` (`en` or `id`), else `AICREW_LANG` in the file named by `AICREW_ENV_FILE`, else `Language: en|id` in `docs/WORKFLOW.md` (not `Artifact language:`, which is the language of code and commits), else English. An unknown value means English; a message missing in Indonesian falls back to English. Machine tokens that scripts read back (verdict lines such as `Laporan qa: lulus`, the `GAGAL:`/`PERINGATAN:` prefixes, TSV columns) are never translated. Migration of the existing messages is staged (#64).

**Timed autonomy (`scripts/autonomy.sh`).** Run by the **owner only** (for example `! bash scripts/autonomy.sh on 2026-11-05T04:00:00+07:00 [--branch <branch>] [--file <settings.json>]...`; `off` revokes, `status` reports): `on` adds the fixed allow set (`Bash(gh pr merge:*)`, `Bash(git merge:*)`, `Bash(git rebase:*)` and their `rtk` variants; never `docker`, `gh api`, `push`, or `--admin`) to `.claude/settings.local.json` and any `--file`, writes the `note=autonomy.sh` grant line into `docs/WORKFLOW.md` (default branches are refused; `until` must be ISO 8601 with a timezone, in the future and at most 7 days ahead), records state in `.aicrew/autonomy.json`, and starts a detached `_expire` helper that checks wall-clock time (`date +%s`) and runs `off` once `until` passes (surviving laptop sleep). `off` removes only the settings entries and `note=autonomy.sh` grant line it added, preserving pre-existing owner rules and template entries; if the helper died before expiry, `status` and `preflight.sh` flag the leftover state as `KEDALUWARSA`. Agents are denied `Bash(*autonomy.sh on*)`, `Bash(*autonomy.sh _expire*)` (plus `rtk` variants) and `Edit`/`Write` on `.aicrew/autonomy.json`, and must never run `on`. **Limits:** the Bash permission entries are not branch-scoped (`Bash(gh pr merge:*)` matches the existing `agent-after-qa` mode, not a sandbox); safe merging and default-branch protection still rely on `pr-merge-check.sh --auto` (which rejects default-branch PRs and `risk:L2` without a valid grant), the `git push ... main` deny rules, and GitHub branch protection (and in Orca, deny rules are not enforced when `--dangerously-skip-permissions` is active).

## 🧱 Stability
From 1.0 aiCrew follows [Semantic Versioning](https://semver.org/). The public interface is: the flags and exit codes of `scripts/*.sh` documented in this README, the keys and values of `docs/WORKFLOW.md`, the default label names, and the `.aicrew/autopilot.json` format. Skill and agent wording, log lines and messages are not part of that interface and may change in any minor release. Behavior changes to defaults are listed under *Behavior changes* in [`CHANGELOG.md`](CHANGELOG.md).

**`.aicrew/autopilot.json`.** Keys: `phase` (`running`, `idle-interrupted`, `waiting-owner`, `sleeping-limit`, `done`, `stuck`, `gh-down`), `round`, `idle_seconds`, `heartbeat` (epoch seconds), `current` (array of `{issue, role}` for issues labeled `in-progress` at the start of the round; `role` is the first `role:*` label alphabetically, or `null`) and `last_completed` (`{pr, merged_at}` of the latest PR merged during a round, or `null`). The Indonesian keys `fase`, `putaran`, `idle_sejak_detik`, `detak` (and the old phase values `putaran`, `idle-diinterupsi`, `menunggu-owner`, `tidur-limit`, `selesai` in `fase`) are still written with equivalent values as deprecated aliases through 1.x.

**Deprecated aliases (accepted through 1.x, removal only in a major release).** Scripts: `alur-terjadwal.sh`, `menunggu-rilis.sh`, `terintegrasi.sh` (now `scheduled-workflow.sh`, `awaiting-release.sh`, `integrated.sh`). Options: `--versi`, `--sejak`, `--tanggal`, `--tulis`, `--ekstrak`, `--buka-pr`, `--cek`, `--hitung`, `--parse-badan`, `--setelah-merge`, `--tandai` (now `--version`, `--since`, `--date`, `--write`, `--extract`, `--open-pr`, `--check`, `--count`, `--parse-body`, `--after-merge`, `--mark`). `WORKFLOW.md` keys such as `Cabang integrasi`, `Bersihkan setelah merge`, `Pemeriksaan CVE`, `Paket privat`, `Kartu Done`, `Profil` and values such as `ya`, `tidak`, `laporkan`, `agen-setelah-QA`, `agen-setelah-merge` are rewritten to the English forms by `scripts/lib/wf-normalize.sh`. Labels `di-integrasi`, `keputusan-otomatis`, `belum-dipecah`, `tanpa-induk`, `menunggu-rilis` remain recognized on existing issues.

## ⚠️ Warning

> [!WARNING]
> This plugin runs code, creates worktrees, runs `git push`, opens and (if you allow it) merges PRs on your behalf, and can run unattended.
> Review the permission list before installing, start with a small project, and set a cost cap. Provided as is, without warranty (see `LICENSE`).

## 🧪 Tests
`bash tests/run.sh` (offline; needs bash and jq). Also run on GitHub Actions.

## 📄 License and credits
Licensed under **MIT**: free to use, modify and share. Copyright (c) 2026 goeroeku. aiCrew is part of AICosystem. Copies or derivatives must keep the copyright notice and license text ([`LICENSE`](LICENSE)).
