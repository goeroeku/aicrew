#!/usr/bin/env bash
# aicrew merge-pr: satu pintu merge untuk orkestrator (#159 tahap 3). Menggantikan `gh pr merge` mentah.
#   merge-pr.sh <pr> <cabang-tujuan> [--branch issue-N]
# 1. Jalankan gerbang `pr-merge-check.sh <pr> <tujuan> --auto`. Lolos -> `forge_pr_merge <pr> <sha>` (github: `gh pr merge --merge --match-head-commit`; gitlab: merge dipin ke sha, dibaca ulang) lalu `--after` (#189).
# 2. Gerbang menolak -> keluaran gerbang dicetak apa adanya. HANYA di github, dan HANYA bila probe langsung (bukan berkas status atau env) membuktikan GraphQL DAN REST sama-sama habis,
#    dan --branch diberikan, dipakai jalur lokal `local-merge.sh` (L0/L1, tes dijalankan sendiri, fail-closed). Selain itu (dan di gitlab: tanpa probe `gh`) exit 1 seperti biasa.
#    `Quota mode: local` tercatat di cabang tujuan memakai `local-merge.sh` di kedua forge.
set -u
here="$(cd "$(dirname "$0")" && pwd)"
source "$here/lib/msg.sh"; source "$here/ghx.sh"; source "$here/lib/forge.sh"
pr="${1:-}"; dst="${2:-}"; shift 2 2>/dev/null || true; br=""
while [ $# -gt 0 ]; do case "$1" in --branch) br="${2:-}"; shift 2 ;; *) echo "usage: merge-pr.sh <pr> <dst-branch> [--branch issue-N]" >&2; exit 64 ;; esac; done
[[ "$pr" =~ ^[0-9]+$ ]] && [[ "$dst" =~ ^[A-Za-z0-9._][A-Za-z0-9._/-]*$ ]] || { echo "usage: merge-pr.sh <pr> <dst-branch> [--branch issue-N]" >&2; exit 64; }
if ghx_local_committed "$dst"; then   # Quota mode: local TERCATAT di WORKFLOW.md cabang tujuan (bukan env): tanpa GitHub, tanpa gerbang jaringan; hanya jalur lokal (L0/L1 otomatis, sisanya persetujuan pemilik lokal)
  [ -n "$br" ] || { echo "GAGAL: $(msg mergepr.need_branch)"; exit 1; }
  exec bash "$here/local-merge.sh" "$pr" "$dst" "$br"
fi
# forge untuk keputusan merge: Forge: TERCATAT di cabang tujuan (bukan env); konflik dengan remote = tolak; tak terdeteksi = perilaku lama (github)
fk=github; fkout="$(forge_kind_committed "$dst" 2>/dev/null)"; frc=$?
case "$frc" in 0) fk="$fkout" ;; 2) fk=github ;; *) echo "GAGAL: $(forge_kind_committed "$dst" 2>&1 >/dev/null)"; exit 1 ;; esac
export AICREW_FORGE="$fk"   # forge_pr_merge memakai keputusan ini
qf="$(mktemp "${TMPDIR:-/tmp}/aicrew-quota.XXXXXX")"; trap 'rm -f "$qf" "$qf.last"; [ "${_ghx_own:-0}" = 1 ] && rm -f "$GHX_STATE"' EXIT; : > "$qf"
out="$(AICREW_GATE_QUOTA_FILE="$qf" bash "$here/pr-merge-check.sh" "$pr" "$dst" --auto 2>&1)"; rc=$?
printf '%s\n' "$out"
if [ "$rc" = 0 ]; then
  sha="$(grep -E '^ok:' <<<"$out" | grep -Eo '[0-9a-f]{40}' | head -1)"
  [ -n "$sha" ] || { echo "GAGAL: $(msg mergepr.no_sha)"; exit 1; }
  forge_pr_merge "$pr" "$sha" || exit 1
  bash "$here/pr-merge-check.sh" "$pr" "$dst" --after
  exit $?
fi
[ "$fk" = github ] || exit "$rc"   # jalur kuota-habis (_ghx_probe, gh api rate_limit, local-merge.sh) khusus github; di gitlab kegagalan glab = gagal tertutup
# probe langsung: header respons GraphQL dan `gh api rate_limit` (REST core; tidak memakai kuota)
gh_h="$(_ghx_probe)"; g_rem="$(_ghx_hdr "$gh_h" x-ratelimit-remaining)"; g_rst="$(_ghx_hdr "$gh_h" x-ratelimit-reset)"
r_rem="$(gh api rate_limit --jq '.resources.core.remaining' 2>/dev/null)"; r_rst="$(gh api rate_limit --jq '.resources.core.reset' 2>/dev/null)"
# jalur lokal hanya bila: probe langsung (bukan berkas status/env) membuktikan keduanya habis DAN gerbang berhenti karena panggilan gh TERAKHIR-nya gagal oleh batas kuota (bukan owner-hold, CI merah, dst.)
if [ "$g_rem" = 0 ] && [ "$r_rem" = 0 ] && [ "$(cat "$qf" 2>/dev/null)" = limit ]; then
  [ -n "$br" ] || { echo "GAGAL: $(msg mergepr.need_branch)"; exit 1; }
  echo "$(msg mergepr.local_path)"
  export GHX_PERSIST=1
  [[ "$g_rst" =~ ^[0-9]+$ ]] || g_rst=$(( $(date +%s) + 60 )); [[ "$r_rst" =~ ^[0-9]+$ ]] || r_rst=$(( $(date +%s) + 60 ))
  _ghx_state_set graphql "$g_rst"; _ghx_state_set rest "$r_rst"   # supaya komentar jejak dapat diantre (ghx_queue) dan autopilot melihat jenjangnya
  bash "$here/local-merge.sh" "$pr" "$dst" "$br"
  exit $?
fi
exit "$rc"
