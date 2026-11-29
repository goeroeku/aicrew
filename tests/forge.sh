# Tes lapisan forge (#189): di-source dari tests/run.sh sebelum ringkasan akhir (memakai ok, $fails, $tmp, $root).
export AICREW_LANG=id
FG="$tmp/forge"; mkdir -p "$FG/bin"
FGFIX="$FG/fix"; mkdir -p "$FGFIX"; cp "$root"/tests/fixtures/forge/* "$FGFIX/"; export FGFIX CALLS="$FG/calls" CALLS_ALL="$FG/calls_all"
# stub glab/gh: `api <path>` melayani fixture $FGFIX/<glab|gh>-<kunci>.json (+ -p2.json = halaman 2, digabung seperti --paginate); GLAB_FAIL/GH_FAIL=<potongan path> -> gagal
for t in glab gh; do
  cat > "$FG/bin/$t" <<'EOS'
#!/bin/sh
t="$(basename "$0")"; pre=P; [ "$t" = gh ] && pre=R
[ "$t $1 $2" = "glab auth status" ] && exit "${GLAB_AUTH:-0}"
echo "$t $*" >> "$CALLS_ALL"
[ "$t $1 $2" = "glab mr merge" ] && { case " $* " in *" --help "*) [ "${GLAB_SHA_FLAG:-0}" = 1 ] && echo "      --sha string   merge only if head matches; --auto-merge  Set auto-merge" || echo "      --squash"; exit 0 ;; esac; exit "${MERGE_RC:-0}"; }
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
ok "forge: gitlab notes bentuk" "$(GL forge_notes 7 | jq -cS '.[2]')" "$(fgj '{"body":"Laporan qa: lulus","author":"dev","createdAt":"2026-01-03T00:00:00Z","trusted":true}')"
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
gjob() { echo "$2" > "$FGFIX/glab-P_pipelines_$1_jobs.json"; }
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
out="$(GLAB_SHA_FLAG=1 mg GL forge_pr_merge 31 "$SHA" 2>&1)"; rc=$?
ok "forge: gitlab merge pakai --sha bila ada di help" "$rc|$(grep -c "^glab mr merge 31 --sha $SHA --auto-merge=false\$" "$CALLS_ALL")|$(grep -c '^glab api -X' "$CALLS_ALL")|$(grep -ciE 'squash|auto-merge=true|when' "$CALLS_ALL")" '0|1|0|0'
out="$(GLAB_SHA_FLAG=0 mg GL forge_pr_merge 31 "$SHA" 2>&1)"; rc=$?
ok "forge: gitlab merge tanpa --sha di help -> API PUT dengan sha" "$rc|$(grep -c "^glab api -X PUT projects/aic-lab%2Fsub%2Faccentra/merge_requests/31/merge -f sha=$SHA\$" "$CALLS_ALL")|$(grep -c '^glab mr merge 31' "$CALLS_ALL")|$(grep -ciE 'squash|auto|when' "$CALLS_ALL")" '0|1|0|0'
out="$(MERGE_RC=1 GLAB_SHA_FLAG=0 mg GL forge_pr_merge 31 "$SHA" 2>&1)"; rc=$?
ok "forge: gitlab merge API gagal (409 sha beda) -> exit 1, tanpa panggilan kedua" "$rc|$(grep -c 'gagal' <<<"$out")|$(grep -c '^glab' "$CALLS_ALL")" '1|1|2'
out="$(MERGE_RC=1 GLAB_SHA_FLAG=1 mg GL forge_pr_merge 31 "$SHA" 2>&1)"; rc=$?
ok "forge: gitlab merge --sha gagal -> exit 1, tak ada cadangan longgar" "$rc|$(grep -c '^glab api' "$CALLS_ALL")" '1|0'

# I1: rc 0 dari glab belum bukti merge; baca ulang MR: wajib merged dan sha == pin
mrs() { jq -nc --arg st "$2" --arg s "$3" --argjson n "$1" '{iid:$n,state:$st,sha:$s,target_branch:"main",source_branch:"b",draft:false,description:"",labels:[],source_project_id:5,target_project_id:5}' > "$FGFIX/glab-P_merge_requests_$1.json"; }
mrs 32 opened "$SHA"; mrs 33 merged "$B40"
for f in 0 1; do
  ok "forge: gitlab merge rc 0 tapi MR masih opened (antre) -> exit 1 (sha-flag=$f)" "$(GLAB_SHA_FLAG=$f GL forge_pr_merge 32 "$SHA" >/dev/null 2>&1; echo $?)" 1
  ok "forge: gitlab merge rc 0 tapi merged dengan sha lain -> exit 1 (sha-flag=$f)" "$(GLAB_SHA_FLAG=$f GL forge_pr_merge 33 "$SHA" >/dev/null 2>&1; echo $?)" 1
  ok "forge: gitlab merge merged dengan sha pin -> exit 0 (sha-flag=$f)" "$(GLAB_SHA_FLAG=$f GL forge_pr_merge 31 "$SHA" >/dev/null 2>&1; echo $?)" 0
done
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
