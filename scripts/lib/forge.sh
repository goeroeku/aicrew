#!/usr/bin/env bash
# aicrew forge (#189): penentu backend github|gitlab. Di-source; tidak dijalankan. Meniru ghx_local / ghx_local_committed / ghx_require_github (ghx.sh).
#   forge_kind                  -> github|gitlab. `Forge:` di docs/WORKFLOW.md akar checkout utama (atau AICREW_FORGE, hanya untuk tes); bila tak ada, dari host remote origin.
#   forge_kind_committed <cabang> -> sama, tetapi `Forge:` dibaca dari cabang itu (git show), tanpa env: keputusan merge tak boleh bergantung pada env yang bisa diatur agen.
#   Kode keluar forge_kind/forge_kind_committed: 0 ok; 2 forge tak terdeteksi; 3 konflik Forge: vs host remote (keduanya mencetak pesan ke stderr).
#   forge_require_github <skrip>  -> exit 2 bila gitlab atau konflik (gagal tertutup); tak terdeteksi lolos (repo tanpa remote tetap jalan untuk skrip khusus github).
. "$(dirname "${BASH_SOURCE[0]}")/msg.sh"
_forge_norm() { sed -n 's/^[- ]*Forge: *//p' | head -1 | sed -nE 's/^([A-Za-z]+)([[:space:].,;(]|$).*/\1/p' | tr 'A-Z' 'a-z'; }
_forge_decide() {   # <nilai Forge: atau kosong>: cetak github|gitlab; galat -> stderr: return 3 konflik, 2 tak terdeteksi
  local v="$1" url host
  url="$(git remote get-url origin 2>/dev/null)"
  host="$(printf '%s' "$url" | sed -E 's#^[a-z+]+://([^@/]*@)?##; s#^[^@/]*@##; s#[:/].*##' | tr 'A-Z' 'a-z')"
  case "$v" in github|gitlab) ;; *) v="" ;; esac   # nilai tak dikenal = tak diisi (jatuh ke deteksi remote)
  if [ -n "$v" ]; then
    if { [ "$v" = github ] && case "$host" in *gitlab*) true ;; *) false ;; esac; } || { [ "$v" = gitlab ] && [ "$host" = github.com ]; }; then
      msg forge.conflict "$v" "$host" >&2; echo >&2; return 3
    fi
    echo "$v"; return 0
  fi
  if [ "$host" = github.com ]; then echo github; return 0; fi
  if [ -n "$host" ] && glab auth status >/dev/null 2>&1; then echo gitlab; return 0; fi
  msg forge.undetected "$host" >&2; echo >&2; return 2
}
forge_kind() {
  local g root v="${AICREW_FORGE:-}"
  if [ -z "$v" ]; then
    g="$(git rev-parse --git-common-dir 2>/dev/null)" && root="$(cd "$g/.." && pwd)" || root=""
    [ -z "$root" ] || v="$(_forge_norm < "$root/docs/WORKFLOW.md" 2>/dev/null)"
  fi
  _forge_decide "$v"
}
forge_kind_committed() { _forge_decide "$(git show "refs/heads/$1:docs/WORKFLOW.md" 2>/dev/null | _forge_norm)"; }
forge_require_github() {
  local out rc; out="$(forge_kind 2>&1)"; rc=$?
  [ "$rc" = 3 ] && { echo "$out" >&2; exit 2; }
  [ "$out" = gitlab ] || return 0
  echo "$(msg backend.gitlab_unsupported "$1" 2>/dev/null || echo "$1: not available on GitLab")" >&2; exit 2
}
