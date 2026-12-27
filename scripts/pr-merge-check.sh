#!/usr/bin/env bash
# aicrew pr-merge-check: cegah merge PR bertumpuk tersasar (GitHub lewat gh; GitLab lewat lib/forge.sh, #189).
#   pr-merge-check.sh <pr> <cabang-tujuan>          sebelum merge: exit 1 bila basis PR != tujuan, atau PR/issue yang ditutupnya
#                                                   berlabel needs-security/needs-perf tanpa laporan lulus untuk head PR (waiver owner bercakupan perf atau rahasia)
#                                                   PR yang menyentuh package-lock.json/go.mod/requirements*.txt juga diperiksa CVE-nya (paket baru/berubah; waiver owner (cve))
#   pr-merge-check.sh <pr> <cabang-tujuan> --auto   seperti mode pertama, dan menolak PR/issue berlabel risk:L2 (auto-merge tidak boleh)
#   pr-merge-check.sh <pr> <cabang-tujuan> --after  setelah merge: exit 1 bila commit merge tak ada di origin/<tujuan>
set -u
GHX_STATE=/dev/null  # gerbang tidak memakai mode cadangan: tanpa berkas status
unset GHX_PERSIST  # dan tidak memakai status kuota bertahan milik autopilot (#159): keputusan gerbang tidak boleh bergantung pada berkas yang bisa diubah agen
source "$(dirname "$0")/lib/grants.sh"  # izin sementara terstruktur (#61)
source "$(dirname "$0")/ghx.sh"  # ghx_repo, ghx_gql, ghx_explain_limit; semua bacaan gerbang lewat REST, kecuali closingIssuesReferences (#113)
source "$(dirname "$0")/lib/msg.sh"
source "$(dirname "$0")/lib/forge.sh"  # backend github|gitlab (#189): di gitlab semua bacaan data lewat forge_*, aturan gerbang di bawah satu-satunya
# gh >= 2.10x mencetak blok "hint: ... gh event listen" di stderr pada `gh api .../pulls/N`; buang blok itu supaya vonis gerbang tidak tenggelam (#161). Galat lain tetap utuh.
gh() { local ef rc=0; ef="$(mktemp "${TMPDIR:-/tmp}/pmc.err.XXXXXX")"; command gh "$@" 2>"$ef" || rc=$?
  # merge-pr.sh (#159 tahap 3): catat apakah panggilan gh TERAKHIR gagal karena batas kuota; fail() memakainya. Tanpa AICREW_GATE_QUOTA_FILE tidak ada efek.
  if [ -n "${AICREW_GATE_QUOTA_FILE:-}" ]; then if [ "$rc" != 0 ] && grep -qiE 'rate limit|RATE_LIMIT|graphql_rate_limit|unknown owner type' "$ef"; then echo limit > "$AICREW_GATE_QUOTA_FILE.last"; else echo ok > "$AICREW_GATE_QUOTA_FILE.last"; fi; fi
  awk '/^hint: if you need to wait for this pull request/{skip=1;next} skip&&/^[ \t]/{next} {skip=0;print}' "$ef" >&2; rm -f "$ef"; return "$rc"; }
export -f gh   # skrip bash anak (workflow.sh, baseline-scan, cve-check) memanggil gh juga; fungsi yang diekspor ikut menyaring hint-nya
pr="${1:?pr}"; dst="${2:?cabang-tujuan}"
fail() { if [ -n "${AICREW_GATE_QUOTA_FILE:-}" ] && [ "$(cat "$AICREW_GATE_QUOTA_FILE.last" 2>/dev/null)" = limit ]; then echo limit > "$AICREW_GATE_QUOTA_FILE"; fi; echo "GAGAL: $*"; if [ "${fk:-github}" = github ]; then ghx_explain_limit; ghx_explain_rest_limit; fi; exit 1; }  # fail-closed; bila penyebabnya batas GraphQL, jelaskan dan beri jam reset
# forge keputusan merge dibaca dari WORKFLOW.md TERCATAT di cabang tujuan (bukan env/berkas kerja yang bisa diubah agen); konflik Forge: vs remote = tolak.
# Tak terdeteksi = perilaku lama (gerbang dulu khusus github): bila ternyata bukan github, bacaan gh gagal dan gerbang menolak.
fk=github; fkout="$(forge_kind_committed "$dst" 2>/dev/null)"; frc=$?   # stdout saja untuk nilai; stderr (pesan konflik) hanya dicetak saat gagal
case "$frc" in 0) fk="$fkout" ;; 2) fk=github ;; *) fail "$(forge_kind_committed "$dst" 2>&1 >/dev/null)" ;; esac
export AICREW_FORGE="$fk"   # forge_* di bawah memakai nilai yang sama dengan keputusan ini (bukan env yang diwariskan)
# bacaan yang berbeda per forge; github mempertahankan panggilan gh persis seperti sebelumnya (tes gerbang lama mengunci perilakunya)
issue_labels() { if [ "$fk" = github ]; then gh api "repos/$cr/issues/$1" --jq '.labels[]?.name'; else local v; v="$(forge_issue_view "$1")" && jq -r '.labels[]?' <<<"$v"; fi; }
issue_body() { if [ "$fk" = github ]; then gh api "repos/$cr/issues/$1" --jq '.body // ""'; else local v; v="$(forge_issue_view "$1")" && jq -r '.body // ""' <<<"$v"; fi; }
dflt_branch() { if [ "$fk" = github ]; then gh api "repos/$acr" 2>/dev/null | jq -r '.default_branch // empty' 2>/dev/null; else forge_default_branch 2>/dev/null; fi; }
wf_dst() { if [ "$fk" = github ]; then gh api -H 'Accept: application/vnd.github.raw' "repos/$acr/contents/docs/WORKFLOW.md?ref=refs/heads/$dst" 2>/dev/null; else forge_file_raw "refs/heads/$dst" docs/WORKFLOW.md 2>/dev/null; fi; }
if [ "$fk" = github ]; then
cr="$(ghx_repo)" && [ -n "$cr" ] || fail "$(msg gate.repo_unknown)"
prj="$(gh api "repos/$cr/pulls/$pr")" && jq -e 'type=="object"' <<<"$prj" >/dev/null 2>&1 || fail "$(msg gate.pr_unreadable "$pr")"
else
  # gitlab: bentuk objek sama dengan REST pulls/N (base/head/labels/user/...), supaya aturan di bawah tak berubah
  cr="$(forge_repo)" && [ -n "$cr" ] || fail "$(msg gate.repo_unknown)"
  prv="$(forge_pr_view "$pr")" && prm="$(forge_pr_meta "$pr")" || fail "$(msg gate.pr_unreadable "$pr")"
  [ "${3:-}" = "--after" ] || [ "$(jq -r .sameRepo <<<"$prv")" = true ] || fail "$(msg gate.fork_mr "$pr")"   # MR dari fork: pipeline/komentar bukan milik proyek ini
  prj="$(jq -n --argjson v "$prv" --argjson m "$prm" '{base:{ref:$v.baseRef}, head:{sha:$v.headSha, ref:$v.headRef}, body:$v.body, labels:[$v.labels[] | {name:.}],
    user:{login:$m.author}, created_at:$m.createdAt, state:($v.state|ascii_downcase), merged_at:(if $v.state=="MERGED" then $m.createdAt else null end),
    merge_commit_sha:(if $m.mergeCommit == "" then null else $m.mergeCommit end)}')" && jq -e 'type=="object"' <<<"$prj" >/dev/null 2>&1 || fail "$(msg gate.pr_unreadable "$pr")"
