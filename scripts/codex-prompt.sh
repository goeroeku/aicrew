#!/usr/bin/env bash
# Build a self-contained Codex prompt from an issue (body, acceptance criteria, owner comments),
# so Codex needs no gh call. Usage: codex-prompt.sh <issue-number>
set -o pipefail
n="${1:-}"
case "$n" in ''|*[!0-9]*) echo "usage: codex-prompt.sh <issue-number>" >&2; exit 2;; esac
if source "$(dirname "$0")/ghx.sh" 2>/dev/null && ghx_local; then   # Quota mode: local: dari store; komentar pemilik = author owner
  ls_view "$n" 2>/dev/null | jq -r --arg n "$n" '"# Issue #\($n): \(.title)\n\n## Issue body (includes acceptance criteria)\n\n\(.body // "")\n\n## Owner comments\n\n" + (([.comments[]? | select(.author == "owner") | .body] | join("\n\n---\n\n")) // "")' \
    || { echo "codex-prompt: cannot read issue #$n" >&2; exit 1; }
  exit 0
fi
if source "$(dirname "$0")/lib/forge.sh" 2>/dev/null && { forge_stop_on_conflict; [ "$(forge_kind 2>/dev/null)" = gitlab ]; }; then   # gitlab (#189): judul/isi + catatan anggota tepercaya (access_level>=30) lewat forge
  t="$(forge_issue_text "$n")" && cm="$(forge_notes "$n" issue)" || { echo "codex-prompt: cannot read issue #$n" >&2; exit 1; }
  jq -rn --arg n "$n" --argjson t "$t" --argjson c "$cm" '"# Issue #\($n): \($t.title)\n\n## Issue body (includes acceptance criteria)\n\n\($t.body)\n\n## Owner comments\n\n" + ([$c[] | select(.trusted) | .body] | join("\n\n---\n\n"))' \
    || { echo "codex-prompt: cannot parse issue #$n" >&2; exit 1; }
  exit 0
fi
json="$(gh issue view "$n" --json title,body,comments 2>&1)" || { echo "codex-prompt: cannot read issue #$n: $json" >&2; exit 1; }
printf '%s' "$json" | jq -r --arg n "$n" '
  "# Issue #\($n): \(.title)\n\n## Issue body (includes acceptance criteria)\n\n\(.body // "")\n\n## Owner comments\n\n" +
  (([.comments[]? | select(.authorAssociation == "OWNER" or .authorAssociation == "MEMBER" or .authorAssociation == "COLLABORATOR") | .body] | join("\n\n---\n\n")) // "")' \
  || { echo "codex-prompt: cannot parse issue #$n" >&2; exit 1; }
