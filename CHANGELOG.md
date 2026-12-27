# Changelog

All notable changes to aiCrew are documented in this file.
The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Entries before 0.11.0 were reconstructed from tags, merged pull requests and commit history.

## [Unreleased]

### Fixed

- Merge gate: a GitHub pull request whose diff is over 300 files (GitHub answers HTTP 406) is no longer unmergeable.
  Only that refusal falls back to the same three-dot diff read from local git, pinned to the pull request's base and head
  SHAs, with renames off; the baseline scan is unchanged. Any other diff error, a missing base SHA, or a SHA absent locally
  still fails closed.

## [1.7.0] - 2026-11-29

### Added

- GitLab backend for the autopilot path: `Forge: github|gitlab` in `docs/WORKFLOW.md` (or detected from the `origin` remote) selects `gh` or `glab` through `scripts/lib/forge.sh`; `Quota mode: local` still works on both forges (#189)
- GitLab merge gate: verdict notes only from project members with Developer access or higher and bound to the head SHA, pipeline must succeed, a closing issue and a complete file list are required, and the merge is pinned to the SHA through the API and re-read afterwards; fails closed (#189)
- `autopilot.sh`, `resume.sh`, `integrated.sh`, `owner-actions.sh`, `codex-prompt.sh`, `file-overlap.sh` and the blocked-* scripts run on GitLab; the orchestrate and breakdown skills carry the `glab` equivalents (#189)

### Changed

- Scripts without a GitLab equivalent (board, epic-link, release notes and report, tick-status, issue-close, label-remove, backend-sync, cve-audit) exit 2 with a clear message on GitLab; `cleanup.sh` is skipped there (#189)

### Behavior changes

- `ci-local` grants and infrastructure classification of CI failures do not apply on GitLab: a failed pipeline always refuses the merge (#189)
- `autopilot.sh` exits 7 when `Forge:` contradicts the remote host (#189)

## [1.6.1] - 2026-11-24

### Fixed

- `pr-merge-check.sh --after` no longer fails with `jq: error: syntax error, unexpected as` on jq 1.7.1: the `if ... end` is parenthesized before `as $s`. Before, every merged PR was reported as not MERGED, which stalled the autopilot finish-merge step. (#186)

## [1.6.0] - 2026-11-22

### Added

- `scripts/lib/msg.sh` message catalog with English default and Indonesian option (`AICREW_LANG`, `Language:` in WORKFLOW.md); script messages migrate to it in later releases. (#147)
- PRD `Abuse cases and limits`, unbounded-input labelling in breakdown, a bounded local load smoke in aicrew-perf, and resource-exhaustion and crash-dump checks in aicrew-security. (#151)
- design spec for a tiered GraphQL/REST/local backend (no behavior change yet) (#159)
- GitHub writes are queued locally when the quota is exhausted and synced automatically after the reset (backend-sync.sh) (#169)
- merge-pr.sh: L0/L1 PRs merge locally with self-run tests while the GitHub quota is exhausted (fail-closed); Quota mode and Test command in WORKFLOW.md (#170)
- local issue store and issue.sh for the standalone Quota mode: local (no GitHub); ghx routes issues, labels and comments to it (#171)
- Quota mode: local can merge without GitHub: local PR model, ff-only merge with self-run tests, owner approval via owner-local.sh (interactive terminal, bound to commit and issue state) (#172)
- Quota mode: local works end to end without GitHub (integrated, resume, owner-actions, blocked-note, codex-prompt, preflight; GitHub-only scripts say so); skills, agents and README describe the local flow (#173)
- issue-close.sh and label-remove.sh (REST, fixed paths, refuse epic/needs-principal/owner-hold) and a close-on-integration-merge workflow template (#177)
- tick-status.sh: one-command REST-only status of open issue PRs (CI class, verdicts per head sha, executor state) (#178)
- the permission template installs a narrow Docker set (docker info, docker compose -f <file> up|exec|ps|down) only when the project test target needs Docker (#183)

### Changed

- Agents and templates are now written in English; verdict tokens that scripts read back are unchanged. (#148)
- Skills are now written in English; kickoff asks for the message language and writes `Language:` to docs/WORKFLOW.md. (#149)
- Merge gate messages come from the message catalog and are English by default; set `Language: id` or `AICREW_LANG=id` for Indonesian. (#150)
- Autopilot, autostart, owner summary, budget, notify and blocked-note messages come from the message catalog and are English by default; set `Language: id` or `AICREW_LANG=id` for Indonesian. (#152)
- Cleanup, release report and notes, resume, worktree, autonomy, version and overlap messages come from the message catalog and are English by default; set `Language: id` or `AICREW_LANG=id` for Indonesian. (#153)
- senior-coder and devops agents no longer end their turn with background commands still running (#166)
- senior-coder, qa and the Codex prompt template forbid skipping database or integration tests to make them pass (#174)
- the remaining script messages (cve-check, cve-audit, grants, baseline-scan, preflight, ghx, issue, board and others) follow the message language: English by default, Indonesian with AICREW_LANG=id or `Language:` in docs/WORKFLOW.md (#180)
- the last stray messages (cve-audit, board, baseline-scan, lock) follow the message language (#184)

### Fixed

- the merge gate no longer prints gh's "event listen" hint, so the verdict is the last line (#167)
- autopilot waits for the GitHub quota reset instead of stopping, and switches to REST with ETag before the GraphQL quota is exhausted (#168)
- unattended agents can run `git -C <worktree> merge` and `git rebase`; `--exec`/`-x` stay denied for that form (#175)
- local issue store: parallel creates could collide on a number; orphaned-lock takeover could steal a live lock (#176)
- board.sh no longer leaves orphan child processes when killed, has an internal timeout, and moves many cards with one --apply process (#179)

### Behavior changes

- without `AICREW_LANG` or `Language:` the gate now prints English messages; set `Language: id` in docs/WORKFLOW.md or `AICREW_LANG=id` to keep the Indonesian text. (#150)
- the merge gate prints English messages unless `Language: id` (docs/WORKFLOW.md) or `AICREW_LANG=id` is set; the `GAGAL:`/`PERINGATAN:`/`ok:` prefixes are unchanged. (#150)
- without `AICREW_LANG` or `Language:` these scripts now print English; set `Language: id` in docs/WORKFLOW.md or `AICREW_LANG=id` to keep Indonesian. (#152)
- autopilot, autostart, owner-actions, budget, notify and blocked-* print English messages unless `Language: id` (docs/WORKFLOW.md) or `AICREW_LANG=id` is set; machine prefixes and exit codes are unchanged. (#152)
- without `AICREW_LANG` or `Language:` these scripts print English; set `Language: id` in docs/WORKFLOW.md or `AICREW_LANG=id` for Indonesian. (#153)
- cleanup, release-report, release-notes, resume, worktree-for-issue, autonomy, awaiting-release, build-release, check-version, file-overlap and integrated print English messages unless `Language: id` (docs/WORKFLOW.md) or `AICREW_LANG=id` is set; machine tokens and exit codes are unchanged. (#153)

## [1.5.0] - 2026-11-04

### Added

- Codex delegation helpers: a probe, an issue-embedded prompt builder, and an empty-diff check that triggers a fallback to a Claude subagent within the round. (#127)
- A blocked issue is marked once (`blocked-mark.sh`) and the orchestrator continues with other ready issues; when everything left is blocked the autopilot waits for the owner (exit 3) and lists the blockers instead of stopping as stuck. (#128)
- `blocked-note.sh` posts a one-time `blocked-by-permission:` note with the rule to add, and preflight warns about label names that differ from `label.sh`. (#129)
- `owner-hold` label and `Owner approval (scope: test-change ...)` comments: the autopilot never works held issues and the merge gate refuses automatic merges of held issues and of PRs that change existing test files without a scoped owner approval. (#130)
- `worktree-for-issue.sh <n> --ensure <path> <basis>` enforces one canonical branch per issue and continues from the first attempt's commits. (#135)
- `autonomy.sh on|off|status` turns timed temporary authorization on and off with one command (fixed allow set, expiry helper, grant line in WORKFLOW.md). (#136)
- A `scope=ci-local` temporary grant lets a trusted local full-suite verdict replace CI, only while CI cannot start (infrastructure). (#137)

### Changed

- The merge gate reads through REST so a green PR can still be merged while the GraphQL budget is exhausted, and it names the reset time when REST is exhausted too. (#122)
- The autopilot no longer spends rounds on a PR whose CI cannot start (billing, no runner): it writes one owner-action line and waits for the owner. (#123)
- The auto-merge gate refuses a PR that is behind the target branch or whose CI is not green for its head, so the merged result is what CI has tested. (#125)
- The auto-merge gate refuses a PR when an owner or collaborator comment arrived after the last QA/security/perf verdict, until the PR author acknowledges it with `Decision applied:`. (#126)
- the autopilot status and owner summary now name the command behind a `blocked-by-permission:` comment instead of showing `-`. (#131)
- the automatic merge gate no longer asks for an owner approval when a test file only gains lines; edits, deletions, renames, binary and mode-only changes still need one. (#133)
- the automatic merge gate now refuses a PR that closes an issue with an unchecked `owner only` criterion; use `Refs #N` instead. (#134)

### Fixed

- `cleanup.sh` ignores untracked agent scratch files, and `resume.sh` falls back to REST when GraphQL is exhausted. (#140)
- A permission block now stops only that PR (SKILL), and the autonomy expiry helper survives a hangup (nohup). (#144)

### Security

- The permission template denies direct pushes to main and master (the issue-branch push stays allowed). (#124)

### Behavior changes

- the merge gate keeps working while the GraphQL budget is exhausted (it warns and checks all `#N` in the PR body), and names the REST reset time when REST is exhausted. (#122)
- after re-running `install-permissions.sh`, an agent can no longer push directly to main or master. (#124)
- `--auto` refuses non-documentation PRs that are behind the target or whose CI is not green for the head; update the branch and wait for CI before merging. (#125)
- `--auto` refuses a PR when a trusted comment on the PR or a linked issue is newer than the last verdict for the head and no `Decision applied:` from the PR author follows it. (#126)
- `--auto` now refuses PRs that modify existing test files unless an owner approval comment on the PR names them. (#130)
- `--auto` accepts PRs that only append lines to existing test files without an `Owner approval (scope: test-change ...)` comment. (#133)
- `--auto` refuses `Closes #N` when issue N has an unchecked checklist line marked owner only. (#134)
- `--auto` accepts a PR whose CI cannot start when a valid `scope=ci-local` grant and a trusted `Laporan ci-lokal: lulus` comment exist for the head; code failures are never replaced. (#137)

## [1.4.0] - 2026-11-03

### Added

- `autopilot.log` now gets one `putaran N: ringkasan:` line per round with duration, exit code, PRs merged during the round, open PRs with head SHA and the `--max-total` counter (#91)
- `.aicrew/autopilot.json` now has English keys (`phase`, `round`, `idle_seconds`, `heartbeat`) plus `current` and `last_completed`; the Indonesian keys and phase values are still written with equivalent values as deprecated aliases through 1.x (#94)
- `pr-merge-check.sh --auto` now requires a QA verdict (`Laporan qa: lulus` with `Commit: <head>`) for every PR that is not documentation-only (#100)
- `scripts/runner-check.sh` lists the tools a CI runner is missing (from test logs and workflow files) before the first job, plus self-hosted runner guidance in the devops role (#101)
- New `scripts/ci-classify.sh` tells a CI infrastructure failure (billing, no runner) apart from a code failure so rounds are not spent re-running jobs. (#105)
- One branch per issue: `resume.sh` finds work by issue number, and the new `worktree-for-issue.sh` refuses to start a second worktree beside unfinished work. (#106)
- A second `autopilot.sh` in the same repo is refused (exit 6) instead of starting a second orchestrator. (#120)

### Changed

- `orchestrate` now aborts a conflicting merge with the target branch, keeps the PR worktree clean, and reports the conflicting files with a one-line classification (mechanical or design decision) instead of retrying (#90)
- the autopilot permission template now also allows `git merge`, `make` and `go test` (installed by `install-permissions.sh`) (#93)
- `resume.sh` action names are now English (`finish-merge`, `continue-pr`, `check-branch`, `requeue`, `check-release`); the old names stay in a new fourth column as deprecated aliases through 1.x (#95)
- `preflight.sh` now warns (AWAS) when the merge mode is `agent-after-qa` and no `gh pr merge` permission rule exists; with mode `owner` it stays informational (#98)
- verdict comments accept the commit on the same line, are case-insensitive, and the error message shows the accepted format; baseline-scan warnings name `file:line` (#100)
- the "still stuck" fingerprint now also covers `docs/WORKFLOW.md` and the permission rules of the settings files, so editing them lets a restart run a round; exit 5 logs one line per backoff period (`AICREW_STUCK_BACKOFF`, default 900 s) and prints a `--retry-stuck` hint (#102)
- The merge gate only accepts QA/security/perf verdicts and owner waivers from OWNER, MEMBER or COLLABORATOR comments. (#104)
- Preflight now names a missing `git merge` / `git rebase` permission (merge mode agent-after-qa) and the permission template includes `git rebase`. (#118)
- `integrated.sh` can now fix the issue labels itself, `board --sync` fills in a missing Done status, and all scripts are shipped executable. (#119)

### Fixed

- the merge mode in `docs/WORKFLOW.md` is now read by one shared helper for `preflight.sh` and `install-permissions.sh`; values wrapped in backticks or bold, keys mid-line and mixed case are accepted, and ambiguous or unknown values fall back to `owner` (#103)

### Behavior changes

- `resume.sh` output has a fourth tab-separated column and column 2 now carries the English action name (#95)
- `pr-merge-check.sh --auto` refuses non-documentation PRs without a QA verdict for the head commit (#100)
- after upgrading, the first start can run one extra round because the stored fingerprint format changed (#102)
- verdict and waiver comments posted by accounts that are not owner/member/collaborator are ignored by the merge gate. (#104)

## [1.3.0] - 2026-11-02

### Added

- temporary grants (a `## Temporary grants` section in `docs/WORKFLOW.md`, read from the target branch) that let `pr-merge-check.sh --auto` accept `risk:L2` PRs until an expiry time of at most 7 days; the default branch is never allowed (#84)
- `scripts/file-overlap.sh`: `breakdown` now detects two issues that create or edit the same file without a `Blocked by` order and asks for them to be serialized or split (#87)
- `preflight.sh` warns (AWAS) when the Bash allow rules that unattended subagents need are missing from the effective settings, and names each missing rule (#88)

### Behavior changes

- `pr-merge-check.sh --auto` now refuses any PR that touches `docs/WORKFLOW.md` and needs REST access to the PR file list (fails closed) (#84)

## [1.2.0] - 2026-11-02

### Added

- `board.sh --sync-cards` moves task cards (Backlog, Ready, In progress, In review) from labels, PRs, worktrees and blockers; the autopilot runs it automatically when the board is enabled (#72)
- the autopilot writes `.aicrew/owner-actions.md` (one line per owner action, with command and reason) when it starts waiting for the owner, and puts the path in the log and the notification (#82)

### Changed

- `orchestrate` reads the latest owner decision before applying `needs-principal` and reports implementation or environment blockers as `terblokir:` comments instead of an owner decision (#77)

### Fixed

- Autopilot restarted by a supervisor no longer burns model rounds while the issue/PR state is unchanged since it stopped as stuck: it exits 5 immediately (`--retry-stuck` overrides). (#70)
- The idle watcher no longer prints `Terminated: 15 sleep` each round. (#70)
- `autostart.sh resume` now recovers a repo that stopped as stuck (exit 5), and a failing `gh` at autopilot start no longer deletes the stuck marker (#74)
- the autopilot no longer reads a failing `gh` as "only needs-principal left" (false exit 3); it retries with a pause and exits 6 after five consecutive failures (#76)

### Behavior changes

- autopilot has a new exit code 5 (still stuck on restart); supervisors that treat every non-zero exit alike are unaffected. (#70)
- the autopilot has a new exit code 6 (`gh` unreadable five times in a row); `autostart.sh` treats it like 3 and retries on the next tick. (#76)

## [1.1.0] - 2026-11-02

### Changed

- Commands, options, `WORKFLOW.md` keys and values, script names and default labels are now English; the Indonesian forms keep working as deprecated aliases. (#65)
- README banner and social preview images are in English. (#65)

### Behavior changes

- default label names are now `integrated`, `auto-decision`, `unsplit`, `awaiting-release` and `no-parent`; issues that already carry the old default labels are still recognized. (#65)

## [1.0.0] - 2026-11-01

### Added

- CHANGELOG.md with the full history from 0.1.0, and a Stability section in the README that defines the public interface under SemVer. (#53)

### Changed

- Public documentation is now in English: README.md, PRIVACY.md, plugin and marketplace descriptions and the user-facing settings text. (#53)

## [0.12.0] - 2026-11-01

### Added

- Idle watchdog in `autopilot.sh`, on by default (30 minutes): a `claude -p` round with no transcript activity and no non-helper child process is interrupted (SIGINT, then SIGTERM after a grace period, never SIGKILL) and the next round starts with a fresh issue list. Options `--idle-limit`, `--round-timeout` and the matching `AICREW_IDLE_*` / `AICREW_ROUND_TIMEOUT` variables (#52)
- `.aicrew/autopilot.json` health status with phase, round, idle seconds and a heartbeat (#52)
- `orchestrate` unattended-mode guidance: end the turn after the report when only waiting for the owner (#52)

### Changed

- Issues whose `## Blocked by` blockers are themselves waiting (needs-principal or an open PR) now count as waiting for the owner; the check stops at the first plainly Ready issue to save GraphQL quota (#52)

### Behavior changes

- The idle watchdog is enabled by default: a session that sits idle for more than 30 minutes is interrupted. Disable with `--idle-limit 0`.

## [0.11.1] - 2026-11-01

### Changed

- Release-note keys are English: `Release note:`, `Behavior change:` in PR bodies and `Release notes: CHANGELOG.md | external | none` in `docs/WORKFLOW.md` (#51)
- The artifact-language rule now also covers database, branch, command, flag and configuration-key names (#51)

### Behavior changes

- The Indonesian keys introduced in 0.11.0 (`Catatan rilis:`, `Perubahan perilaku:`) are no longer recognized.

## [0.11.0] - 2026-11-01

### Added

- `scripts/release-notes.sh`: builds a `CHANGELOG.md` section from marked lines in the bodies of PRs merged since the previous tag (`--versi`, `--sejak`, `--tulis`, `--ekstrak`); opt-in, deterministic, REST + git only (#50)
- PR gate warns when a PR has no release-note line; `check-version.sh` warns when the version has no CHANGELOG section; `release.yml` uses the CHANGELOG section as the release description (#50)
- `templates/pull_request_template.md`; release-notes rules for the `senior-coder` agent (#50)
- `release-report.sh --versi` embeds a draft section in the release-candidate report (#50)

### Changed

- The epic progress comment explains that `In review` is intentional (ready for the owner to close) (#49)

## [0.10.1] - 2026-11-01

### Added

- `templates/dependabot.yml`: groups minor/patch GitHub Actions updates and documents toolchain bumps as decisions (#46)
- `cve-audit` skill documents the bridge pattern for repositories released from a non-default branch (#45)

### Changed

- `templates/WORKFLOW.md` notes that orchestrator worktrees are removed together with their ignored files (#47)

## [0.10.0] - 2026-11-01

### Added

- `scripts/terintegrasi.sh`: verifies that a merged PR actually reached the integration branch before the integrated label, closing the issue or moving the card to Done (#41)
- Scheduled-workflow warning in `pr-merge-check.sh` for PRs that add `schedule`/`workflow_dispatch` workflows or `dependabot.yml` to a non-default branch; `menunggu-rilis` label and `scripts/menunggu-rilis.sh` keep such issues open until the files reach the default branch (#41)
- `cve-audit.sh` reports scheduled workflows that exist only on the integration branch (#41)
- `aicrew-ui-ux` asset guidance: SVG icons and logos (#40)

### Behavior changes

- `board.sh --sync` with `Tutup issue setelah merge integrasi: ya` no longer closes an issue without proof: exactly one merged PR from `issue-<n>` that reached the integration branch is required.
- Without a known integration branch, `terintegrasi.sh` only accepts PRs merged into the default branch (exit 2 otherwise).

## [0.9.1] - 2026-11-01

### Added

- `--reset-total` for `autopilot.sh`; the `--max-total` stop message now states the current value (#37)

### Fixed

- `board.sh` prints usage and exits 64 when arguments are missing (#38)

## [0.9.0] - 2026-11-01

### Added

- `scripts/cve-private.sh` collects the private-package patterns (#35)

### Security

- Private packages are never sent to OSV: patterns from a `Paket privat:` line in `docs/WORKFLOW.md`, `GOPRIVATE` (Go) and project `.npmrc` scopes mapped to non-public registries are removed before any query, including base-version queries. Skipped packages are reported as a count, never by name, and are not treated as safe. The gate reads patterns from the target branch and fails closed when they cannot be read (#35)

### Behavior changes

- Packages matching a private pattern are skipped by the CVE check instead of being sent to OSV; they are reported as not checked.

## [0.8.2] - 2026-11-01

### Fixed

- Autopilot limit detection is no longer fooled by normal reports that contain the word limit; the exit code is logged and suspicious output is archived (#33)

## [0.8.1] - 2026-11-01

### Fixed

- `cleanup.sh`: merged-PR evidence must be based on the default or integration branch; stacked PRs merged into a parent branch are not evidence (#31)
- Project v2 REST calls use `fields[]=` (#31)

## [0.8.0] - 2026-11-01

### Added

- `scripts/cleanup.sh`: reports and (with `--apply`) removes branches and worktrees proven merged (ancestor of the default/integration branch, or a merged PR with the same head SHA); never uses `--force`, prints tip SHAs for recovery, remote deletion with compare-and-swap (#26)
- `Bersihkan setelah merge: ya|laporkan|tidak` option and `orchestrate` cleanup step; `preflight` warns when the repository does not delete branches on merge and counts merged leftovers (#26)

### Behavior changes

- `Bersihkan setelah merge` defaults to `ya` for orchestrator-owned branches and worktrees (`issue-<n>`, `<repo>-wt-<n>`) when the line is missing from `WORKFLOW.md`.

## [0.7.0] - 2026-11-01

### Added

- Dependency CVE check against OSV: `scripts/cve-check.sh` (npm `package-lock.json`, Go `go.mod`, PyPI `requirements*.txt`) with target version and patch/minor/major advice, new-versus-existing exposure (#23)
- `pr-merge-check.sh` CVE gate for new or changed packages, with owner waiver `(cve)`; opt-out `Pemeriksaan CVE: tidak` read from the target branch (#23)
- `scripts/cve-audit.sh` and the `cve-audit` skill: one issue per vulnerable package, no duplicates (#23)

### Security

- Outbound network to `api.osv.dev` (ecosystem, package name and version only); unranked severity (`UNKNOWN`) is treated like HIGH; the gate fails closed when OSV is unreachable (#23)

### Behavior changes

- The dependency CVE gate is on by default: a PR that touches a lockfile can be rejected for new HIGH/CRITICAL/UNKNOWN exposure on production dependencies, and an unreachable OSV rejects the PR (fail-closed). Opt out with `Pemeriksaan CVE: tidak`.


## [0.6.4] - 2026-11-01

### Added

- REST fallback when the shared GraphQL limit is hit: `scripts/ghx.sh`, `board.sh`, `epic-link.sh` retry once through REST and announce `mode cadangan REST`; GraphQL-only steps are skipped with a warning, never guessed (#20)
- `pr-merge-check.sh` stays fail-closed but explains the GraphQL limit and the reset time (#20)

### Fixed

- Large REST pages go through stdin; the progress comment is not overwritten when a card is rejected (#20)

## [0.6.3] - 2026-10-31

### Added

- `scripts/lock.sh`: named lock for shared stacks (Docker/Keycloak) (#14)
- `tanpa-induk` label: issues intentionally outside an epic are skipped by `epic-link.sh --check` (#14)

## [0.6.2] - 2026-10-31

### Changed

- `board-init.sh` prints the manual UI steps on the normal path; `epic-link.sh` fails loudly; `--check` warns at the 200-issue limit (#13)

## [0.6.1] - 2026-10-31

### Added

- `epic-link.sh --check` lists open non-epic issues without a parent (#12)

### Changed

- Concept documentation (journey = epic = parent) and manual UI steps (#12)

### Fixed

- Integration branch name parsing with a trailing dot; safe rewrite of epic bodies (#12)

## [0.6.0] - 2026-10-31

### Added

- `scripts/epic-link.sh`: native sub-issues and checklist, `--inherit` so follow-up issues inherit their source epic (#11)
- Epic progress comment (`6/9 Done, 1 In progress`) and epic status that is not misleading; `WORKFLOW.md` is read from the integration branch; option `Tutup issue setelah merge integrasi` (#11)

### Changed

- Discovery and not-split labels are configurable; a closed epic is not mirrored to Done (#11)

## [0.5.1] - 2026-10-31

### Added

- Journeys are derived automatically from the PRD discussion; `breakdown` proposes journeys when the PRD has none (#10)

## [0.5.0] - 2026-10-31

### Added

- Journey/epic model: PRD and EPIC templates, `breakdown` creates one epic per journey (#9)
- Kanban: epic status computed from its children by `board.sh --sync`; epics appear on the board (#9)

### Changed

- Epics are not work: ignored by autopilot, the release report and resume (#9)

## [0.4.1] - 2026-10-31

### Changed

- `ISSUE.md` template is written in English, matching the default artifact language (#7)

## [0.4.0] - 2026-10-31

### Added

- Notification drivers `telegram | orca | both` in `notify.sh` (#6)
- `board-init.sh` creates a kanban board view; `.gitignore` entries for `.aicrew/` and `.claude/settings.local.json` through `kickoff` (`ensure-gitignore.sh`) (#6)
- Risk classes `risk:L0/L1/L2`: `breakdown` labels issues, auto-merge refuses `risk:L2` (#6)
- Configurable label names (`label.sh`) for the integrated and auto-decision labels; absolute worktree base path for Orca workspaces; `board.sh --sync` mirrors issues closed without a PR to Done when `Kartu Done: agen-setelah-merge` (#6)
- `preflight` warns about bypass-permissions launches; cross-repository discovery safety boilerplate in `ISSUE.md` (#6)

### Security

- `install-permissions.sh` grants merge permission per mode and adds deny rules for `gh repo delete`, `gh auth`, `gh ssh-key`, `gh gist` (#6)

### Behavior changes

- Merge permission is no longer granted unconditionally by `install-permissions.sh`; it depends on the configured merge mode.

## [0.3.0] - 2026-10-31

### Added

- `scripts/autostart.sh`: per-project macOS LaunchAgent that starts the autopilot (#5)
- The autopilot waits for the owner (merge or decision) by polling `gh` cheaply instead of running `claude` (#5)

### Behavior changes

- When a round changes nothing and every remaining issue only waits for a human, the autopilot now stops running `claude` and polls `gh`, ending with exit 3 after the wait limit instead of looping.


## [0.2.0] - 2026-10-31

### Added

- `aicrew-perf` role, `Batas perangkat keras` section and the `needs-perf` flow (#2, #3)
- `needs-security` and `needs-perf` merge gates: the PR must carry a passing report bound to the head commit, or an owner waiver with a reason (#2, #3)
- `scripts/baseline-scan.sh`: secrets, new dependencies and path warnings on the PR diff (#2, #3)
- The release verdict checks performance and security reports (#2, #3)

### Fixed

- Closing references, scoped waivers, a sturdier scanner, last verdict wins, labels matched case-insensitively (#2, #3)

### Behavior changes

- PRs labeled `needs-security` or `needs-perf` can no longer be merged through the gate without a passing report bound to the head commit or an owner waiver.


## [0.1.2] - 2026-10-31

### Added

- `scripts/guard-attribution.sh` hook blocks AI attribution in commits and PRs

### Changed

- Default artifact language is English for code, comments, commits and labels (#1)
- AI attribution is forbidden in all artifacts (#1)

### Behavior changes

- Commits and PRs that contain AI attribution are now blocked by the guard hook.

## [0.1.1] - 2026-10-28

### Added

- `PRIVACY.md`; Telegram settings through sensitive `userConfig`; directory listing columns
- Automatic release when the version in `plugin.json` is bumped (`release.yml`, `build-release.sh`)

### Fixed

- Removed `.gitattributes` that blocked the Anthropic plugin directory

## [0.1.0] - 2026-10-28

### Added

- Initial release: skills `kickoff`, `prd`, `breakdown`, `orchestrate`; agent roles `principal`, `senior-coder`, `qa`, `security`, `devops`, `ui-ux`, `reviewer`
- Scripts for autopilot, budget limits, resume, board, pre-flight checks, release report, PR merge gate and Telegram notifications; templates for ISSUE, PRD and WORKFLOW
- Visual identity, marketplace installation instructions and the release/test workflows
