#!/usr/bin/env bash
# aicrew forge (#189): penentu backend github|gitlab. Di-source; tidak dijalankan. Meniru ghx_local / ghx_local_committed / ghx_require_github (ghx.sh).
#   forge_kind                  -> github|gitlab. `Forge:` di docs/WORKFLOW.md akar checkout utama (atau AICREW_FORGE, hanya untuk tes); bila tak ada, dari host remote origin.
#   forge_kind_committed <cabang> -> sama, tetapi `Forge:` dibaca dari cabang itu (git show), tanpa env: keputusan merge tak boleh bergantung pada env yang bisa diatur agen.
#   Kode keluar forge_kind/forge_kind_committed: 0 ok; 2 forge tak terdeteksi; 3 konflik Forge: vs host remote (keduanya mencetak pesan ke stderr).
#   forge_require_github <skrip>  -> exit 2 bila gitlab atau konflik (gagal tertutup); tak terdeteksi lolos (repo tanpa remote tetap jalan untuk skrip khusus github).
. "$(dirname "${BASH_SOURCE[0]}")/msg.sh"
_forge_norm() { sed -n 's/^[- ]*Forge: *//p' | head -1 | sed -nE 's/^([A-Za-z]+)([[:space:].,;(]|$).*/\1/p' | tr 'A-Z' 'a-z'; }
_forge_decide() {   # <nilai Forge: atau kosong>: cetak github|gitlab; galat -> stderr: return 3 konflik, 2 tak terdeteksi
  local v="$1" url host gh_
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
  # gitlab: host == GITLAB_HOST, atau glab login KHUSUS ke host ini (bukan sekadar login ke host lain: GitHub Enterprise tak boleh terdeteksi gitlab)
  gh_="$(printf '%s' "${GITLAB_HOST:-}" | sed -E 's#^[a-z]+://##; s#/.*##' | tr 'A-Z' 'a-z')"
  if [ -n "$host" ] && { [ "$host" = "$gh_" ] || glab auth status --hostname "$host" >/dev/null 2>&1; }; then echo gitlab; return 0; fi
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
forge_stop_on_conflict() {   # panggil LANGSUNG (bukan di $(...)): konflik Forge:/remote (rc 3) = cetak pesan lalu exit 2; tak terdeteksi tetap lolos (github seperti dulu)
  local rc=0; forge_kind >/dev/null 2>&1 || rc=$?
  [ "$rc" != 3 ] || { forge_kind >/dev/null || true; exit 2; }   # `|| true`: pemanggil boleh memakai set -e
}
forge_require_github() {
  local out rc=0; out="$(forge_kind 2>/dev/null)" || rc=$?   # stdout saja: stderr tak boleh ikut ke nilai yang dibandingkan (gagal terbuka)
  [ "$rc" = 3 ] && { forge_kind >/dev/null; exit 2; }        # konflik: cetak pesannya ke stderr
  [ "$out" = gitlab ] || return 0
  echo "$(msg backend.gitlab_unsupported "$1" 2>/dev/null || echo "$1: not available on GitLab")" >&2; exit 2
}

# --- Bacaan (#189): semua keluaran JSON/teks ke stdout; gagal baca = exit non-nol TANPA keluaran sebagian (hasil ditampung dulu). ---
_forge_lib="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
_fg_arr() { local o; o="$("$@")" || return 1; printf '%s' "$o" | jq -es 'add // [] | if type=="array" then . else error("bukan array") end' 2>/dev/null; }   # paginasi: halaman digabung jadi satu array
_fg_obj() { local o; o="$("$@")" || return 1; printf '%s' "$o" | jq -e 'type=="object"' >/dev/null 2>&1 && printf '%s' "$o"; }
_fg_q() { jq -rn --arg v "$1" '$v|@uri'; }   # nilai query ter-encode
_fg_gl() { local o; o="$(glab api "$@")" || return 1; printf '%s' "$o"; }   # glab api --paginate mencetak tiap halaman berurutan
_fg_gh() { local o; o="$(gh api "$@")" || return 1; printf '%s' "$o"; }
forge_repo() {
  local u
  case "$(forge_kind)" in
    github) [ -z "${GH_REPO:-}" ] || { echo "$GH_REPO"; return 0; }; gh repo view --json nameWithOwner -q .nameWithOwner ;;
    gitlab) u="$(git remote get-url origin 2>/dev/null)" || return 1
      case "$u" in *://*) u="$(sed -E 's#^[a-z+]+://([^@/]*@)?[^/]*/##' <<<"$u")" ;; *) u="$(sed -E 's#^[^:]*:##' <<<"$u")" ;; esac
      u="${u%.git}"; [ -n "$u" ] && echo "$u" ;;
    *) return 1 ;;
  esac
}
forge_pid() { [ "$(forge_kind)" = gitlab ] || return 0; local r; r="$(forge_repo)" && [ -n "$r" ] && jq -rn --arg p "$r" '$p|@uri'; }
forge_pr_view() {   # <n> -> {number,state,headSha,baseRef,headRef,isDraft,body,labels,sameRepo}
  local k r p; k="$(forge_kind)" || return 1
  if [ "$k" = gitlab ]; then
    p="$(forge_pid)" && [ -n "$p" ] || return 1
    _fg_obj _fg_gl "projects/$p/merge_requests/$1" | jq -e '{number:.iid, state:(if .state=="merged" then "MERGED" elif .state=="closed" then "CLOSED" else "OPEN" end),
      headSha:.sha, baseRef:.target_branch, headRef:.source_branch, isDraft:(.draft // false), body:(.description // ""), labels:(.labels // []),
      sameRepo:(.source_project_id != null and .target_project_id != null and .source_project_id == .target_project_id)}'
  else
    r="$(forge_repo)" && [ -n "$r" ] || return 1
    _fg_obj _fg_gh "repos/$r/pulls/$1" | jq -e '{number, state:(if .merged_at then "MERGED" else (.state|ascii_upcase) end), headSha:.head.sha, baseRef:.base.ref, headRef:.head.ref,
      isDraft:(.draft // false), body:(.body // ""), labels:[.labels[]?.name], sameRepo:(.head.repo != null and .head.repo.full_name == .base.repo.full_name)}'
  fi
}
forge_pr_list() {   # --head <ref> --state <open|all> -> [{number,state,headRef}]
  local k r p head="" st=open; while [ $# -gt 0 ]; do [ $# -ge 2 ] || return 64; case "$1" in --head) head="$2" ;; --state) st="$2" ;; esac; shift 2; done
  head="$(_fg_q "$head")" || return 1
  k="$(forge_kind)" || return 1
  if [ "$k" = gitlab ]; then
    p="$(forge_pid)" && [ -n "$p" ] || return 1; [ "$st" = open ] && st=opened
    _fg_arr _fg_gl --paginate "projects/$p/merge_requests?per_page=100&state=$st&source_branch=$head" | jq -e '[.[] | {number:.iid, state:(if .state=="merged" then "MERGED" elif .state=="closed" then "CLOSED" else "OPEN" end), headRef:.source_branch}]'
  else
    r="$(forge_repo)" && [ -n "$r" ] || return 1
    _fg_arr _fg_gh --paginate "repos/$r/pulls?per_page=100&state=$st&head=${r%%/*}:$head" | jq -e '[.[] | {number, state:(if .merged_at then "MERGED" else (.state|ascii_upcase) end), headRef:.head.ref}]'
  fi
}
forge_notes() {   # <n> [issue] -> [{body,author,createdAt,updatedAt,url,trusted}] (issue: catatan isu, bukan PR/MR); gitlab: tepercaya = bukan catatan sistem DAN penulis anggota access_level>=30
  local k r p n m seg=merge_requests pre='!'; k="$(forge_kind)" || return 1
  [ "${2:-}" != issue ] || { seg=issues; pre='#'; }
  if [ "$k" = gitlab ]; then
    p="$(forge_pid)" && [ -n "$p" ] || return 1
    n="$(_fg_arr _fg_gl --paginate "projects/$p/$seg/$1/notes?per_page=100&sort=asc&order_by=created_at")" || return 1
    m="$(_fg_arr _fg_gl --paginate "projects/$p/members/all?per_page=100")" || return 1
    jq -e --argjson m "$m" --arg ref "$pre$1" '($m | map(select(.access_level >= 30 and .state == "active") | .id)) as $ok
      | [.[] | {body:(.body // ""), author:(.author.username // ""), createdAt:.created_at, updatedAt:(.updated_at // .created_at), url:($ref + " note " + (.id|tostring)),
          trusted:((.system == false) and ((.author.id | IN($ok[])) // false))}]' <<<"$n"
  else
    r="$(forge_repo)" && [ -n "$r" ] || return 1
    _fg_arr _fg_gh --paginate "repos/$r/issues/$1/comments?per_page=100" | jq -e '[.[] | {body:(.body // ""), author:(.user.login // ""), createdAt:.created_at, updatedAt:(.updated_at // .created_at), url:(.html_url // ""),
      trusted:((.author_association // "") | IN("OWNER","MEMBER","COLLABORATOR"))}]'
  fi
}
forge_issue_view() {   # <n> -> {number,state,body,labels}
  local k r p; k="$(forge_kind)" || return 1
  if [ "$k" = gitlab ]; then
    p="$(forge_pid)" && [ -n "$p" ] || return 1
    _fg_obj _fg_gl "projects/$p/issues/$1" | jq -e '{number:.iid, state:(if .state=="opened" then "OPEN" else "CLOSED" end), body:(.description // ""), labels:(.labels // [])}'
  else
    r="$(forge_repo)" && [ -n "$r" ] || return 1
    _fg_obj _fg_gh "repos/$r/issues/$1" | jq -e '{number, state:(.state|ascii_upcase), body:(.body // ""), labels:[.labels[]?.name]}'
  fi
}
forge_issue_list() {   # --state open [--label L] -> [{number,labels}]
  local k r p lb=""; while [ $# -gt 0 ]; do [ $# -ge 2 ] || return 64; case "$1" in --label) lb="$2" ;; esac; shift 2; done
  lb="$(_fg_q "$lb")" || return 1
  k="$(forge_kind)" || return 1
  if [ "$k" = gitlab ]; then
    p="$(forge_pid)" && [ -n "$p" ] || return 1
    _fg_arr _fg_gl --paginate "projects/$p/issues?per_page=100&state=opened&labels=$lb" | jq -e '[.[] | {number:.iid, labels:(.labels // [])}]'
  else
    r="$(forge_repo)" && [ -n "$r" ] || return 1
    _fg_arr _fg_gh --paginate "repos/$r/issues?per_page=100&state=open&labels=$lb" | jq -e '[.[] | select(has("pull_request") | not) | {number, labels:[.labels[]?.name]}]'
  fi
}
forge_closing_issues() {   # <pr> -> satu nomor isu per baris; gitlab: closes_issues, bila kosong cadangan kata kunci di deskripsi (target non-default tak terdaftar GitLab)
  local k r p o d; k="$(forge_kind)" || return 1
  if [ "$k" = gitlab ]; then
    p="$(forge_pid)" && [ -n "$p" ] || return 1
    o="$(_fg_arr _fg_gl --paginate "projects/$p/merge_requests/$1/closes_issues?per_page=100")" || return 1
    # isu dari proyek lain (lintas-proyek) tak boleh dipakai nomornya (iid bertabrakan): project_id wajib sama dengan proyek target MR, selain itu gagal tertutup
    d="$(_fg_obj _fg_gl "projects/$p/merge_requests/$1")" || return 1
    jq -e --argjson d "$d" '($d.target_project_id != null) and all(.[]; .project_id == $d.target_project_id)' <<<"$o" >/dev/null 2>&1 || return 1
    o="$(jq -r '.[].iid' <<<"$o")" || return 1
    if [ -z "$o" ]; then d="$(forge_pr_view "$1")" || return 1; d="$(jq -r .body <<<"$d")" || return 1
      o="$(grep -Eio '(^|[^[:alnum:]_])(close[sd]?|fix(e[sd])?|resolve[sd]?):? +#[0-9]+' <<<"$d" | grep -Eo '[0-9]+$' | sort -un || true)"; fi
    [ -z "$o" ] || echo "$o"
  else
    r="$(forge_repo)" && [ -n "$r" ] || return 1
    gh pr view "$1" -R "$r" --json closingIssuesReferences -q '.closingIssuesReferences[].number'
  fi
}
_fg_ci_github() {   # <pr>: check-runs seperti pr-merge-check.sh (dedup per app+nama; run tanpa started_at = terbaru), dipetakan via ci-classify.sh
  local r v crj cv; r="$(forge_repo)" && [ -n "$r" ] || return 1
  v="$(forge_pr_view "$1")" || return 1; v="$(jq -r .headSha <<<"$v")" && [ -n "$v" ] || return 1
  crj="$(_fg_gh --paginate "repos/$r/commits/$v/check-runs?per_page=100")" || return 1   # ditampung dulu: pipa tidak boleh menelan kegagalan baca
  crj="$(jq -s '{check_runs: (map(.check_runs) | add // [] | group_by([.app.id, .name]) | map(max_by(.started_at // "9999-12-31T00:00:00Z")))}' <<<"$crj")" || return 1
  jq -e 'all(.check_runs[]; (.name|type)=="string" and .name != "")' <<<"$crj" >/dev/null 2>&1 || return 1   # check-run tanpa nama tak dapat dideduplikasi: gagal tertutup
  [ "$(jq '.check_runs|length' <<<"$crj")" != 0 ] || { echo none; return 0; }
  cv="$(bash "$_forge_lib/../ci-classify.sh" <<<"$crj" 2>/dev/null | head -1)" || return 1
  case "$cv" in
    pending) echo pending ;;
    infrastructure|code) echo red ;;
    none) if jq -e 'all(.check_runs[]; .conclusion | IN("success","skipped","neutral"))' <<<"$crj" >/dev/null; then
            if jq -e 'any(.check_runs[]; .conclusion=="success")' <<<"$crj" >/dev/null; then echo green; else echo none; fi
          else echo red; fi ;;
    *) return 1 ;;
  esac
}
_fg_ci_gitlab() {   # <mr> [head]: pipeline TERBARU untuk head MR; success = hijau; failed = hijau hanya bila ada job gagal dan semuanya allow_failure; manual/skipped/tanpa pipeline = tak hijau
  local p v pl st id jobs; p="$(forge_pid)" && [ -n "$p" ] || return 1
  v="${2:-}"; [ -n "$v" ] || { v="$(forge_pr_view "$1")" || return 1; v="$(jq -r .headSha <<<"$v")"; }; [ -n "$v" ] && [ "$v" != null ] || return 1   # head dari pemanggil (gerbang) bila ada
  pl="$(_fg_arr _fg_gl --paginate "projects/$p/merge_requests/$1/pipelines?per_page=100")" || return 1
  read -r id st < <(jq -r --arg v "$v" '[.[] | select(.sha == $v)] | max_by(.id) | if . then "\(.id) \(.status)" else "- none" end' <<<"$pl") || return 1
  case "$st" in
    none|skipped) echo none ;;
    success) echo green ;;
    running|pending|created|waiting_for_resource|preparing|scheduled|manual) echo pending ;;
    failed) # job bridge (pipeline anak/lintas proyek) tak muncul di /jobs: ada bridge + pipeline tak `success` = merah (allow_failure di job tak berlaku); bridge tak terbaca = gagal
      jobs="$(_fg_arr _fg_gl --paginate "projects/$p/pipelines/$id/bridges?per_page=100")" || return 1
      [ "$(jq length <<<"$jobs")" = 0 ] || { echo red; return 0; }
      jobs="$(_fg_arr _fg_gl --paginate "projects/$p/pipelines/$id/jobs?per_page=100")" || return 1
      if jq -e '[.[] | select(.status=="failed")] | length > 0 and all(.[]; .allow_failure == true)' <<<"$jobs" >/dev/null; then echo green; else echo red; fi ;;
    *) echo red ;;
  esac
}
forge_ci_status() {   # <pr> [head-sha; dipakai di gitlab] -> green|red|pending|none
  case "$(forge_kind)" in github) _fg_ci_github "$1" ;; gitlab) _fg_ci_gitlab "$@" ;; *) return 1 ;; esac
}
forge_pr_merge() {   # <pr> <sha>: merge commit biasa, hanya bila head == sha; tanpa squash/auto-merge/"when pipeline succeeds". Gagal -> exit 1, tanpa percobaan longgar.
  local k p mr; k="$(forge_kind)" || return 1
  if [ "$k" = gitlab ]; then
    p="$(forge_pid)" && [ -n "$p" ] || return 1
    # selalu lewat API (bukan `glab mr merge`: dapat mengantre auto-merge, bawaan --when-pipeline-succeeds di glab lama, dan memilih repo dari urutan remote-nya sendiri): PUT dengan sha pin, tanpa merge_when_pipeline_succeeds
    glab api -X PUT "projects/$p/merge_requests/$1/merge" -f "sha=$2" -f should_remove_source_branch=false >/dev/null || { msg forge.merge_failed "$1" "$2" >&2; echo >&2; return 1; }
    # rc 0 belum bukti merge: baca ulang, wajib merged dan sha == pin; bila tidak, batalkan antrean auto-merge (kegagalannya diabaikan) lalu gagal
    mr="$(_fg_obj _fg_gl "projects/$p/merge_requests/$1")" && jq -e --arg s "$2" '.state == "merged" and .sha == $s' <<<"$mr" >/dev/null 2>&1 \
      || { glab api -X POST "projects/$p/merge_requests/$1/cancel_merge_when_pipeline_succeeds" >/dev/null 2>&1 || true; msg forge.merge_failed "$1" "$2" >&2; echo >&2; return 1; }
  else gh pr merge "$1" --merge --match-head-commit "$2" >/dev/null || { msg forge.merge_failed "$1" "$2" >&2; echo >&2; return 1; }; fi
}

