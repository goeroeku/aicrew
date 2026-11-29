# Tes lapisan forge (#189): di-source dari tests/run.sh sebelum ringkasan akhir (memakai ok, $fails, $tmp, $root).
export AICREW_LANG=id
FG="$tmp/forge"; mkdir -p "$FG/bin"
FGFIX="$FG/fix"; mkdir -p "$FGFIX"; cp "$root"/tests/fixtures/forge/* "$FGFIX/"; export FGFIX CALLS="$FG/calls" CALLS_ALL="$FG/calls_all"
# stub glab/gh: `api <path>` melayani fixture $FGFIX/<glab|gh>-<kunci>.json (+ -p2.json = halaman 2, digabung seperti --paginate); GLAB_FAIL/GH_FAIL=<potongan path> -> gagal
for t in glab gh; do
  cat > "$FG/bin/$t" <<'EOS'
#!/bin/sh
t="$(basename "$0")"; pre=P; [ "$t" = gh ] && pre=R
[ "$t $1 $2" = "glab auth status" ] && { [ -z "${GLAB_AUTH_HOST:-}" ] || { case " $* " in *" --hostname $GLAB_AUTH_HOST "*) exit 0 ;; *) exit 1 ;; esac; }; exit "${GLAB_AUTH:-0}"; }
echo "$t $*" >> "$CALLS_ALL"
[ "$t $1 $2 $3 $4" = "glab api -X POST" ] && exit 0   # cancel_merge_when_pipeline_succeeds (tercatat di CALLS_ALL)
[ "$t $1 $2 $3" = "glab api -X PUT" ] && { echo "$4" >> "$CALLS"; [ "${MERGE_RC:-0}" = 0 ] && echo '{}'; exit "${MERGE_RC:-0}"; }
[ "$t $1 $2" = "gh pr merge" ] && exit "${MERGE_RC:-0}"
[ "$t $1" = "gh pr" ] && { cat "$FGFIX/gh-closing.txt"; exit 0; }
[ "$1" = api ] || exit 1
shift; p=""; for a; do case "$a" in -*) ;; *) p="$a" ;; esac; done
echo "$p" >> "$CALLS"
case "$p" in *"${GLAB_FAIL:-@@}"*|*"${GH_FAIL:-@@}"*) exit 1 ;; esac
k="$(printf '%s' "${p%%\?*}" | sed -E 's#^projects/[^/]+/#P_#; s#^repos/[^/]+/[^/]+/#R_#; s#[^A-Za-z0-9]+#_#g')"
f="$FGFIX/$t-$k"; [ -f "$f.json" ] || exit 1
cat "$f.json"; [ ! -f "$f-p2.json" ] || cat "$f-p2.json"
EOS
  chmod +x "$FG/bin/$t"
done
fgrepo() {   # <nama> <remote|-> <isi Forge:|->
  local d="$FG/$1"; rm -rf "$d"; git init -q "$d"; mkdir "$d/docs"; echo x > "$d/docs/WORKFLOW.md"
  [ "$3" = - ] || echo "Forge: $3" > "$d/docs/WORKFLOW.md"
  [ "$2" = - ] || git -C "$d" remote add origin "$2"
  git -C "$d" add -A; git -C "$d" commit -qm w; git -C "$d" branch -M main
}
fk() { ( cd "$FG/$1" && shift && PATH="$FG/bin:$PATH" bash -c '. "$0/scripts/lib/forge.sh"; "$@"' "$root" "$@" ); }
fgrepo a - gitlab;                                   ok "forge: Forge: gitlab" "$(fk a forge_kind 2>&1)" gitlab
fgrepo b git@github.com:o/r.git -;                   ok "forge: remote github.com" "$(fk b forge_kind 2>&1)" github
fgrepo c git@gitlab.example.com:g/p.git -;           ok "forge: remote gitlab + glab login" "$(fk c forge_kind 2>&1)" gitlab
out="$(GLAB_AUTH=1 fk c forge_kind 2>&1)"; rc=$?;    ok "forge: glab belum login -> exit 2 undetected" "$rc|$(grep -c 'forge tidak terdeteksi' <<<"$out")" '2|1'
fgrepo d git@gitlab.example.com:g/p.git github
out="$(fk d forge_kind 2>&1)"; rc=$?;                ok "forge: Forge: github + remote gitlab -> konflik -> exit 3" "$rc|$(grep -c 'bertentangan' <<<"$out")" '3|1'
out="$(fk d forge_require_github x.sh 2>&1)"; rc=$?; ok "forge: require_github konflik -> exit 2 + pesan" "$rc|$(grep -c 'bertentangan' <<<"$out")" '2|1'
fgrepo f - -;                                        ok "forge: require_github tak terdeteksi lolos" "$(fk f forge_require_github x.sh 2>&1; echo $?)" 0
fgrepo g - github;                                   ok "forge: AICREW_FORGE dihormati" "$(AICREW_FORGE=gitlab fk g forge_kind 2>&1)" gitlab
fgrepo e - github;                                   ok "forge: committed mengabaikan AICREW_FORGE" "$(AICREW_FORGE=gitlab fk e forge_kind_committed main 2>&1)" github
out="$(fk a forge_require_github x.sh 2>&1)"; rc=$?; ok "forge: require_github di gitlab -> exit 2" "$rc|$(grep -c 'x.sh' <<<"$out")" '2|1'
ok "forge: require_github di github lolos" "$(fk e forge_require_github x.sh 2>&1; echo $?)" 0

# --- Task 2: bacaan forge ---
fgj() { jq -cS . <<<"$1" 2>&1; }   # normalisasi JSON untuk perbandingan
fgrepo gl git@gitlab.example.com:aic-lab/sub/accentra.git gitlab
fgrepo gh git@github.com:o/r.git github
GL() { fk gl "$@"; }; GH() { GH_REPO=o/r fk gh "$@"; }
A40="$(printf 'a%.0s' $(seq 40))"; B40="$(printf 'b%.0s' $(seq 40))"
: > "$CALLS"
ok "forge: gitlab forge_repo path penuh" "$(GL forge_repo)" aic-lab/sub/accentra
ok "forge: gitlab forge_pid ter-encode %2F" "$(GL forge_pid)" 'aic-lab%2Fsub%2Faccentra'
ok "forge: github forge_repo (GH_REPO)" "$(GH forge_repo)" o/r
ok "forge: github forge_pid kosong" "$(GH forge_pid)" ""
ok "forge: gitlab pr_view" "$(fgj "$(GL forge_pr_view 7)")" "$(fgj '{"number":7,"state":"OPEN","headSha":"'$A40'","baseRef":"main","headRef":"issue-7","isDraft":false,"body":"Closes #3","labels":["needs-qa","risk:L1"],"sameRepo":true}')"
ok "forge: gitlab path bersarang ter-encode di URL panggilan" "$(grep -c '^projects/aic-lab%2Fsub%2Faccentra/merge_requests/7$' "$CALLS")" 1
ok "forge: gitlab pr_view MR fork+merged => sameRepo false, MERGED" "$(GL forge_pr_view 8 | jq -c '[.sameRepo,.state,.isDraft]')" '[false,"MERGED",true]'
ok "forge: github pr_view" "$(fgj "$(GH forge_pr_view 5)")" "$(fgj '{"number":5,"state":"MERGED","headSha":"'$A40'","baseRef":"main","headRef":"issue-5","isDraft":false,"body":"Closes #3","labels":["needs-qa"],"sameRepo":true}')"
ok "forge: github pr_view fork => sameRepo false, body null -> \"\"" "$(GH forge_pr_view 6 | jq -c '[.sameRepo,.body,.state]')" '[false,"","OPEN"]'
out="$(GL forge_pr_view 99 2>&1)"; rc=$?; ok "forge: pr_view gagal baca -> non-nol tanpa keluaran" "$([ $rc != 0 ] && echo nz)|$out" 'nz|'
ok "forge: gitlab pr_list" "$(fgj "$(GL forge_pr_list --head issue-7 --state all)")" "$(fgj '[{"number":7,"state":"OPEN","headRef":"issue-7"},{"number":6,"state":"MERGED","headRef":"issue-7"}]')"
ok "forge: gitlab pr_list kirim source_branch+state" "$(grep -c 'merge_requests?.*source_branch=issue-7.*state=all\|merge_requests?.*state=all.*source_branch=issue-7' "$CALLS")" 1
ok "forge: gitlab pr_list --state open -> opened" "$(GL forge_pr_list --head x --state open >/dev/null; grep -c 'state=opened' "$CALLS")" 1
ok "forge: github pr_list" "$(fgj "$(GH forge_pr_list --head issue-5 --state all)")" "$(fgj '[{"number":5,"state":"MERGED","headRef":"issue-5"},{"number":8,"state":"OPEN","headRef":"issue-5"}]')"
# catatan
ok "forge: gitlab notes: system, Reporter, Developer, bukan anggota" "$(GL forge_notes 7 | jq -c '[.[].trusted]')" '[false,false,true,false]'
ok "forge: gitlab notes bentuk" "$(GL forge_notes 7 | jq -cS '.[2]')" "$(fgj '{"body":"Laporan qa: lulus","author":"dev","createdAt":"2026-01-03T00:00:00Z","updatedAt":"2026-01-03T00:00:00Z","url":"!7 note 3","trusted":true}')"
jq -nc '[range(0;100)|{id:(.+1),body:"n\(.)",author:{id:3,username:"dev"},created_at:"2026-01-01T00:00:00Z",system:false}]' > "$FGFIX/glab-P_merge_requests_11_notes.json"
jq -nc '[range(100;150)|{id:(.+1),body:"n\(.)",author:{id:3,username:"dev"},created_at:"2026-01-01T00:00:00Z",system:false}]' > "$FGFIX/glab-P_merge_requests_11_notes-p2.json"
ok "forge: gitlab notes 150 lintas 2 halaman semua muncul" "$(GL forge_notes 11 | jq -c '[length,(map(.trusted)|all),.[149].body]')" '[150,true,"n149"]'
out="$(GLAB_FAIL=members GL forge_notes 7 2>&1)"; rc=$?; ok "forge: gitlab notes anggota gagal baca -> non-nol tanpa keluaran" "$([ $rc != 0 ] && echo nz)|$out" 'nz|'
out="$(GLAB_FAIL=notes GL forge_notes 7 2>&1)"; rc=$?; ok "forge: gitlab notes gagal baca -> non-nol tanpa keluaran" "$([ $rc != 0 ] && echo nz)|$out" 'nz|'
ok "forge: github notes (OWNER/COLLABORATOR trusted, 2 halaman)" "$(GH forge_notes 5 | jq -c '[.[]|[.author,.trusted,.body]]')" '[["u1",true,"a"],["u2",false,"b"],["u3",true,""]]'
# isu
ok "forge: gitlab issue_view" "$(fgj "$(GL forge_issue_view 3)")" "$(fgj '{"number":3,"state":"OPEN","body":"isi isu","labels":["needs-security","bug"]}')"
ok "forge: github issue_view" "$(fgj "$(GH forge_issue_view 3)")" "$(fgj '{"number":3,"state":"OPEN","body":"isi","labels":["needs-perf"]}')"
ok "forge: gitlab issue_list" "$(fgj "$(GL forge_issue_list --state open --label needs-security)")" "$(fgj '[{"number":3,"labels":["needs-security"]},{"number":4,"labels":[]}]')"
ok "forge: gitlab issue_list kirim labels" "$(grep -c 'issues?.*labels=needs-security' "$CALLS")" 1
ok "forge: github issue_list buang PR" "$(fgj "$(GH forge_issue_list --state open)")" "$(fgj '[{"number":3,"labels":["needs-perf"]},{"number":4,"labels":[]}]')"
# isu penutup
ok "forge: gitlab closing_issues dari closes_issues" "$(GL forge_closing_issues 7)" 3
ok "forge: gitlab closing_issues cadangan deskripsi" "$(GL forge_closing_issues 8 | tr '\n' ' ')" '4 5 '
ok "forge: github closing_issues" "$(GH forge_closing_issues 5 | tr '\n' ' ')" '3 4 '
# CI gitlab
gmr() { jq -nc --arg s "$2" --argjson n "$1" '{iid:$n,state:"opened",sha:$s,target_branch:"main",source_branch:"b",draft:false,description:"",labels:[],source_project_id:5,target_project_id:5}' > "$FGFIX/glab-P_merge_requests_$1.json"; }
gpl() { echo "$2" > "$FGFIX/glab-P_merge_requests_$1_pipelines.json"; }
gjob() { echo "$2" > "$FGFIX/glab-P_pipelines_$1_jobs.json"; [ -f "$FGFIX/glab-P_pipelines_$1_bridges.json" ] || echo '[]' > "$FGFIX/glab-P_pipelines_$1_bridges.json"; }
for n in 21 22 23 24 25 26 27 28 29 30; do gmr $n "sha$n"; done
gpl 21 '[{"id":210,"sha":"sha21","status":"success"}]'
gpl 22 '[{"id":220,"sha":"sha22","status":"failed"}]'; gjob 220 '[{"status":"failed","allow_failure":false},{"status":"success","allow_failure":false}]'
gpl 23 '[{"id":230,"sha":"sha23","status":"failed"}]'; gjob 230 '[{"status":"failed","allow_failure":true},{"status":"success","allow_failure":false}]'
gpl 24 '[{"id":240,"sha":"sha24","status":"manual"}]'
gpl 25 '[]'
gpl 26 '[{"id":260,"sha":"sha26","status":"skipped"}]'
gpl 27 '[{"id":270,"sha":"shaLAMA","status":"success"}]'
gpl 28 '[{"id":280,"sha":"sha28","status":"running"}]'
gpl 29 '[{"id":290,"sha":"sha29","status":"failed"}]'; gjob 290 '[]'
gpl 30 '[{"id":300,"sha":"sha30","status":"failed"},{"id":310,"sha":"sha30","status":"success"}]'
gmr 35 sha35; gpl 35 '[{"id":315,"sha":"sha35","status":"failed"}]'; gjob 315 '[{"status":"failed","allow_failure":true},{"status":"success","allow_failure":false}]'; echo '[{"name":"child","status":"failed"}]' > "$FGFIX/glab-P_pipelines_315_bridges.json"
ci() { GL forge_ci_status "$1"; }
ok "forge: gitlab ci success -> green" "$(ci 21)" green
ok "forge: gitlab ci failed + job gagal wajib -> red" "$(ci 22)" red
ok "forge: gitlab ci failed hanya allow_failure -> green" "$(ci 23)" green
ok "forge: gitlab ci manual terhenti -> pending (tak hijau)" "$(ci 24)" pending
ok "forge: gitlab ci tanpa pipeline -> none" "$(ci 25)" none
ok "forge: gitlab ci skipped -> none" "$(ci 26)" none
ok "forge: gitlab ci pipeline hanya untuk sha lama -> none" "$(ci 27)" none
ok "forge: gitlab ci running -> pending" "$(ci 28)" pending
ok "forge: gitlab ci failed tanpa job gagal terbaca -> red (bukan green)" "$(ci 29)" red
ok "forge: gitlab ci pipeline terbaru (id tertinggi) untuk head menang" "$(ci 30)" green
ok "forge: gitlab ci failed hanya allow_failure + ADA bridge -> red" "$(ci 35)" red
rm -f "$FGFIX/glab-P_pipelines_315_bridges.json"; out="$(ci 35 2>&1)"; rc=$?
ok "forge: gitlab ci bridges tak terbaca -> non-nol tanpa keluaran" "$([ $rc != 0 ] && echo nz)|$out" 'nz|'
echo '[]' > "$FGFIX/glab-P_pipelines_315_bridges.json"
ok "forge: gitlab ci tanpa bridge + allow_failure -> green; head dari argumen dipakai" "$(GL forge_ci_status 35 sha35)" green
ok "forge: gitlab ci head argumen beda -> none (bukan baca ulang head MR)" "$(GL forge_ci_status 35 shaLAIN)" none
out="$(GLAB_FAIL=pipelines GL forge_ci_status 21 2>&1)"; rc=$?; ok "forge: gitlab ci gagal baca -> non-nol tanpa keluaran" "$([ $rc != 0 ] && echo nz)|$out" 'nz|'
# CI github (check-runs seperti gerbang)
ghpr() { jq -nc --arg s "$2" --argjson n "$1" '{number:$n,state:"open",merged_at:null,head:{sha:$s,ref:"x",repo:{full_name:"o/r"}},base:{ref:"main",repo:{full_name:"o/r"}},draft:false,body:"",labels:[]}' > "$FGFIX/gh-R_pulls_$1.json"; }
ghcr() { echo "{\"check_runs\":$2}" > "$FGFIX/gh-R_commits_$3_check_runs.json"; }
cr() { jq -nc --arg c "$1" --arg s "$2" '{name:"t",app:{id:1,slug:"github-actions"},status:$s,conclusion:(if $c=="" then null else $c end),started_at:"2026-01-01T00:00:00Z",completed_at:"2026-01-01T00:05:00Z",runner_id:7,runner_name:"r"}'; }
for n in 41 42 43 44 45 46; do ghpr $n "g$n"; done
ghcr 41 "[$(cr success completed)]" g41
ghcr 42 "[$(cr failure completed)]" g42
ghcr 43 "[$(cr '' in_progress)]" g43
ghcr 44 "[]" g44
ghcr 45 "[$(cr skipped completed)]" g45
ghcr 46 "[$(cr success completed),$(cr action_required completed | jq -c '.name="u"')]" g46
for n in 41:green 42:red 43:pending 44:none 45:none 46:red; do ok "forge: github ci PR ${n%%:*} -> ${n##*:}" "$(GH forge_ci_status ${n%%:*})" "${n##*:}"; done
out="$(GH_FAIL=check-runs GH forge_ci_status 41 2>&1)"; rc=$?; ok "forge: github ci gagal baca -> non-nol tanpa keluaran" "$([ $rc != 0 ] && echo nz)|$out" 'nz|'
# require_github: stderr di jalur gitlab tidak boleh membuatnya gagal terbuka
out="$(cd "$FG/a" && bash -c '. "$0/scripts/lib/forge.sh"; forge_kind() { echo noise >&2; echo gitlab; }; forge_require_github x.sh' "$root" 2>&1)"; rc=$?
ok "forge: require_github gitlab + stderr ikut -> tetap exit 2" "$rc|$(grep -c 'x.sh' <<<"$out")" '2|1'

# --- Task 3: forge_pr_merge <pr> <sha> ---
mg() { : > "$CALLS_ALL"; : > "$CALLS"; "$@"; }
SHA="$(printf 'c%.0s' $(seq 40))"
jq -nc --arg s "$SHA" '{iid:31,state:"merged",sha:$s,target_branch:"main",source_branch:"b",draft:false,description:"",labels:[],source_project_id:5,target_project_id:5}' > "$FGFIX/glab-P_merge_requests_31.json"
out="$(mg GH forge_pr_merge 5 "$SHA" 2>&1)"; rc=$?
ok "forge: github merge -> gh pr merge --merge --match-head-commit" "$rc|$(grep -c "^gh pr merge 5 --merge --match-head-commit $SHA\$" "$CALLS_ALL")|$(grep -ciE 'squash|auto' "$CALLS_ALL")" '0|1|0'
out="$(MERGE_RC=1 mg GH forge_pr_merge 5 "$SHA" 2>&1)"; rc=$?
ok "forge: github merge gagal -> exit 1 + pesan, satu panggilan" "$rc|$(grep -c 'gagal' <<<"$out")|$(grep -c '^gh pr merge' "$CALLS_ALL")" '1|1|1'
PUTRE="^glab api -X PUT projects/aic-lab%2Fsub%2Faccentra/merge_requests/31/merge -f sha=$SHA -f should_remove_source_branch=false\$"
out="$(mg GL forge_pr_merge 31 "$SHA" 2>&1)"; rc=$?
ok "forge: gitlab merge selalu lewat API PUT dengan sha pin, tanpa glab mr merge/auto-merge" "$rc|$(grep -c "$PUTRE" "$CALLS_ALL")|$(grep -c '^glab mr merge' "$CALLS_ALL")|$(grep -ciE 'squash|auto|when_pipeline|POST' "$CALLS_ALL")" '0|1|0|0'
out="$(MERGE_RC=1 mg GL forge_pr_merge 31 "$SHA" 2>&1)"; rc=$?
ok "forge: gitlab merge API gagal (409 sha beda) -> exit 1, satu panggilan, tanpa cadangan longgar" "$rc|$(grep -c 'gagal' <<<"$out")|$(grep -c '^glab' "$CALLS_ALL")" '1|1|1'
# I1: rc 0 dari glab belum bukti merge; baca ulang MR: wajib merged dan sha == pin
mrs() { jq -nc --arg st "$2" --arg s "$3" --argjson n "$1" '{iid:$n,state:$st,sha:$s,target_branch:"main",source_branch:"b",draft:false,description:"",labels:[],source_project_id:5,target_project_id:5}' > "$FGFIX/glab-P_merge_requests_$1.json"; }
mrs 32 opened "$SHA"; mrs 33 merged "$B40"
ok "forge: gitlab merge rc 0 tapi MR masih opened (antre) -> exit 1 + antrean auto-merge dibatalkan" "$(mg GL forge_pr_merge 32 "$SHA" >/dev/null 2>&1; echo $?)|$(grep -c '^glab api -X POST projects/aic-lab%2Fsub%2Faccentra/merge_requests/32/cancel_merge_when_pipeline_succeeds' "$CALLS_ALL")" '1|1'
ok "forge: gitlab merge rc 0 tapi merged dengan sha lain -> exit 1" "$(GL forge_pr_merge 33 "$SHA" >/dev/null 2>&1; echo $?)" 1
ok "forge: gitlab merge merged dengan sha pin -> exit 0" "$(mg GL forge_pr_merge 31 "$SHA" >/dev/null 2>&1; echo $?)" 0
# lintas-proyek: closes_issues dari proyek lain -> gagal tertutup (iid bertabrakan)
jq -nc '{iid:55,state:"opened",sha:"x",target_branch:"main",source_branch:"b",draft:false,description:"",labels:[],source_project_id:5,target_project_id:5}' > "$FGFIX/glab-P_merge_requests_55.json"; echo '[{"iid":3,"project_id":99}]' > "$FGFIX/glab-P_merge_requests_55_closes_issues.json"
ok "forge: closing_issues sebelum uji lintas-proyek: proyek sama -> 3" "$(echo '[{"iid":3,"project_id":5}]' > "$FGFIX/glab-P_merge_requests_55_closes_issues.json"; GL forge_closing_issues 55)" 3
echo '[{"iid":3,"project_id":99}]' > "$FGFIX/glab-P_merge_requests_55_closes_issues.json"
ok "forge: closing_issues dengan project_id proyek lain -> non-nol" "$(GL forge_closing_issues 55 >/dev/null 2>&1; echo $?)" 1
echo '[{"iid":3,"project_id":5},{"iid":4}]' > "$FGFIX/glab-P_merge_requests_55_closes_issues.json"
ok "forge: closing_issues tanpa project_id -> non-nol" "$(GL forge_closing_issues 55 >/dev/null 2>&1; echo $?)" 1
# deteksi gitlab: glab hanya login ke gitlab.example.com
fgrepo ghe git@ghe.corp.example.com:o/r.git -; fgrepo glx git@gitlab.example.com:o/r.git -; fgrepo glh git@git.internal.example:o/r.git -
out="$(GLAB_AUTH_HOST=gitlab.example.com fk ghe forge_kind 2>&1)"; rc=$?; ok "forge: host GitHub Enterprise + glab login ke host lain -> tak terdeteksi (exit 2)" "$rc|$(grep -c 'forge tidak terdeteksi' <<<"$out")" '2|1'
ok "forge: glab login ke host remote ini -> gitlab" "$(GLAB_AUTH_HOST=gitlab.example.com fk glx forge_kind 2>&1)" gitlab
out="$(GLAB_AUTH_HOST=gitlab.example.com fk glh forge_kind 2>&1)"; rc=$?; ok "forge: host lain tanpa login/GITLAB_HOST -> tak terdeteksi" "$rc" 2
ok "forge: GITLAB_HOST == host remote -> gitlab (tanpa login)" "$(GITLAB_HOST=https://git.internal.example/ GLAB_AUTH_HOST=none fk glh forge_kind 2>&1)" gitlab
# I2: kata kunci dengan batas kata, nomor terikat kata kunci
gcl() { jq -nc --argjson n "$1" --arg d "$2" '{iid:$n,state:"opened",sha:"x",target_branch:"main",source_branch:"b",draft:false,description:$d,labels:[],source_project_id:5,target_project_id:5}' > "$FGFIX/glab-P_merge_requests_$1.json"; echo '[]' > "$FGFIX/glab-P_merge_requests_$1_closes_issues.json"; }
gcl 51 "prefix #3, disclosed #5"; ok "forge: closing cadangan tanpa kata kunci sungguhan (prefix/disclosed) -> kosong" "$(GL forge_closing_issues 51)" ""
gcl 52 "Closes #1, see #99"; ok "forge: closing cadangan hanya nomor terikat kata kunci" "$(GL forge_closing_issues 52)" 1
gcl 53 "x
fixes #7 and Resolved: #8"; ok "forge: closing cadangan multi baris" "$(GL forge_closing_issues 53 | tr '\n' ' ')" '7 8 '
# minor: system hilang/null = tak tepercaya; anggota non-active; >100 anggota; argumen ganjil; encoding query
jq -nc '[{id:3,body:"a",author:{id:3,username:"dev"},created_at:"t"},{id:3,body:"b",author:{id:3,username:"dev"},created_at:"t",system:null},{id:5,body:"c",author:{id:5,username:"blk"},created_at:"t",system:false}]' > "$FGFIX/glab-P_merge_requests_12_notes.json"
ok "forge: notes tanpa/null system dan anggota non-active -> tak tepercaya" "$(GL forge_notes 12 | jq -c '[.[].trusted]')" '[false,false,false]'
cp "$FGFIX/glab-P_members_all.json" "$FG/mem.bak"
jq -nc '[range(1;101)|{id:(.+1000),username:"m\(.)",access_level:20,state:"active"}]' > "$FGFIX/glab-P_members_all.json"
jq -nc '[range(101;151)|{id:(.+1000),username:"m\(.)",access_level:30,state:"active"}]' > "$FGFIX/glab-P_members_all-p2.json"
jq -nc '[{id:1140,body:"x",author:{id:1140,username:"m140"},created_at:"t",system:false}]' > "$FGFIX/glab-P_merge_requests_13_notes.json"
ok "forge: anggota di halaman 2 (>100) tetap terbaca" "$(GL forge_notes 13 | jq -c '[.[].trusted]')" '[true]'
cp "$FG/mem.bak" "$FGFIX/glab-P_members_all.json"; rm -f "$FGFIX/glab-P_members_all-p2.json"
ok "forge: pr_list argumen ganjil -> 64" "$(GL forge_pr_list --head >/dev/null 2>&1; echo $?)" 64
ok "forge: issue_list argumen ganjil -> 64" "$(GL forge_issue_list --label >/dev/null 2>&1; echo $?)" 64
: > "$CALLS"; GL forge_pr_list --head 'a b&c' --state open >/dev/null; GL forge_issue_list --state open --label 'x y&z' >/dev/null
ok "forge: nilai query ter-encode" "$(grep -c 'source_branch=a%20b%26c' "$CALLS")|$(grep -c 'labels=x%20y%26z' "$CALLS")" '1|1'

# --- Task 4: gerbang pr-merge-check.sh di gitlab (glab palsu; gh tak boleh terpanggil) ---
GATE="$root/scripts/pr-merge-check.sh"; E40="$(printf 'e%.0s' $(seq 40))"
G_NOCLOSE_DEFAULT='[{"iid":61,"project_id":5}]'
ggate_mk() {   # <n>: MR hijau lengkap; ubah lewat G_SHA G_DESC G_LABELS G_SRC G_CLOSES G_NOTE G_AUTHOR G_SYSTEM G_PIPE G_EXTRA
  local n="$1" sha="${G_SHA:-$E40}" f="$FGFIX/glab-P_merge_requests_$1"
  jq -nc --argjson n "$n" --arg s "$sha" --arg d "${G_DESC-Closes #61}" --argjson l "${G_LABELS:-[]}" --argjson sp "${G_SRC:-5}" \
    '{iid:$n,state:"opened",sha:$s,target_branch:"main",source_branch:"issue-61",draft:false,description:$d,labels:$l,source_project_id:$sp,target_project_id:5,author:{id:3,username:"dev"},created_at:"2026-01-01T00:00:00Z",merge_commit_sha:null,changes_count:"1",diff_refs:{head_sha:$s}}' > "$f.json"
  echo "${G_CLOSES:-$G_NOCLOSE_DEFAULT}" > "${f}_closes_issues.json"
  jq -nc --arg b "${G_NOTE-Laporan qa: lulus
Commit: $sha}" --argjson au "${G_AUTHOR:-3}" --argjson sys "${G_SYSTEM:-false}" --arg x "${G_EXTRA:-}" --arg s "$sha" \
    '[{id:1,body:$b,author:{id:$au,username:"u"},created_at:"2026-01-02T00:00:00Z",updated_at:"2026-01-02T00:00:00Z",system:$sys}]
     + (if $x == "" then [] else [{id:2,body:($x + "\nCommit: " + $s),author:{id:3,username:"dev"},created_at:"2026-01-02T00:00:01Z",updated_at:"2026-01-02T00:00:01Z",system:false}] end)' > "${f}_notes.json"
  echo '[{"old_path":"src/a.go","new_path":"src/a.go","new_file":false,"renamed_file":false,"deleted_file":false,"diff":"@@ -1 +1,2 @@\n a\n+b\n"}]' > "${f}_diffs.json"
  echo "[{\"id\":1,\"sha\":\"$sha\",\"status\":\"${G_PIPE:-success}\"}]" > "${f}_pipelines.json"
  echo '{"iid":61,"state":"opened","description":"isi","labels":[]}' > "$FGFIX/glab-P_issues_61.json"; echo '[]' > "$FGFIX/glab-P_issues_61_notes.json"
  echo '{"commits":[]}' > "$FGFIX/glab-P_repository_compare.json"
}
ggate() { : > "$CALLS_ALL"; ( cd "$FG/gl" && PATH="$FG/bin:$PATH" bash "$GATE" "$@" 2>&1 ); }
gok() { grep -Ec "^ok: .*$E40" <<<"$1"; }   # 1 = lolos dengan sha head
ggate_mk 60; out="$(ggate 60 main --auto)"; rc=$?
ok "gerbang gitlab: semua hijau + vonis qa Developer untuk head -> ok: <sha>" "$rc|$(gok "$out")|$(grep -c '^gh ' "$CALLS_ALL")" '0|1|0'
G_NOTE=$'Laporan qa: lulus\nCommit: dddddddddddddddddddddddddddddddddddddddd' ggate_mk 62; out="$(ggate 62 main --auto)"; rc=$?
ok "gerbang gitlab: vonis untuk SHA lama -> ditolak (butuh vonis QA)" "$rc|$(gok "$out")|$(grep -c '^GAGAL:' <<<"$out")" '1|0|1'
G_AUTHOR=2 ggate_mk 63; out="$(ggate 63 main --auto)"; rc=$?
ok "gerbang gitlab: vonis dari Reporter -> ditolak" "$rc|$(gok "$out")" '1|0'
G_SYSTEM=true ggate_mk 64; out="$(ggate 64 main --auto)"; rc=$?
ok "gerbang gitlab: vonis dari catatan sistem -> ditolak" "$rc|$(gok "$out")" '1|0'
G_LABELS='["needs-security"]' ggate_mk 65; out="$(ggate 65 main --auto)"; rc=$?
ok "gerbang gitlab: needs-security tanpa 'Laporan security: lulus' -> ditolak" "$rc|$(gok "$out")|$(grep -c 'security' <<<"$out")" '1|0|1'
G_LABELS='["needs-security"]' G_EXTRA='Laporan security: lulus' ggate_mk 66; out="$(ggate 66 main --auto)"; rc=$?
ok "gerbang gitlab: needs-security + laporan lulus untuk head -> lolos" "$rc|$(gok "$out")" '0|1'
G_CLOSES='[]' G_DESC='tanpa isu' ggate_mk 67; out="$(ggate 67 main --auto)"; rc=$?
ok "gerbang gitlab: tanpa isu penutup (closes_issues kosong, deskripsi tanpa Closes) -> ditolak" "$rc|$(gok "$out")" '1|0'
G_PIPE=manual ggate_mk 68; out="$(ggate 68 main --auto)"; rc=$?
ok "gerbang gitlab: pipeline manual terhenti -> ditolak" "$rc|$(gok "$out")" '1|0'
G_PIPE=failed ggate_mk 69; echo '[{"status":"failed","allow_failure":false}]' > "$FGFIX/glab-P_pipelines_1_jobs.json"; echo '[]' > "$FGFIX/glab-P_pipelines_1_bridges.json"; out="$(ggate 69 main --auto)"; rc=$?
ok "gerbang gitlab: pipeline gagal -> ditolak" "$rc|$(gok "$out")" '1|0'
G_PIPE=success ggate_mk 70; echo '[]' > "$FGFIX/glab-P_merge_requests_70_pipelines.json"; out="$(ggate 70 main --auto)"; rc=$?
ok "gerbang gitlab: tanpa pipeline -> ditolak" "$rc|$(gok "$out")" '1|0'
for k in merge_requests/71/notes merge_requests/71/diffs merge_requests/71/pipelines members merge_requests/71/closes_issues issues/61 compare; do
  ggate_mk 71; : > "$CALLS"; out="$(GLAB_FAIL=$k ggate 71 main --auto)"; rc=$?
  ok "gerbang gitlab: glab gagal baca ($k) -> ditolak (gagal tertutup)" "$rc|$(gok "$out")|$(grep -c '^GAGAL:' <<<"$out")" '1|0|1'
done
G_SRC=9 ggate_mk 72; out="$(ggate 72 main --auto)"; rc=$?
ok "gerbang gitlab: MR dari fork -> ditolak" "$rc|$(gok "$out")" '1|0'
ggate_mk 73; echo '{"commits":[{"id":"x"}]}' > "$FGFIX/glab-P_repository_compare.json"; out="$(ggate 73 main --auto)"; rc=$?
ok "gerbang gitlab: MR tertinggal dari tujuan -> ditolak" "$rc|$(gok "$out")" '1|0'
G_LABELS='["owner-hold"]' ggate_mk 74; out="$(ggate 74 main --auto)"; rc=$?
ok "gerbang gitlab: owner-hold -> ditolak" "$rc|$(gok "$out")" '1|0'
ggate_mk 75; jq -c '.target_branch="lain"' "$FGFIX/glab-P_merge_requests_75.json" > "$FG/x" && cp "$FG/x" "$FGFIX/glab-P_merge_requests_75.json"; out="$(ggate 75 main --auto)"; rc=$?
ok "gerbang gitlab: basis MR != tujuan -> ditolak" "$rc|$(gok "$out")" '1|0'
ggate_mk 76; echo '[{"old_path":"docs/WORKFLOW.md","new_path":"docs/WORKFLOW.md","new_file":false,"renamed_file":false,"deleted_file":false,"diff":"@@ -1 +1,2 @@\n a\n+b\n"}]' > "$FGFIX/glab-P_merge_requests_76_diffs.json"; out="$(ggate 76 main --auto)"; rc=$?
ok "gerbang gitlab: menyentuh docs/WORKFLOW.md -> ditolak" "$rc|$(gok "$out")" '1|0'
ggate_mk 77; echo '[{"old_path":"src/a_test.go","new_path":"src/a_test.go","new_file":false,"renamed_file":false,"deleted_file":false,"diff":"@@ -1,2 +1 @@\n a\n-b\n"}]' > "$FGFIX/glab-P_merge_requests_77_diffs.json"; out="$(ggate 77 main --auto)"; rc=$?
ok "gerbang gitlab: hapus baris di berkas tes tanpa persetujuan owner -> ditolak" "$rc|$(gok "$out")" '1|0'
ggate_mk 78; echo '[{"old_path":"x.go","new_path":"x.go","new_file":false,"renamed_file":false,"deleted_file":false,"diff":"@@ -0,0 +1 @@\n+AKIAABCDEFGHIJKLMNOP\n"}]' > "$FGFIX/glab-P_merge_requests_78_diffs.json"; out="$(ggate 78 main --auto)"; rc=$?
ok "gerbang gitlab: rahasia di diff -> ditolak (baseline-scan)" "$rc|$(gok "$out")|$(grep -c 'BLOK' <<<"$out")" '1|0|1'
ggate_mk 79; out="$(ggate 79 main)"; rc=$?
ok "gerbang gitlab: mode manual (tanpa --auto) lolos tanpa gh" "$rc|$(gok "$out")|$(grep -c '^gh ' "$CALLS_ALL")" '0|1|0'

G_LABELS='["risk:L2"]' ggate_mk 83; out="$(ggate 83 main --auto)"; rc=$?
ok "gerbang gitlab: risk:L2 tanpa izin sementara -> ditolak" "$rc|$(gok "$out")" '1|0'
ggate_mk 84; echo '[{"old_path":"docs/a.md","new_path":"docs/a.md","new_file":false,"renamed_file":false,"deleted_file":false,"diff":"@@ -1 +1,2 @@\n a\n+b\n"}]' > "$FGFIX/glab-P_merge_requests_84_diffs.json"; out="$(ggate 84 main --auto)"; rc=$?
ok "gerbang gitlab: MR dokumentasi saja lolos tanpa vonis QA dan tanpa CI" "$rc|$(gok "$out")" '0|1'

# review gelombang 2: kelengkapan daftar berkas, diff kosong, diff_refs, bridge, commits, sameRepo
for cc in '"100+"' '"2"' 'null'; do
  ggate_mk 90; jq -c ".changes_count=$cc" "$FGFIX/glab-P_merge_requests_90.json" > "$FG/x" && cp "$FG/x" "$FGFIX/glab-P_merge_requests_90.json"; out="$(ggate 90 main --auto)"; rc=$?
  ok "gerbang gitlab: changes_count $cc != jumlah berkas -> ditolak" "$rc|$(gok "$out")" '1|0'
done
ggate_mk 91; echo '[]' > "$FGFIX/glab-P_merge_requests_91_diffs.json"; jq -c '.changes_count="0"' "$FGFIX/glab-P_merge_requests_91.json" > "$FG/x" && cp "$FG/x" "$FGFIX/glab-P_merge_requests_91.json"; out="$(ggate 91 main --auto)"; rc=$?
ok "gerbang gitlab: daftar diff kosong tidak dianggap dokumentasi saja -> ditolak" "$rc|$(gok "$out")" '1|0'
ggate_mk 92; jq -c '.diff_refs.head_sha="ffffffffffffffffffffffffffffffffffffffff"' "$FGFIX/glab-P_merge_requests_92.json" > "$FG/x" && cp "$FG/x" "$FGFIX/glab-P_merge_requests_92.json"; out="$(ggate 92 main --auto)"; rc=$?
ok "gerbang gitlab: diff_refs.head_sha != head -> ditolak" "$rc|$(gok "$out")" '1|0'
echo '{"x":1}' > "$FGFIX/glab-P_repository_compare.json"; ggate_mk 93; echo '{"x":1}' > "$FGFIX/glab-P_repository_compare.json"; out="$(ggate 93 main --auto)"; rc=$?
ok "forge: forge_behind tanpa .commits -> non-nol; gerbang menolak" "$(GL forge_behind main x >/dev/null 2>&1 && echo ok || echo nz)|$rc|$(gok "$out")" 'nz|1|0'
echo '{"commits":[]}' > "$FGFIX/glab-P_repository_compare.json"
jq -nc '{iid:94,state:"opened",sha:"x",target_branch:"main",source_branch:"b",draft:false,description:"",labels:[],source_project_id:null,target_project_id:null}' > "$FGFIX/glab-P_merge_requests_94.json"
ok "forge: sameRepo false bila id proyek null" "$(GL forge_pr_view 94 | jq -c .sameRepo)" false

# L2 positif: izin sementara dibaca dari WORKFLOW.md cabang tujuan (bukan cabang bawaan) lewat ref refs/heads/integ (stub abaikan query; fixture = isi berkas)
git -C "$FG/gl" branch -q integ
printf '## Temporary grants\n- Grant: scope=merge; risk=L2; branch=integ; expires=%s; note=tes\n' "$(date -u -v+1d +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '+1 day' +%Y-%m-%dT%H:%M:%SZ)" > "$FGFIX/glab-P_repository_files_docs_2FWORKFLOW_md_raw.json"
echo '{"default_branch":"main"}' > "$FGFIX/glab-projects_aic_lab_2Fsub_2Faccentra.json"
G_LABELS='["risk:L2"]' ggate_mk 95; jq -c '.target_branch="integ"' "$FGFIX/glab-P_merge_requests_95.json" > "$FG/x" && cp "$FG/x" "$FGFIX/glab-P_merge_requests_95.json"; : > "$CALLS"; out="$(ggate 95 integ --auto)"; rc=$?
ok "gerbang gitlab: risk:L2 + izin sementara sah di WORKFLOW.md tujuan -> lolos; berkas dibaca via refs/heads" "$rc|$(gok "$out")|$(grep -c 'repository/files/docs%2FWORKFLOW.md/raw?ref=refs%2Fheads%2Finteg' "$CALLS")" '0|1|1'
rm -f "$FGFIX/glab-P_repository_files_docs_2FWORKFLOW_md_raw.json"

# --- Task 5: merge-pr.sh di gitlab ---
MP="$root/scripts/merge-pr.sh"
fgrepo glm - gitlab; git clone -q --bare "$FG/glm" "$FG/glm-origin.git"; git -C "$FG/glm" remote add origin "file://$FG/glm-origin.git"   # origin lokal: --after membuktikan merge commit ada di origin/main
TIP="$(git -C "$FG/glm" rev-parse main)"
mkdir -p "$FG/bin2"; printf '%s\n' '#!/bin/sh' 'case "$*" in "api -X PUT projects/"*"/merge_requests/"*"/merge "*) n="${4%/merge}"; f="$FGFIX/glab-P_merge_requests_${n##*/}.json"; jq ".state=\"merged\"" "$f" > "$f.t" && mv "$f.t" "$f" ;; esac' "exec $FG/bin/glab \"\$@\"" > "$FG/bin2/glab"; chmod +x "$FG/bin2/glab"   # glab yang PUT merge-nya benar-benar mengubah status MR
gmp() { : > "$CALLS_ALL"; ( cd "$FG/glm" && PATH="$FG/bin2:$FG/bin:$PATH" GLAB_SHA_FLAG=1 bash "$MP" "$@" 2>&1 ); }
ggate_mk 80; jq --arg t "$TIP" '.merge_commit_sha=$t' "$FGFIX/glab-P_merge_requests_80.json" > "$FG/x" && cp "$FG/x" "$FGFIX/glab-P_merge_requests_80.json"
out="$(gmp 80 main --branch issue-61)"; rc=$?
ok "merge-pr gitlab: gerbang lolos -> forge_pr_merge dengan sha dari baris ok:, lalu --after" "$rc|$(grep -c "^glab api -X PUT .*/merge_requests/80/merge -f sha=$E40 -f should_remove_source_branch=false\$" "$CALLS_ALL")|$(grep -c '^gh ' "$CALLS_ALL")|$(grep -c '^ok: ' <<<"$out")" '0|1|0|2'
G_NOTE=$'Laporan qa: lulus\nCommit: dddddddddddddddddddddddddddddddddddddddd' ggate_mk 81
out="$(gmp 81 main --branch issue-61)"; rc=$?
ok "merge-pr gitlab: gerbang menolak -> tanpa merge, exit 1, keluaran gerbang dicetak, tanpa panggilan gh (probe kuota)" "$rc|$(grep -cE '^glab mr merge|^glab api -X (PUT|POST)' "$CALLS_ALL")|$(grep -c '^GAGAL:' <<<"$out")|$(grep -c '^gh ' "$CALLS_ALL")" '1|0|1|0'
ggate_mk 82; out="$(GLAB_FAIL=merge_requests/82/notes gmp 82 main --branch issue-61)"; rc=$?
ok "merge-pr gitlab: glab gagal baca -> gagal tertutup, tanpa merge, tanpa jalur lokal" "$rc|$(grep -cE '^glab api -X PUT' "$CALLS_ALL")|$(grep -c 'jalur merge lokal' <<<"$out")" '1|0|0'
fgrepo glq - gitlab; printf 'Forge: gitlab\nQuota mode: local\n' > "$FG/glq/docs/WORKFLOW.md"; git -C "$FG/glq" commit -qam q
out="$( ( cd "$FG/glq" && : > "$CALLS_ALL"; PATH="$FG/bin:$PATH" bash "$MP" 5 main --branch issue-5 2>&1 ) )"; rc=$?
ok "merge-pr gitlab: Quota mode: local tercatat di tujuan -> jalur local-merge.sh (tanpa gerbang/glab/gh)" "$rc|$(grep -c 'GAGAL' <<<"$out")|$(grep -c 'fetch origin' <<<"$out")|$(wc -l < "$CALLS_ALL" | tr -d ' ')" '1|1|1|0'
ok "merge-pr: bentuk argumen tak berubah (pr bukan angka -> exit 64)" "$( (cd "$FG/glm" && bash "$MP" x main >/dev/null 2>&1); echo $?)" 64
