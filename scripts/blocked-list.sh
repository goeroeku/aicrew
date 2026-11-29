#!/usr/bin/env bash
# aicrew blocked-list: open issues labelled `blocked`, one per line "#<n><TAB><reason>" (reason = latest comment starting "blocked:" or "blocked-by-permission:", else "-").
set -u
source "$(dirname "$0")/ghx.sh"; source "$(dirname "$0")/lib/forge.sh"
if ghx_local; then   # mode lokal: isu dan komentar dari store
  for n in $(ls_list open blocked 1000 | jq -r '.[].number'); do
    printf '#%s\t%s\n' "$n" "$(ls_comments "$n" | jq -r '[.[]|(.body // "")|select(startswith("blocked:") or startswith("blocked-by-permission:"))]|last // "blocked: -"|split("\n")[0]|sub("^blocked: *";"")|.[0:300]')"
  done; exit 0
fi
forge_stop_on_conflict
if [ "$(forge_kind 2>/dev/null)" = gitlab ]; then   # gitlab (#189): isu berlabel blocked + catatan terakhir lewat forge; gagal baca = exit 1 (bukan daftar kosong)
  nums="$(forge_issue_list --state open --label blocked | jq -r '.[].number')" || exit 1
  for n in $nums; do
    nt="$(forge_notes "$n" issue)" || exit 1
    printf '#%s\t%s\n' "$n" "$(jq -r '[.[]|(.body // "")|select(startswith("blocked:") or startswith("blocked-by-permission:"))]|last // "blocked: -"|split("\n")[0]|sub("^blocked: *";"")|.[0:300]' <<<"$nt")"
  done; exit 0
fi
gh issue list --state open --limit 200 --json number,labels,comments | jq -r '.[]?|select((.labels // [])|map(.name)|index("blocked"))|"#\(.number)\t\([(.comments // [])[]|(.body // "")|select(startswith("blocked:") or startswith("blocked-by-permission:"))]|last // "blocked: -"|split("\n")[0]|sub("^blocked: *";"")|.[0:300])"'
