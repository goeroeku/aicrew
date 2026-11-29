#!/usr/bin/env bash
# aicrew owner-actions: ringkasan tindakan yang hanya bisa dilakukan owner, satu baris per item (#57).
#   owner-actions.sh [DIR=.aicrew]  -> menulis DIR/owner-actions.md dan mencetak "<path> (<N> item)". Selalu exit 0; gh gagal = tidak menulis apa pun.
# Item deterministik (tanpa model): issue berlabel needs-principal, dan PR terbuka bukan-draft dari cabang issue-<n> (menunggu merge owner).
# Catatan agen: komentar terbaru berawalan "owner-action: <tindakan> | <perintah> | <alasan>" pada issue/PR itu ikut sebagai catatan (ditulis orchestrator, lihat skill orchestrate).
set -u
here="$(cd "$(dirname "$0")" && pwd)"; source "$here/ghx.sh"; source "$here/lib/ci-infra.sh"; source "$(dirname "$0")/lib/msg.sh"; source "$here/lib/forge.sh"
forge_stop_on_conflict   # konflik Forge:/remote = berhenti (exit 2)
fk="$(forge_kind 2>/dev/null)" || fk=github   # gitlab (#189): isu/MR dan catatan lewat forge; tak terdeteksi = jalur github seperti dulu
d="${1:-.aicrew}"; mkdir -p "$d"; f="$d/owner-actions.md"
command -v jq >/dev/null 2>&1 || { rm -f "$f"; exit 0; }   # tanpa jq tidak bisa menyusun; berkas basi tidak dibiarkan
if ghx_local; then issues="$(ghx_issues open - 200 x)"; elif [ "$fk" = gitlab ]; then issues="$(forge_issues_snapshot open 2>/dev/null)"; else issues="$(gh issue list --state open --limit 200 --json number,title,labels 2>/dev/null)"; fi || { rm -f "$f"; exit 0; }   # gh gagal: jangan tinggalkan berkas basi
if ghx_local; then prs="$(ghx_prs open 100 x)"; elif [ "$fk" = gitlab ]; then prs="$(forge_prs_snapshot open 2>/dev/null)"; else prs="$(gh pr list --state open --limit 100 --json number,title,headRefName,headRefOid,isDraft,isCrossRepository,labels 2>/dev/null)"; fi || { rm -f "$f"; exit 0; }
if ghx_local || [ "$fk" = gitlab ]; then repo=""; else repo="$(ghx_repo 2>/dev/null)" || repo=""; fi
# catatan agen terbaru untuk #n ("" bila tidak ada); ponytail: hanya 100 komentar pertama
note_of() { if [ "$fk" = gitlab ] && ! ghx_local; then forge_notes "$1" issue 2>/dev/null | jq -r '[.[]?|(.body // "")|select(startswith("owner-action:"))]|last // empty|split("\n")[0]|sub("^owner-action: *";"")|.[0:300]' 2>/dev/null; return 0; fi; if ghx_local; then ls_comments "$1" 2>/dev/null | jq -r '[.[]?|(.body // "")|select(startswith("owner-action:"))]|last // empty|split("\n")[0]|sub("^owner-action: *";"")|.[0:300]'; return 0; fi; [ -n "$repo" ] || return 0; gh api "repos/$repo/issues/$1/comments?per_page=100" 2>/dev/null | jq -r '[.[]?|(.body // "")|select(startswith("owner-action:"))]|last // empty|split("\n")[0]|sub("^owner-action: *";"")|.[0:300]' 2>/dev/null; }
lines="$({
  jq -r '.[]?|select((.labels // [])|map(.name)|index("needs-principal"))|"\(.number)\t- '"$(msg owner.needs_principal '\(.number)' '\(.title)' '\(.number)')"'"' <<<"$issues" 2>/dev/null
  jq -r '.[]?|select((.labels // [])|map(.name|ascii_downcase)|index("owner-hold"))|"\(.number)\t- '"$(msg owner.owner_hold '\(.number)' '\(.title)' '\(.number)')"'"' <<<"$issues" 2>/dev/null
  bash "$here/blocked-list.sh" 2>/dev/null | while IFS=$'\t' read -r bn br; do [ -n "$bn" ] && printf '%s\t- %s\n' "${bn#\#}" "$(msg owner.blocked "$bn" "$br" "${bn#\#}")"; done || true
  jq -r --arg rl2 "$(msg owner.reason_l2)" --arg rsec "$(msg owner.reason_security)" --arg rmode "$(msg owner.reason_merge_mode)" '.[]?|select(.isDraft==false and .isCrossRepository==false and (.headRefName|test("^issue-[0-9]+$")))|"\(.number)\t- '"$(msg owner.pr_merge '\(.number)' '\(.headRefName|sub("^issue-";""))' '\(.title)' '\(.number)' '\(.headRefOid)' '\(if ((.labels // [])|map(.name)|index("risk:L2")) then $rl2 elif ((.labels // [])|map(.name)|index("needs-security")) then $rsec else $rmode end)')"'"' <<<"$prs" 2>/dev/null
})"
n=0; out="$(msg owner.header "$(date '+%F %T')")"$'\n'
while IFS=$'\t' read -r num text; do
  [ -n "$num" ] || continue
  n=$((n+1)); out="$out"$'\n'"$text"
  nt="$(note_of "$num")"; [ -z "$nt" ] || out="$out"$'\n'"  - $(msg owner.agent_note "$nt")"
done <<<"$lines"
# CI that cannot start (billing, no runner; #80): one line per such open issue PR; the file is rewritten each run, so never duplicated
if [ -n "$repo" ]; then
  while IFS=$'\t' read -r pn sha; do
    [ -n "$pn" ] || continue
    ln="$(ci_infra_line "$repo" "$sha")" || continue
    n=$((n+1)); out="$out"$'\n'"- $(msg owner.ci_infra "$pn" "$ln")"
  done < <(jq -r '.[]?|select(.isDraft==false and .isCrossRepository==false and (.headRefName|test("^issue-[0-9]+$")))|"\(.number)\t\(.headRefOid)"' <<<"$prs" 2>/dev/null)
fi
[ "$n" -gt 0 ] || out="$out"$'\n'"$(msg owner.none)"
printf '%s\n' "$out" > "$f.tmp" && mv "$f.tmp" "$f"
printf '%s\n' "$(msg owner.summary "$f" "$n")"