fi
if [ "${3:-}" = "--after" ]; then
  read -r st oid < <(jq -r '(if .merged_at then "MERGED" else (.state|ascii_upcase) end) as $s | [$s, (.merge_commit_sha // "-")] | @tsv' <<<"$prj")
  [ "$st" = MERGED ] || { echo "GAGAL: $(msg gate.not_merged "$pr" "$st")"; exit 1; }
  git fetch -q origin "$dst" && git merge-base --is-ancestor "$oid" "origin/$dst" \
    && echo "ok: $(msg gate.merged_in_dst "$pr" "$oid" "$dst")" || { echo "GAGAL: $(msg gate.merged_not_in_dst "$pr" "$oid" "$dst")"; exit 1; }
else
  base="$(jq -r '.base.ref // empty' <<<"$prj")"
  echo "$(msg gate.pr_base "$pr" "$base")"
  body="$(jq -r '.body // ""' <<<"$prj")"
  grep -Eiq '(close[sd]?|fix(e[sd])?|resolve[sd]?) +#[0-9]+ *(,|&|and|dan) *#?[0-9]' <<<"$body" \
    && echo "PERINGATAN: $(msg gate.multi_close_kw)"
  [ "$base" = "$dst" ] || fail "$(msg gate.base_mismatch "$base" "$dst" "$pr" "$dst")"

  # gerbang label: needs-security / needs-perf (label PR + semua issue pada baris berkata-kunci) wajib punya laporan lulus untuk head PR
  head="$(jq -r '.head.sha // empty' <<<"$prj")"; [ -n "$head" ] || fail "$(msg gate.head_unreadable "$pr")"
  labels="$(jq -r '.labels[]?.name' <<<"$prj")" || fail "$(msg gate.pr_labels_unreadable "$pr")"
  # closingIssuesReferences hanya ada di GraphQL (#113). Bila batas GraphQL habis (rc 75): kata kunci di badan PR (sudah diurai di bawah) + timeline REST;
  # event `connected` (tautan sidebar) tak memuat nomor issue lewat REST, jadi ada tautan sidebar = gagal tertutup, tanpa tautan = lanjut dengan peringatan
  if [ "$fk" = github ]; then
  closing="$(ghx_gql gh pr view "$pr" -R "$cr" --json closingIssuesReferences -q '.closingIssuesReferences[].number')"; crc=$?
  if [ "$crc" = 75 ]; then
    closing=""; tl="$(gh api "repos/$cr/issues/$pr/timeline" --paginate --jq '.[] | select(.event=="connected" or .event=="disconnected") | .event')" || fail "$(msg gate.timeline_unreadable "$pr")"
    [ "$(grep -cx connected <<<"$tl" || true)" -le "$(grep -cx disconnected <<<"$tl" || true)" ] || fail "$(msg gate.sidebar_link_gql_exhausted "$pr")"
    # cadangan harus lebih ketat dari closingIssuesReferences: referensi lintas repo atau URL issue di samping kata kunci tak dapat diperiksa (gagal tertutup),
    # dan SEMUA #N di badan PR diperiksa labelnya (kata kunci + tab/baris baru/bentuk lain tidak lolos)
    grep -Eiq '(close[sd]?|fix(e[sd])?|resolve[sd]?)[:[:space:]]+(https?://[^[:space:]]*/issues/[0-9]+|[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+#[0-9]+)' <<<"$body" \
      && fail "$(msg gate.cross_ref_gql_exhausted "$pr")"
    closing="$(grep -Eo '#[0-9]+' <<<"$body" | tr -d '#' || true)"
    echo "PERINGATAN: $(msg gate.gql_exhausted_body_fallback)"
  elif [ "$crc" != 0 ]; then fail "$(msg gate.closing_refs_unreadable "$pr")"; fi
  else
    # gitlab: closes_issues, cadangan kata kunci di deskripsi (forge_closing_issues); tak ada isu penutup = tolak (gagal tertutup, spec #189)
    closing="$(forge_closing_issues "$pr")" || fail "$(msg gate.closing_refs_unreadable "$pr")"
    [ -n "$closing" ] || fail "$(msg gate.no_closing_issue "$pr")"
  fi
  # issue yang diperiksa = daftar resmi GitHub (URL, owner/repo#n, sidebar Development) ∪ semua #n pada baris berkata-kunci
  linked=""
  owner_only=""
  for n in $( { grep -Ei '(close[sd]?|fix(e[sd])?|resolve[sd]?):? +#[0-9]' <<<"$body" | grep -Eo '#[0-9]+' | tr -d '#'; echo "$closing"; } | sort -un); do
    linked="$linked $n"
    l="$(issue_labels "$n")" || fail "$(msg gate.issue_labels_unreadable "$n")"
    labels="$labels"$'\n'"$l"
    ib="$(issue_body "$n")" || fail "$(msg gate.issue_body_unreadable "$n")"
    grep -Eiq '^[[:space:]>]*([-*+]|[0-9]+[.)])[[:space:]]+\[ \].*owner[[:space:]_-]+only' <<<"$ib" && owner_only="$owner_only $n"
  done
  if [ -n "$owner_only" ]; then
    if [ "${3:-}" = "--auto" ]; then
      fail "$(msg gate.owner_only_auto "$owner_only")"
    else
      echo "PERINGATAN: $(msg gate.owner_only_warn "$owner_only")"
    fi
  fi
  if [ "${3:-}" = "--auto" ]; then
    # A canonical issue branch is held even when the PR has no closing reference.
    head_ref="$(jq -r '.head.ref // ""' <<<"$prj")" || fail "$(msg gate.pr_branch_unreadable)"
    if [[ "$head_ref" =~ ^issue-([0-9]+)$ ]]; then
      branch_issue="${BASH_REMATCH[1]}"
      branch_labels="$(issue_labels "$branch_issue")" || fail "$(msg gate.hold_branch_labels_unreadable "$branch_issue")"
      grep -qix owner-hold <<<"$branch_labels" && fail "$(msg gate.hold_branch_issue "$branch_issue")"
    fi
    grep -qix owner-hold <<<"$labels" && fail "$(msg gate.hold_pr)"
    [[ "$dst" =~ ^[A-Za-z0-9._/-]+$ ]] || fail "$(msg gate.invalid_dst_branch "$dst")"
    acr="$cr"
    # PR yang menyentuh docs/WORKFLOW.md (termasuk rename) tidak di-merge otomatis: izin sementara hanya dimasukkan owner (#61)
    pg=1
    nondoc=0
    files='[]'
    while :; do
      if [ "$fk" = github ]; then pj="$(gh api "repos/$acr/pulls/$pr/files?per_page=100&page=$pg")" || fail "$(msg gate.pr_files_unreadable "$pr")"
      else pj="$(forge_pr_files "$pr" "$head")" || fail "$(msg gate.pr_files_unreadable "$pr")"; fi   # gitlab: semua halaman sekaligus (forge_pr_files)
      jq -e 'type=="array"' <<<"$pj" >/dev/null 2>&1 || fail "$(msg gate.pr_files_unparseable "$pr")"
      files="$(printf '%s\n%s\n' "$files" "$pj" | jq -cs '.[0] + (.[1] | map({filename,previous_filename,status,additions,deletions}))')" || fail "$(msg gate.pr_files_accumulate)"
      jq -e 'any(.[]; (.filename|ascii_downcase)=="docs/workflow.md" or ((.previous_filename // "")|ascii_downcase)=="docs/workflow.md")' <<<"$pj" >/dev/null 2>&1 && fail "$(msg gate.touches_workflow)"
      # dokumentasi saja = semua berkas (dan nama lamanya) di docs/ atau README/CHANGELOG/PRIVACY berekstensi md/txt/rst, atau LICENSE; selain itu butuh vonis QA (#86). Daftar kosong = tidak ada yang diubah.
      # Gagal tertutup: jq error (mis. nama berkas null) dianggap bukan dokumentasi.
      jq -e 'any(.[]; ([.filename, (.previous_filename // empty)] | map(ascii_downcase) | any(.[]; (test("^docs/") or test("^(readme|changelog|privacy)\\.(md|txt|rst)$") or test("^license(\\.(md|txt))?$")) | not)))' <<<"$pj" >/dev/null 2>&1; [ $? = 1 ] || nondoc=1
      [ "$fk" = github ] || break
      [ "$(jq length <<<"$pj")" -ge 100 ] || break
      pg=$((pg+1)); [ "$pg" -le 30 ] || fail "$(msg gate.too_many_files)"
    done
    if grep -qix "risk:L2" <<<"$labels"; then
      # izin dibaca HANYA dari cabang tujuan (refs/heads/, bukan tag) lewat REST, gagal tertutup; waktu dari jam sistem
      dflt="$(dflt_branch)"
      [ -n "$dflt" ] || fail "$(msg gate.l2_default_branch_unreadable)"
      wfg="$(wf_dst)" || fail "$(msg gate.l2_workflow_unreadable "$dst")"
      gl="$(grant_allows L2 "$dst" "$wfg" "$(date -u +%s)" "main master $dflt")" || fail "$(msg gate.l2_no_grant "$dst")"
      echo "$(msg gate.temp_grant "${gl#- Grant: }")"
    fi
    # hasil merge terhadap target terkini (#109): PR non-dokumentasi harus tidak tertinggal dari $dst dan punya CI hijau untuk head ini.
    # PR dokumentasi saja dikecualikan (tak ada kode yang bisa berbenturan; vonis terikat head tak perlu dihapus). Gagal tertutup; fork -> compare/check-runs gagal -> ditolak.
    if [ "${nondoc:-0}" = 1 ]; then
      if [ "$fk" != github ]; then
        # gitlab: tertinggal = commit di tujuan yang belum ada di head; CI = pipeline terbaru untuk head (forge_ci_status). Tanpa klasifikasi infrastruktur:
        # pipeline gagal = gagal (izin ci-local dari check-run GitHub tak berlaku); tanpa pipeline/skipped/manual = tidak hijau. Probe kuota, actions/runs dan workflows-count khusus GitHub.
        behind="$(forge_behind "$dst" "$head")" || fail "$(msg gate.compare_failed "$dst")"
        [[ "$behind" =~ ^[0-9]+$ ]] || fail "$(msg gate.behind_by_unreadable "$dst" "$head")"
        [ "$behind" = 0 ] || fail "$(msg gate.pr_behind "$behind" "$dst" "$dst")"
        cis="$(forge_ci_status "$pr" "$head")" || fail "$(msg gate.ci_status_unreadable "$head")"
        case "$cis" in
          green) ;;
          pending) fail "$(msg gate.ci_pending "$head")" ;;
          red) fail "$(msg gate.ci_failed "$head")" ;;
          none) fail "$(msg gate.ci_none "$head")" ;;
          *) fail "$(msg gate.ci_status_unreadable "$head")" ;;
        esac
        ci_infra=""
      else
      behind="$(gh api "repos/$acr/compare/$dst...$head" --jq '.behind_by')" || fail "$(msg gate.compare_failed "$dst")"
      [[ "$behind" =~ ^[0-9]+$ ]] || fail "$(msg gate.behind_by_unreadable "$dst" "$head")"
      [ "$behind" = 0 ] || fail "$(msg gate.pr_behind "$behind" "$dst" "$dst")"
      crj="$(set -o pipefail; gh api "repos/$acr/commits/$head/check-runs?per_page=100" --paginate --jq '.check_runs[]' | jq -s '{check_runs: (group_by([.app.id, .name]) | map(max_by(.started_at // "9999-12-31T00:00:00Z")))}')" || fail "$(msg gate.check_runs_unreadable "$head")"
      # check-run tanpa nama tak dapat dideduplikasi dengan aman; run tanpa started_at (antre) dihitung terbaru; nama sama dari aplikasi berbeda tidak saling menutupi
      jq -e 'all(.check_runs[]; (.name|type)=="string" and .name != "")' <<<"$crj" >/dev/null 2>&1 || fail "$(msg gate.unnamed_check_run "$head")"
      # workflow run untuk head yang belum selesai (mis. workflow lambat yang check-run-nya belum terdaftar) = CI belum selesai
      runs_open="$(gh api "repos/$acr/actions/runs?head_sha=$head&per_page=100" --jq '[.workflow_runs[]|select(.status!="completed")]|length')" || fail "$(msg gate.workflow_runs_unreadable "$head")"
      [[ "$runs_open" =~ ^[0-9]+$ ]] || fail "$(msg gate.open_runs_count_unreadable "$head")"
      [ "$runs_open" = 0 ] || fail "$(msg gate.ci_runs_in_progress "$head" "$runs_open")"
      ci_infra=""
      if [ "$(jq '.check_runs|length' <<<"$crj" 2>/dev/null || echo x)" = 0 ]; then
        wfn="$(gh api "repos/$acr/actions/workflows" --jq '.total_count')" || fail "$(msg gate.workflows_unreadable)"
        [[ "$wfn" =~ ^[0-9]+$ ]] || fail "$(msg gate.workflows_total_unreadable)"
        [ "$wfn" = 0 ] || fail "$(msg gate.ci_not_started "$head" "$wfn")"
      else
        cv="$(printf '%s' "$crj" | bash "$(dirname "$0")/ci-classify.sh" 2>/dev/null)" || fail "$(msg gate.ci_classify_failed "$head")"
        case "$(head -1 <<<"$cv")" in
          none) jq -e 'all(.check_runs[]; .conclusion | IN("success","skipped","neutral"))' <<<"$crj" >/dev/null 2>&1 || fail "$(msg gate.ci_non_green_conclusion "$head")"
                jq -e 'any(.check_runs[]; .conclusion=="success")' <<<"$crj" >/dev/null 2>&1 || fail "$(msg gate.ci_no_successful_check "$head")" ;;
          pending) fail "$(msg gate.ci_pending "$head")" ;;
          infrastructure) ci_infra="$(msg gate.ci_infra_prefix "$(sed -n 2p <<<"$cv")")"   # diputuskan setelah verdict_ok terdefinisi (#83)
            # ci-local hanya bila SEMUA check selesai dan tiap yang gagal dari GitHub Actions: check lain yang belum selesai, action_required, stale, cancelled, atau gagal dari app lain tidak boleh ikut tergantikan
            jq -e 'all(.check_runs[]; .status == "completed" and ((.conclusion | IN("success","skipped","neutral")) or ((.conclusion | IN("failure","timed_out","startup_failure")) and .app.slug == "github-actions")))' <<<"$crj" >/dev/null 2>&1 ||
              fail "$(msg gate.ci_infra_mixed_checks "$ci_infra")" ;;
          code) fail "$(msg gate.ci_failed "$head")" ;;
          *) fail "$(msg gate.ci_classify_unknown "$head")" ;;
        esac
      fi
      fi
    fi
  else
    # merge manual (owner): hanya informasi, tidak pernah memblokir (#109)
    if [ "$fk" = github ]; then bh="$(gh api "repos/$cr/compare/$dst...$head" --jq '.behind_by' 2>/dev/null || true)"; else bh="$(forge_behind "$dst" "$head" 2>/dev/null || true)"; fi
    [[ "$bh" =~ ^[0-9]+$ ]] && [ "$bh" -gt 0 ] && echo "PERINGATAN: $(msg gate.pr_behind_warn "$bh" "$dst" "$dst")"
  fi
  # komentar dinormalkan ke {body, created_at, updated_at, login, url, trusted}: trusted = penulis sah (github: OWNER/MEMBER/COLLABORATOR; gitlab: anggota Developer+ dan bukan catatan sistem, lihat forge_notes) (#99)
  if [ "$fk" = github ]; then
  comments="$(set -o pipefail; gh api "repos/$cr/issues/$pr/comments" --paginate --jq '.[] | {body: (.body // ""), authorAssociation: .author_association, created_at: .created_at, updated_at: (.updated_at // .created_at), login: (.user.login // ""), url: (.html_url // "")}' | jq -s '{comments: map(. + {trusted: ((.authorAssociation // "") | IN("OWNER","MEMBER","COLLABORATOR"))})}')" || fail "$(msg gate.pr_comments_unreadable "$pr")"
  else
  comments="$(set -o pipefail; forge_notes "$pr" | jq '{comments: map({body, created_at: .createdAt, updated_at: .updatedAt, login: .author, url, trusted})}')" || fail "$(msg gate.pr_comments_unreadable "$pr")"
  fi
  # Approvals cover paths on this PR only; commit text is informational.
  if [ "${3:-}" = "--auto" ] && [ "${nondoc:-0}" = 1 ]; then
    uncovered="$(printf '%s\n%s\n' "$comments" "$files" | jq -rs '
      .[0] as $comments | .[1] as $files | $comments |
      [ .comments[]
        | select(.trusted == true)
        | select(.created_at != null and .updated_at == .created_at)
        | select(.body | test("^\\s*(laporan[ :]|owner-action:|decision applied:|blocked-by-permission:)"; "i") | not)
        | .body | split("\n")[]
        | capture("^owner approval \\(scope: test-change\\s+(?<paths>.*?)\\): .+?(?: \\(commit: [^\\r\\n]*\\))?\\s*$"; "i")
        | .paths | split(",")[] | gsub("^\\s+|\\s+$"; "") | select(length > 0)
      ] as $approved
      | $files[]
      | select(.status != "added" and ((.status == "modified" and (.additions|type) == "number" and .additions > 0 and (.deletions|type) == "number" and .deletions == 0 and ((.previous_filename // "") == "")) | not))
      | select([.filename, (.previous_filename // "")] | any(.[];
          test("(^|/)(tests?|__tests__|spec|testdata|__snapshots__|e2e)/|(^|/)test_[^/]*$|(^|/)tests\\.py$|(_test|\\.test|\\.spec|_spec)\\.[a-z0-9]+$|Test\\.java$"; "i")))
      | . as $file
      | select($approved | any(.[]; . as $approval
          | [$file.filename, ($file.previous_filename // empty)]
          | any(.[]; . == $approval or (($approval | endswith("/")) and startswith($approval)))) | not)
      | .filename + (if .previous_filename then " (previous: " + .previous_filename + ")" else "" end)')" || fail "$(msg gate.test_approval_eval_failed)"
    [ -z "$uncovered" ] || fail "$(msg gate.test_approval_required "$uncovered")"
  fi
  # hanya komentar tepercaya (.trusted: github OWNER/MEMBER/COLLABORATOR, gitlab Developer+) yang dihitung sebagai vonis atau waiver (#99); tanpa penulis sah = tak tepercaya
  trusted_cmts='.comments[] | select(.trusted == true)'
  sha_ok() { [ "${#1}" -ge 7 ] && case "$head" in "$1"*) return 0 ;; esac; return 1; }
  # verdict_ok <awalan> <wajib-angka-dan-tuning:0|1>: vonis TERAKHIR untuk head menang. lulus = satu komentar memuat vonis lulus (tanpa gagal),
  # Commit = head, dan (perf) Angka berdigit + Tuning; gagal, atau lulus tak lengkap, membuat hasil gagal sampai ada lulus lengkap berikutnya
  verdict_ok() {
    res=1
    while IFS= read -r cj; do
      b="$(jq -r .body <<<"$cj")"
      # label, vonis, dan "Commit" tak peka huruf; Commit boleh di baris sendiri atau di baris vonis yang sama (#86)
      grep -Eiq "^$1 (lulus|gagal)([^[:alnum:]_]|$)" <<<"$b" || continue
      cs="$(sed -nE 's/^[Cc][Oo][Mm][Mm][Ii][Tt]: *([0-9a-fA-F]+).*/\1/p' <<<"$b" | head -1)"
      [ -n "$cs" ] || cs="$(grep -Ei "^$1 (lulus|gagal)([^[:alnum:]_]|$)" <<<"$b" | head -1 | sed -nE 's/.*[Cc][Oo][Mm][Mm][Ii][Tt]: *([0-9a-fA-F]+).*/\1/p')"
      sha_ok "$(tr 'A-F' 'a-f' <<<"$cs")" || continue
      if grep -Eiq "^$1 gagal([^[:alnum:]_]|$)" <<<"$b"; then res=1; continue; fi
      if [ "$2" != 0 ] && ! { grep -Eq '^Angka sebelum/sesudah:.*[0-9]' <<<"$b" && grep -Eq '^Tuning: *[^ ]' <<<"$b"; }; then res=1; continue; fi
      res=0
    done < <(jq -c "$trusted_cmts" <<<"$comments")
    return $res
  }
  # waiver_ok <perf|rahasia>: komentar owner `Pengecualian disetujui owner (<cakupan>): <alasan> (Commit: <sha>)` untuk head PR; satu waiver hanya berlaku untuk cakupannya
  waiver_ok() {
    while IFS= read -r cj; do
      sha_ok "$(jq -r .body <<<"$cj" | sed -nE "s/^Pengecualian disetujui owner \($1\): .*[^ ].* \(Commit: *([0-9a-f]*)\).*/\1/p" | head -1)" && return 0
    done < <(jq -c "$trusted_cmts" <<<"$comments")
    return 1
  }
  # CI tak dapat mulai (infrastruktur): hanya izin ci-local sah di WORKFLOW.md cabang tujuan DAN vonis 'Laporan ci-lokal: lulus' untuk head yang menggantikan CI (#83).
  # Kegagalan kode, CI belum selesai, atau campuran tidak pernah digantikan (sudah ditolak di atas).
  if [ -n "${ci_infra:-}" ]; then
    dflt2="$(dflt_branch)"
    [ -n "$dflt2" ] || fail "$(msg gate.ci_infra_default_branch_unreadable "$ci_infra")"
    wfc="$(wf_dst)" || fail "$(msg gate.ci_infra_workflow_unreadable "$ci_infra" "$dst")"
    cg="$(grant_allows ci-local "$dst" "$wfc" "$(date -u +%s)" "main master $dflt2")" && verdict_ok "Laporan ci-lokal:" 0 ||
      fail "$(msg gate.ci_infra_no_replacement "$ci_infra" "$dst" "$dst")"
    echo "PERINGATAN: $(msg gate.ci_replaced_by_local "$head" "${cg#- Grant: }")"
  fi
  if grep -qix needs-security <<<"$labels" && ! verdict_ok "Laporan security:" 0; then
    fail "$(msg gate.needs_security)"
  fi
  if grep -qix needs-perf <<<"$labels" && ! verdict_ok "Laporan perf:" 1 && ! waiver_ok perf; then
    fail "$(msg gate.needs_perf)"
  fi
  # vonis QA untuk head dituntut oleh --auto pada PR yang bukan dokumentasi saja (#86); merge manual oleh owner tidak berubah
  if [ "${3:-}" = "--auto" ] && [ "${nondoc:-0}" = 1 ] && ! verdict_ok "Laporan qa:" 0; then
    fail "$(msg gate.needs_qa)"
  fi
  # keputusan owner setelah vonis terakhir untuk head (#110), hanya --auto: komentar tepercaya (OWNER/MEMBER/COLLABORATOR) pada PR atau issue terkait yang lebih baru
  # daripada vonis terakhir untuk head (tanpa vonis: waktu PR dibuat) memblokir sampai penulis PR menulis 'Decision applied: ...' yang lebih baru. Vonis, waiver, ack, dan catatan owner-action mesin tidak dihitung;
  # catatan berhenti orchestrator (terblokir:, blocked-by-permission:) dihitung. Merge manual oleh owner tidak diblokir.
  if [ "${3:-}" = "--auto" ]; then
    allc="$(jq -c '.comments' <<<"$comments")"
    for n in $linked; do
      if [ "$fk" = github ]; then
      ic="$(set -o pipefail; gh api "repos/$cr/issues/$n/comments" --paginate --jq '.[] | {body: (.body // ""), authorAssociation: .author_association, created_at: .created_at, updated_at: (.updated_at // .created_at), login: (.user.login // ""), url: (.html_url // "")}' | jq -s 'map(. + {trusted: ((.authorAssociation // "") | IN("OWNER","MEMBER","COLLABORATOR"))})')" || fail "$(msg gate.issue_comments_unreadable "$n")"
      else
      ic="$(set -o pipefail; forge_notes "$n" issue | jq 'map({body, created_at: .createdAt, updated_at: .updatedAt, login: .author, url, trusted})')" || fail "$(msg gate.issue_comments_unreadable "$n")"
      fi
      allc="$(jq -c --argjson i "$ic" '. + $i' <<<"$allc")" || fail "$(msg gate.issue_comments_unparseable "$n")"
    done
    pra="$(jq -r '.user.login // ""' <<<"$prj")"; pat="$(jq -r '.created_at // ""' <<<"$prj")"
    pend="$(jq -r --arg head "$head" --arg pra "$pra" --arg pat "$pat" '
      def trusted: .trusted == true;
      # vonis sah = awalan laporan DAN Commit hex >= 7 (untuk commit mana pun); komentar yang hanya berawalan serupa tidak dikecualikan
      def isverdict: (.body | test("^laporan (qa|security|perf): (lulus|gagal)"; "i")) and ((.body | test("commit: *[0-9a-f]{7,}"; "i")));
      def forhead: ((.body | capture("(?i)commit: *(?<c>[0-9a-f]+)").c) // "" | ascii_downcase) as $c | ($c | length) >= 7 and ($head | startswith($c));
      def isack: (.login == $pra) and (.body | test("^\\s*decision applied:"; "i"));
      # komentar mesin: catatan owner-action tiga bagian (tindakan | perintah | alasan) dan waiver berbentuk sah
      def machine: isverdict or isack
        or (.body | test("\\Aowner approval \\(scope: [^\\r\\n]*?\\): [^\\r\\n]+(?: \\(commit: [^\\r\\n]*\\))?\\z"; "i"))
        or (.body | test("^\\s*owner-action: [^|]+\\|[^|]+\\|[^|]+$"; "i"))
        or (.body | test("^\\s*pengecualian disetujui owner \\((perf|rahasia|cve)\\): .+ \\(commit: *[0-9a-f]+\\)"; "i"));
      def ts: ([.created_at, (.updated_at // .created_at)] | max);
      . as $all
      | ([ .[] | select(trusted and isverdict and forhead) | .created_at ] | max // $pat) as $base
      | [ .[] | select(isack) ] as $acks
      | [ .[] | select(trusted and (machine | not) and (ts > $base)) ] as $cands
      | $cands | map(select(ts as $t | ($acks | any(.created_at > $t)) | not))
      | if length == 0 then empty else (.[0] | "\(ts) \(.url): \(.body | gsub("[\r\n]+"; " ") | .[0:300])") end' <<<"$allc")" || fail "$(msg gate.owner_decision_eval_failed)"
    [ -z "$pend" ] || fail "$(msg gate.owner_decision_pending "$pend")"
  fi
  # baseline: rahasia memblokir (kecuali waiver owner untuk head), sisanya hanya peringatan; diff tak terbaca = tolak
  if [ "$fk" = github ]; then
    de="$(mktemp)"
    if ! diff="$(gh api -H 'Accept: application/vnd.github.v3.diff' "repos/$cr/pulls/$pr" 2>"$de")"; then
      # GitHub refuses PR diffs over 300 files (HTTP 406). Only that refusal falls back to the same three-dot diff from
      # local git, pinned to the PR's base and head SHAs (content-addressed, so the clone's remote does not matter).
      # Renames are off, so a renamed file counts as fully added: stricter than GitHub's view, never looser.
      grep -q 'exceeded the maximum number of files' "$de" || { rm -f "$de"; fail "$(msg gate.diff_unreadable "$pr")"; }
      bsha="$(jq -r '.base.sha // empty' <<<"$prj")"
      [ -n "$bsha" ] || { rm -f "$de"; fail "$(msg gate.diff_unreadable "$pr")"; }
      git fetch -q origin "$bsha" "$head" >/dev/null 2>&1 || true
      git cat-file -e "$head^{commit}" 2>/dev/null && git cat-file -e "$bsha^{commit}" 2>/dev/null || { rm -f "$de"; fail "$(msg gate.diff_unreadable "$pr")"; }
      diff="$(git -c core.quotepath=off --no-pager diff --no-color --no-ext-diff --no-textconv --no-renames "$bsha...$head")" || { rm -f "$de"; fail "$(msg gate.diff_unreadable "$pr")"; }
      echo "$(msg gate.diff_local "$pr" "${bsha:0:12}" "${head:0:12}")"
    fi
    rm -f "$de"
  else diff="$(forge_pr_diff "$pr" "$head")" || fail "$(msg gate.diff_unreadable "$pr")"; fi
  bf="$(mktemp)"; trap 'rm -f "$bf"' EXIT; printf '%s\n' "$body" > "$bf"
  grep -qix needs-perf <<<"$labels" && perfl=1 || perfl=0
  scan="$(printf '%s\n' "$diff" | bash "$(dirname "$0")/baseline-scan.sh" --body "$bf" --perf-labeled "$perfl")"; rc=$?
  [ -z "$scan" ] || echo "$scan"
  [ "$rc" = 0 ] || waiver_ok rahasia || fail "$(msg gate.baseline_secret)"
  # CVE (OSV): hanya bila PR menyentuh manifest/lockfile, dan hanya paket baru/berubah dibanding MERGE-BASE (bukan ujung cabang tujuan,
  # yang bisa lebih baru dari cabang PR). Daftar berkas dari REST pulls/N/files (header diff bisa menipu: path berisi " b/" atau ber-kutip git).
  # Fail-closed: berkas tak terbaca atau OSV mati = tolak, kecuali waiver owner (cve). Opt-out dibaca dari CABANG TUJUAN, bukan dari PR itu sendiri.
  if printf '%s\n' "$diff" | grep -qE 'package-lock\.json|go\.mod|requirements[^ ]*\.txt'; then
    if [ "$fk" = github ]; then
    cr="$(ghx_repo)" || fail "$(msg gate.cve_repo_unknown)"
    cj="$(gh api "repos/$cr/pulls/$pr/files" --paginate)" || fail "$(msg gate.cve_files_unreadable "$pr")"
    else cj="$(forge_pr_files "$pr" "$head")" || fail "$(msg gate.cve_files_unreadable "$pr")"; fi
    mfs="$(jq -r '.[]|select(.status!="removed")|.filename' <<<"$cj" | grep -E '(^|/)(package-lock\.json|go\.mod|requirements[^/]*\.txt)$' | sort -u)"
  else mfs=""; fi
  if [ -n "$mfs" ]; then
    if [ "$fk" = github ]; then
    cve_fetch() { # <ref> <path> <keluaran>: 0 ok, 4 = 404 (tidak ada di ref itu), 1 = galat lain. Isi lewat REST (mendukung berkas >1 MB), tanpa GraphQL
      local e rc=0 q; q="$(jq -rn --arg p "$2" '$p|split("/")|map(@uri)|join("/")')"
      e="$(gh api -H 'Accept: application/vnd.github.raw' "repos/$cr/contents/$q?ref=$1" 2>&1 >"$3")" || rc=$?
      [ "$rc" = 0 ] && return 0; grep -qE 'HTTP 404|Not Found' <<<"$e" && return 4; return 1
    }
    else cve_fetch() { forge_file_raw "$@"; }   # gitlab: <ref> <path> <keluaran>; kode keluar sama (0 ok, 4 = 404, 1 = galat lain)
    fi
    cdir="$(mktemp -d)"; trap 'rm -f "$bf"; rm -rf "$cdir"' EXIT
    cve_fetch "$dst" docs/WORKFLOW.md "$cdir/wf"; fr=$?
    # pola paket privat dibaca dari cabang tujuan; sumber yang gagal dibaca (selain 404) = tolak, karena nama privat bisa terkirim ke OSV
    [ "$fr" = 0 ] || [ "$fr" = 4 ] || fail "$(msg gate.cve_workflow_unreadable)"
    if [ "$fr" = 0 ] && bash "$(dirname "$0")/lib/wf-normalize.sh" < "$cdir/wf" | grep -qE '^[- ]*CVE check: *no'; then
      echo "PERINGATAN: $(msg gate.cve_disabled)"
    else
      if [ "$fk" = github ]; then cbase="$(gh api "repos/$cr/compare/$dst...$head" 2>/dev/null | jq -r '.merge_base_commit.sha // empty' 2>/dev/null)"; else cbase="$(forge_merge_base "$dst" "$head" 2>/dev/null)"; fi
      [ -n "$cbase" ] || cbase="$dst"
      cblock=0; cdown=0; ci=0
      while IFS= read -r mp; do
        [ -n "$mp" ] || continue; ci=$((ci+1)); mn="${mp##*/}"; mkdir -p "$cdir/$ci/h" "$cdir/$ci/b"
        cve_fetch "$head" "$mp" "$cdir/$ci/h/$mn"; fr=$?
        [ "$fr" = 0 ] || { [ "$fr" = 4 ] && fail "$(msg gate.cve_manifest_missing_head "$mp")"; fail "$(msg gate.cve_manifest_unreadable_head "$mp")"; }
        cve_fetch "$cbase" "$mp" "$cdir/$ci/b/$mn"; fr=$?
        if [ "$fr" = 4 ]; then : > "$cdir/$ci/b/$mn"; elif [ "$fr" != 0 ]; then fail "$(msg gate.cve_manifest_unreadable_base "$mp")"; fi   # berkas baru/dipindah: semua paket baru
        # .npmrc di direktori manifest dan akar repo (cabang tujuan, lalu head hanya untuk peringatan pola baru)
        md="$(dirname "$mp")"; tn=""; hn=""; ni=0
        npmrc_src() { # <jalur .npmrc>: tambah ke $tn (cabang tujuan; galat selain 404 = tolak) dan $hn (head, hanya untuk peringatan)
          ni=$((ni+1)); cve_fetch "$dst" "$1" "$cdir/$ci/nt$ni"; fr=$?
          if [ "$fr" = 0 ]; then tn="$tn --npmrc $cdir/$ci/nt$ni"; elif [ "$fr" != 4 ]; then fail "$(msg gate.cve_npmrc_unreadable "$1")"; fi
          if cve_fetch "$head" "$1" "$cdir/$ci/nh$ni"; then hn="$hn --npmrc $cdir/$ci/nh$ni"; fi
        }
        npmrc_src .npmrc; [ "$md" = . ] || npmrc_src "$md/.npmrc"
        # shellcheck disable=SC2086
        bash "$(dirname "$0")/cve-private.sh" --workflow "$cdir/wf" $tn --goprivate > "$cdir/$ci/pat"
        : > "$cdir/$ci/wfh"; cve_fetch "$head" docs/WORKFLOW.md "$cdir/$ci/wfh" || : > "$cdir/$ci/wfh"
        # shellcheck disable=SC2086
        bash "$(dirname "$0")/cve-private.sh" --workflow "$cdir/$ci/wfh" $hn > "$cdir/$ci/pat.h"
        if [ -n "$(LC_ALL=C comm -13 "$cdir/$ci/pat" "$cdir/$ci/pat.h")" ]; then echo "PERINGATAN: $(msg gate.cve_new_private_pattern "$mp")"; fi
        cres="$(bash "$(dirname "$0")/cve-check.sh" "$cdir/$ci/h/$mn" --base "$cdir/$ci/b/$mn" --private "$cdir/$ci/pat" 2>"$cdir/err")"; crc=$?
        grep '^tidak lengkap' "$cdir/err" | sed "s#^#PERINGATAN: cve ($mp) #"
        cn="$(grep -c '^dilewati (privat):' "$cdir/err")"; [ "$cn" = 0 ] || echo "PERINGATAN: $(msg gate.cve_private_skipped "$mp" "$cn")"
        grep -Ev '^(tidak lengkap|dilewati \(privat\):)' "$cdir/err" >&2
        [ -z "$cres" ] || printf '%s\n' "$cres" | awk -F'\t' -v p="$mp" '{k=($9=="baru" && $6=="prod" && ($5=="HIGH"||$5=="CRITICAL"||$5=="UNKNOWN"))?"BLOK":"PERINGATAN"; printf "%s: cve (%s) %s %s %s %s %s paparan=%s target=%s saran=%s\n",k,p,$1,$2,$3,$5,$6,$9,$7,$8}'
        case "$crc" in 0) ;; 1) cblock=1 ;; *) cdown=1 ;; esac
      done <<<"$mfs"
      [ "$cblock" = 0 ] || waiver_ok cve || fail "$(msg gate.cve_new_vuln)"
      [ "$cdown" = 0 ] || waiver_ok cve || fail "$(msg gate.cve_osv_unreachable)"
    fi
  fi
  # alur terjadwal/dependabot (#32): GitHub hanya mengaktifkannya dari cabang bawaan; peringatan saja, tidak memblokir
  # alur terjadwal GitHub Actions/dependabot: khusus GitHub (scheduled-workflow.sh memakai gh); tidak ada padanan di gitlab, dilewati (hanya peringatan di github, tak pernah memblokir)
  if [ "$fk" = github ]; then
  at="$(bash "$(dirname "$0")/scheduled-workflow.sh" "$pr" "$head")"; arc=$?
  if [ "$arc" != 0 ]; then echo "PERINGATAN: $(msg gate.sched_check_failed)"
  elif [ -n "$at" ]; then
    dflt="$(gh api "repos/$(ghx_repo)" 2>/dev/null | jq -r '.default_branch // empty' 2>/dev/null)"
    if [ -z "$dflt" ]; then echo "PERINGATAN: $(msg gate.sched_default_branch_unreadable)"
    elif [ "$dst" != "$dflt" ]; then
      while IFS= read -r af; do echo "PERINGATAN: $(msg gate.sched_inactive_until_default "$af" "$dflt")"; done <<<"$at"
    fi
  fi
  fi
  # catatan rilis (#30): bila opsi di cabang tujuan = CHANGELOG.md, PR tanpa baris 'Release note:' diperingatkan (tidak memblokir; galat baca = tanpa peringatan)
  if [ "$fk" = github ]; then wfr="$(gh api -H 'Accept: application/vnd.github.raw' "repos/$(ghx_repo)/contents/docs/WORKFLOW.md?ref=$dst" 2>/dev/null)" || wfr=""
  else wfr="$(forge_file_raw "$dst" docs/WORKFLOW.md 2>/dev/null)" || wfr=""; fi
  if bash "$(dirname "$0")/lib/wf-normalize.sh" <<<"$wfr" | sed -En 's/^[- ]*Release notes: *(CHANGELOG\.md).*$/\1/p' | grep -q . && [ -z "$(bash "$(dirname "$0")/release-notes.sh" --parse-body <<<"$body" 2>/dev/null)" ]; then
    echo "PERINGATAN: $(msg gate.missing_release_note "$dst")"
  fi
  if [ "$fk" = github ]; then echo "ok: $(msg gate.passed "$head" "$pr" "$head")"; else echo "ok: $(msg gate.passed_gl "$head" "$pr" "$head")"; fi
fi