# --- Bacaan tambahan untuk gerbang di gitlab (#189). Hanya gitlab: gerbang github tetap memakai jalur gh aslinya (tes gerbang lama mengunci perilakunya). Gagal baca = exit non-nol.
_fg_gitlab_only() { [ "$(forge_kind)" = gitlab ]; }
forge_pr_meta() {   # <mr> -> {author,createdAt,mergeCommit}
  local p; _fg_gitlab_only && p="$(forge_pid)" && [ -n "$p" ] || return 1
  _fg_obj _fg_gl "projects/$p/merge_requests/$1" | jq -e '{author:(.author.username // ""), createdAt:(.created_at // ""), mergeCommit:(.merge_commit_sha // "")}'
}
# <mr> [head]: daftar diff LENGKAP. GitLab dapat memotong diff tersimpan: jumlah berkas wajib sama dengan changes_count MR (angka murni, bukan "100+"), daftar tak kosong,
# dan bila <head> diberikan, diff_refs.head_sha MR wajib sama (diff milik head yang sama dengan yang diperiksa gerbang). Selain itu gagal tertutup.
_fg_diffs() {
  local p mr d; p="$(forge_pid)" && [ -n "$p" ] || return 1
  mr="$(_fg_obj _fg_gl "projects/$p/merge_requests/$1")" || return 1
  d="$(_fg_arr _fg_gl --paginate "projects/$p/merge_requests/$1/diffs?per_page=100")" || return 1
  jq -e --argjson d "$d" --arg h "${2:-}" '((.changes_count | tostring) | test("^[0-9]+$")) and ((.changes_count | tonumber) == ($d | length)) and (($d | length) > 0)
    and ($h == "" or (.diff_refs.head_sha // "") == $h)' <<<"$mr" >/dev/null 2>&1 || return 1
  printf '%s' "$d"
}
forge_pr_files() {   # <mr> [head] -> [{filename,previous_filename,status,additions,deletions}] seperti REST pulls/N/files; diff terpotong -> additions/deletions null (tak dianggap murni-tambah)
  local d; _fg_gitlab_only && d="$(_fg_diffs "$1" "${2:-}")" || return 1
  jq -e '[.[] | ((.too_large // false) or (.collapsed // false)) as $cut | {filename:(.new_path // .old_path), previous_filename:(if .renamed_file then .old_path else null end),
    status:(if .new_file then "added" elif .deleted_file then "removed" elif .renamed_file then "renamed" else "modified" end),
    additions:(if $cut then null else ((.diff // "") | split("\n") | map(select(startswith("+"))) | length) end),
    deletions:(if $cut then null else ((.diff // "") | split("\n") | map(select(startswith("-"))) | length) end)}]' <<<"$d"
}
forge_pr_diff() {   # <mr> [head] -> diff terpadu (format git) untuk baseline-scan.sh; ada diff terpotong = gagal (tak dapat dipindai penuh)
  local d; _fg_gitlab_only || return 1; d="$(_fg_diffs "$1" "${2:-}")" || return 1
  jq -e 'all(.[]; ((.too_large // false) or (.collapsed // false)) | not)' <<<"$d" >/dev/null 2>&1 || return 1
  jq -r '.[] | "diff --git a/\(.old_path) b/\(.new_path)\n--- \(if .new_file then "/dev/null" else "a/" + .old_path end)\n+++ \(if .deleted_file then "/dev/null" else "b/" + .new_path end)\n\(.diff // "")"' <<<"$d"
}
forge_behind() {   # <tujuan> <head> -> jumlah commit di <tujuan> yang belum ada di <head>
  local p o; _fg_gitlab_only && p="$(forge_pid)" && [ -n "$p" ] || return 1
  o="$(_fg_obj _fg_gl "projects/$p/repository/compare?from=$(_fg_q "$2")&to=$(_fg_q "$1")")" || return 1
  jq -e '.commits | if type == "array" then length else error("commits bukan larik") end' <<<"$o"
}
forge_merge_base() {   # <tujuan> <head> -> sha merge-base
  local p o; _fg_gitlab_only && p="$(forge_pid)" && [ -n "$p" ] || return 1
  o="$(_fg_obj _fg_gl "projects/$p/repository/merge_base?refs[]=$(_fg_q "$1")&refs[]=$(_fg_q "$2")")" || return 1
  jq -er '.id // empty' <<<"$o"
}
forge_file_raw() {   # <ref> <jalur> [berkas-keluaran]: isi berkas apa adanya; exit 4 = tidak ada (404), 1 = galat lain
  local p ef rc=0; _fg_gitlab_only && p="$(forge_pid)" && [ -n "$p" ] || return 1
  ef="$(mktemp "${TMPDIR:-/tmp}/forge.err.XXXXXX")"
  glab api "projects/$p/repository/files/$(_fg_q "$2")/raw?ref=$(_fg_q "$1")" >"${3:-/dev/stdout}" 2>"$ef" || rc=1
  [ "$rc" = 0 ] || { grep -qE '404|Not Found' "$ef" && rc=4; }
  rm -f "$ef"; return "$rc"
}
# ===== Task 6 (#189): tulis label/komentar, cabang bawaan, snapshot isu/PR untuk autopilot/resume/integrated (blok sendiri agar mudah digabung) =====
_fg_enc() { jq -rn --arg v "$1" '$v|@uri'; }
forge_label_add() {   # <isu> <label>: gitlab membuat label proyek bila belum ada (GET lalu POST), lalu add_labels; github = REST yang sama seperti integrated.sh dulu
  local k r p
  case "$(forge_kind)" in
    gitlab) p="$(forge_pid)" && [ -n "$p" ] || return 1
      _fg_gl "projects/$p/labels/$(_fg_enc "$2")" >/dev/null 2>&1 || glab api -X POST "projects/$p/labels" -f "name=$2" -f "color=#428BCA" >/dev/null 2>&1 || true   # sudah ada/race = tak apa; PUT di bawah penentunya
      glab api -X PUT "projects/$p/issues/$1" -f "add_labels=$2" >/dev/null ;;
    github) r="$(forge_repo)" && [ -n "$r" ] || return 1; gh api -X POST "repos/$r/issues/$1/labels" -f "labels[]=$2" >/dev/null ;;
    *) return 1 ;;
  esac
}
forge_label_remove() {   # <isu> <label>: label yang tak terpasang bukan galat berarti (pemanggil memverifikasi dengan baca ulang)
  local r p
  case "$(forge_kind)" in
    gitlab) p="$(forge_pid)" && [ -n "$p" ] || return 1; glab api -X PUT "projects/$p/issues/$1" -f "remove_labels=$2" >/dev/null ;;
    github) r="$(forge_repo)" && [ -n "$r" ] || return 1; gh api -X DELETE "repos/$r/issues/$1/labels/$(_fg_enc "$2")" >/dev/null ;;
    *) return 1 ;;
  esac
}
forge_issue_comment() {   # <n> <teks>
  local r p
  case "$(forge_kind)" in
    gitlab) p="$(forge_pid)" && [ -n "$p" ] || return 1; glab api -X POST "projects/$p/issues/$1/notes" -f "body=$2" >/dev/null ;;
    github) r="$(forge_repo)" && [ -n "$r" ] || return 1; gh api -X POST "repos/$r/issues/$1/comments" -f "body=$2" >/dev/null ;;
    *) return 1 ;;
  esac
}
forge_default_branch() {
  local r p
  case "$(forge_kind)" in
    gitlab) p="$(forge_pid)" && [ -n "$p" ] || return 1; _fg_obj _fg_gl "projects/$p" | jq -er '.default_branch // empty' ;;
    github) r="$(forge_repo)" && [ -n "$r" ] || return 1; _fg_obj _fg_gh "repos/$r" | jq -er '.default_branch // empty' ;;
    *) return 1 ;;
  esac
}
# Snapshot berbentuk keluaran `gh issue list/pr list --json` (labels = [{name}], state huruf besar) supaya autopilot/resume memakai jq yang sama.
# Hanya gitlab (github tetap lewat ghx_* dengan tingkat kuotanya); github -> exit 1. <open|all>; seluruh halaman dibaca (tanpa batas jumlah).
forge_issues_snapshot() {
  local p st=opened; [ "$(forge_kind)" = gitlab ] || return 1; [ "${1:-open}" = all ] && st=all
  p="$(forge_pid)" && [ -n "$p" ] || return 1
  _fg_arr _fg_gl --paginate "projects/$p/issues?per_page=100&state=$st" | jq -e '[.[] | {number:.iid, state:(if .state=="opened" then "OPEN" else "CLOSED" end), labels:[(.labels // [])[] | {name:.}], body:(.description // ""), title:(.title // "")}]'
}
forge_prs_snapshot() {
  local p st=opened; [ "$(forge_kind)" = gitlab ] || return 1; [ "${1:-open}" = all ] && st=all
  p="$(forge_pid)" && [ -n "$p" ] || return 1
  _fg_arr _fg_gl --paginate "projects/$p/merge_requests?per_page=100&state=$st" | jq -e '[.[] | {number:.iid, state:(if .state=="merged" then "MERGED" elif .state=="closed" then "CLOSED" else "OPEN" end),
    mergedAt:.merged_at, headRefOid:.sha, headRefName:.source_branch, baseRefName:.target_branch, isDraft:(.draft // false), isCrossRepository:(.source_project_id != .target_project_id),
    labels:[(.labels // [])[] | {name:.}], body:(.description // ""), title:(.title // "")}]'
}
# ===== Task 7 (#189): sisa pohon autopilot =====
forge_issue_text() {   # <n> -> {title,body} (untuk codex-prompt.sh; dipisah dari forge_issue_view supaya bentuk lamanya tak berubah)
  local r p
  case "$(forge_kind)" in
    gitlab) p="$(forge_pid)" && [ -n "$p" ] || return 1; _fg_obj _fg_gl "projects/$p/issues/$1" | jq -e '{title:(.title // ""), body:(.description // "")}' ;;
    github) r="$(forge_repo)" && [ -n "$r" ] || return 1; _fg_obj _fg_gh "repos/$r/issues/$1" | jq -e '{title:(.title // ""), body:(.body // "")}' ;;
    *) return 1 ;;
  esac
}
forge_pr_comment() {   # <pr> <teks>: komentar di PR/MR (github: PR memakai API komentar isu)
  local r p
  case "$(forge_kind)" in
    gitlab) p="$(forge_pid)" && [ -n "$p" ] || return 1; glab api -X POST "projects/$p/merge_requests/$1/notes" -f "body=$2" >/dev/null ;;
    github) r="$(forge_repo)" && [ -n "$r" ] || return 1; gh api -X POST "repos/$r/issues/$1/comments" -f "body=$2" >/dev/null ;;
    *) return 1 ;;
  esac
}
