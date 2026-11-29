#!/usr/bin/env bash
# aicrew blocked-note: say once that a permission denial blocked a PR. Usage: blocked-note.sh <pr> <command>
# Posts ONE comment "blocked-by-permission: <command>" (idempotent per command) and prints the settings rule to add.
source "$(dirname "$0")/lib/msg.sh"
[ $# -eq 2 ] || { echo "$(msg blocked.note_usage)" >&2; exit 64; }
set -euo pipefail
source "$(dirname "$0")/ghx.sh"; source "$(dirname "$0")/lib/forge.sh"
pr="$1"; cmd="$2"; line="blocked-by-permission: $cmd"
if ghx_local; then   # Quota mode: local: komentar di isu lokal (nomor PR = nomor isu), idempoten
  ls_comments "$pr" | jq -e --arg l "$line" 'any(.[]; .body == $l)' >/dev/null 2>&1 || ls_comment "$pr" "$line"
  echo "$(msg blocked.note_allow_hint "$cmd")"; exit 0
fi
forge_stop_on_conflict
if [ "$(forge_kind 2>/dev/null)" = gitlab ]; then   # gitlab (#189): catatan MR lewat forge, idempoten
  forge_notes "$pr" | jq -e --arg l "$line" 'any(.[]; .body == $l)' >/dev/null || forge_pr_comment "$pr" "$line"
  echo "$(msg blocked.note_allow_hint "$cmd")"; exit 0
fi
repo="$(ghx_repo)"
if ! gh api "repos/$repo/issues/$pr/comments" --paginate | jq -e --arg l "$line" 'any(.[]; .body == $l)' >/dev/null; then
  gh api "repos/$repo/issues/$pr/comments" -f "body=$line" >/dev/null
fi
echo "$(msg blocked.note_allow_hint "$cmd")"
