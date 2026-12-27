#!/usr/bin/env bash
# Tes deterministik aicrew, tanpa jaringan dan tanpa kerangka. Pakai: bash tests/run.sh  (exit 1 bila ada yang gagal)
cd "$(dirname "$0")/.." || exit 1
export GIT_AUTHOR_NAME=aicrew-test GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=aicrew-test GIT_COMMITTER_EMAIL=t@example.com
export AICREW_LANG=id   # pesan skrip lama diuji dalam bahasa Indonesia (#64); bawaan Inggris diuji di bagian 3c-35
root="$PWD"; tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT; fails=0
ok() { if [ "$2" = "$3" ]; then echo "ok    $1"; else echo "GAGAL $1 (dapat '$2', harap '$3')"; fails=$((fails+1)); fi; }

# 1. budget.sh: batas iterasi dan gagal (repo git sementara)
git init -q "$tmp/r" && cd "$tmp/r" || exit 1
B="bash $root/scripts/budget.sh"
$B check 2 2 7 >/dev/null; ok "budget: awal boleh lanjut" $? 0
$B iter >/dev/null; $B iter >/dev/null; $B check 2 2 7 >/dev/null; ok "budget: iterasi penuh -> exit 2" $? 2
rm -rf .aicrew; $B fail 7 >/dev/null; $B check 5 2 7 >/dev/null; ok "budget: 1 gagal masih boleh" $? 0
$B fail 7 >/dev/null; $B check 5 2 7 >/dev/null; ok "budget: 2 gagal -> exit 3" $? 3
$B reset 7; $B check 5 2 7 >/dev/null; ok "budget: reset membuka lagi" $? 0
$B bogus >/dev/null 2>&1; ok "budget: perintah asing -> exit 64" $? 64

# 2. pr-merge-check.sh dengan gh palsu (BASE/BODY dari lingkungan)
mkdir "$tmp/bin"; cat > "$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
# gh palsu untuk gerbang: bacaan REST (#113) mengeluarkan hasil SETELAH --jq, seperti gh asli
echo "$*" >> "${CALLS:-/dev/null}"
case "$*" in
  *"/compare/"*) [ -n "${COMPARE_FAIL:-}" ] && exit 1; echo "${BEHIND:-0}" ;;
  *"/check-runs"*) [ -n "${CHECKRUNS_FAIL:-}" ] && exit 1; if [ "${CHECKRUNS+x}" = x ]; then printf '%s\n' "$CHECKRUNS"; else echo '{"name":"tests","status":"completed","conclusion":"success","started_at":"2026-01-01T00:00:00Z","completed_at":"2026-01-01T00:05:00Z"}'; fi ;;
  *"actions/runs"*) [ -n "${RUNS_FAIL:-}" ] && exit 1; echo "${RUNS_PENDING:-0}" ;;
  *"actions/workflows"*) [ -n "${WORKFLOWS_FAIL:-}" ] && exit 1; echo "${WORKFLOWS:-1}" ;;
  "api rate_limit"*) printf '%s %s\n' "${REST_REM:-4000}" "${REST_RESET:-1793490517}" ;;
  *"/pulls/"*"/files"*) [ -n "${FILES_FAIL:-}" ] && exit 1; echo "${FILES_JSON:-[]}" ;;
  *"contents/docs/WORKFLOW.md"*) [ -n "${WF_FAIL:-}" ] && exit 1; printf '%s\n' "${WFTEXT:-}" ;;
  "api repos/o/r") echo '{"default_branch":"main"}' ;;
  "repo view"*) echo o/r ;;
  *v3.diff*) [ -n "${DIFFFAIL:-}" ] && exit 1; [ -n "${DIFFBIG:-}" ] && { echo 'gh: Sorry, the diff exceeded the maximum number of files (300). (HTTP 406)' >&2; exit 1; }; printf '%s\n' "${DIFF:-}" ;;
  "api repos/o/r/pulls/"*) [ -n "${PRFAIL:-}" ] && exit 1; jq -n --arg pra "${PRAUTHOR:-aic}" --arg pat "${PR_AT:-2025-12-31T00:00:00Z}" --arg bsha "${BASESHA:-}" --arg base "${BASE:-}" --arg body "${BODY:-}" --arg head "${HEAD:-abc1234567}" --arg prl "${PRL:-}" --arg st "${PRSTATE:-open}" --arg mc "${MERGECOMMIT:-}" '{user:{login:$pra},created_at:$pat,state:$st,base:{ref:$base,sha:$bsha},head:{sha:$head},body:$body,merged_at:(if $mc=="" then null else "2026-01-01T00:00:00Z" end),merge_commit_sha:(if $mc=="" then null else $mc end),labels:($prl|split("\n")|map(select(.!=""))|map({name:.}))}' ;;
  "api repos/o/r/issues/9/comments"*) [ -n "${COMMFAIL:-}" ] && exit 1; jq -nc --arg a "${COMM:-}" --arg b "${COMM2:-}" --arg x "${ASSOC-OWNER}" --arg y "${ASSOC2-OWNER}" --arg ta "${COMM_AT:-2026-01-01T00:00:00Z}" --arg tb "${COMM2_AT:-2026-01-01T00:00:00Z}" --arg la "${COMM_LOGIN:-aic}" --arg lb "${COMM2_LOGIN:-aic}" '[{body:$a,authorAssociation:($x|if startswith("[") then fromjson else . end),created_at:$ta,login:$la,url:"u1"},{body:$b,authorAssociation:$y,created_at:$tb,login:$lb,url:"u2"}]|map(select(.body!=""))|map(if .authorAssociation=="-" then del(.authorAssociation) else . end)|.[]' ;;
  "api repos/o/r/issues/"*"/comments"*) [ -n "${ICOMM_FAIL:-}" ] && exit 1; if [ -n "${ICOMM:-}" ]; then jq -nc --arg a "$ICOMM" --arg x "${ICOMM_ASSOC-OWNER}" --arg t "${ICOMM_AT:-2026-01-02T00:00:00Z}" --arg u "${ICOMM_UPD:-}" '{body:$a,authorAssociation:$x,created_at:$t,updated_at:(if $u=="" then $t else $u end),login:"aic",url:"iu"}'; fi ;;
  *"issues/"*"/timeline"*) [ -n "${TLFAIL:-}" ] && exit 1; for e in ${TIMELINE:-}; do echo "$e"; done ;;
  "api repos/o/r/issues/"*"--jq .body"*) [ -n "${ISSBODYFAIL:-}" ] && exit 1; v="ISSB_${2##*/}"; printf '%s\n' "${!v:-${ISSB:-}}" ;;
  "api repos/o/r/issues/"*) [ -n "${ISSFAIL:-}" ] && exit 1; v="ISSL_${2##*/}"; printf '%s\n' "${!v:-${ISSL:-}}" ;;
  *closingIssuesReferences*) [ -n "${GQLERR:-}" ] && { echo "boom" >&2; exit 1; }; [ -n "${GQLFAIL:-}" ] && { echo "GraphQL: API rate limit already exceeded for user ID 1." >&2; exit 1; }; for n in ${CLOSING:-}; do echo "$n"; done ;;
esac
EOF
chmod +x "$tmp/bin/gh"; mkdir "$tmp/pmb"; cp "$tmp/bin/gh" "$tmp/pmb/gh"; P="$tmp/bin:$PATH"; M="bash $root/scripts/pr-merge-check.sh"
BASE=integrasi BODY="Closes #1" PATH="$P" $M 9 integrasi >/dev/null; ok "pr-merge: basis benar" $? 0
BASE=main BODY="Closes #1" PATH="$P" $M 9 integrasi >/dev/null; ok "pr-merge: basis salah -> exit 1" $? 1
out="$(BASE=integrasi BODY="Closes #4, #5" PATH="$P" $M 9 integrasi)"
case "$out" in *PERINGATAN*) r=ada ;; *) r=tidak ;; esac; ok "pr-merge: 'Closes #4, #5' diperingatkan" $r ada
out="$(BASE=integrasi BODY=$'Closes #4\nCloses #5' PATH="$P" $M 9 integrasi)"
case "$out" in *PERINGATAN*) r=ada ;; *) r=tidak ;; esac; ok "pr-merge: satu per baris tidak diperingatkan" $r tidak

# 2a. pr-merge-check.sh: gerbang needs-security dan needs-perf (label di issue yang ditutup atau di PR; laporan terikat head PR)
g() { env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 "$@" PATH="$P" bash "$root/scripts/pr-merge-check.sh" 9 integrasi >/dev/null; }
RP=$'Laporan perf: lulus\nAngka sebelum/sesudah: 120/45 fsync/s\nTuning: tidak ada\nCommit: abc1234'
RS=$'Laporan security: lulus\nCommit: abc1234'
g ISSL=needs-security; ok "security: issue sensitif tanpa laporan -> exit 1" $? 1
g PRL=needs-security; ok "security: PR berlabel tanpa laporan -> exit 1" $? 1
g ISSL=needs-security COMM=$'Laporan security: gagal\nCommit: abc1234'; ok "security: laporan gagal -> exit 1" $? 1
g ISSL=needs-security COMM=$'Laporan security: lulus\nCommit: def4567'; ok "security: laporan untuk commit lama -> exit 1" $? 1
g ISSL=needs-security COMM="Laporan security: lulus"; ok "security: lulus tanpa baris Commit -> exit 1" $? 1
g ISSL=needs-security COMM="$RS"; ok "security: laporan lulus untuk head -> exit 0" $? 0
g ISSL=role:qa; ok "gerbang: issue biasa tidak ditahan" $? 0
g ISSL=needs-perf; ok "perf: issue sensitif tanpa laporan -> exit 1" $? 1
g PRL=needs-perf; ok "perf: PR berlabel tanpa laporan -> exit 1" $? 1
g ISSL=needs-perf COMM=$'Laporan perf: lulus\nTuning: tidak ada\nCommit: abc1234'; ok "perf: tanpa baris Angka -> exit 1" $? 1
g ISSL=needs-perf COMM=$'Laporan perf: lulus\nAngka sebelum/sesudah: n/a\nTuning: tidak ada\nCommit: abc1234'; ok "perf: Angka tanpa digit -> exit 1" $? 1
g ISSL=needs-perf COMM=$'Laporan perf: lulus\nAngka sebelum/sesudah: 120/45\nCommit: abc1234'; ok "perf: tanpa baris Tuning -> exit 1" $? 1
g ISSL=needs-perf COMM="${RP/abc1234/def4567}"; ok "perf: laporan untuk commit lama -> exit 1" $? 1
g ISSL=needs-perf COMM=$'> Laporan perf: lulus\n> Angka sebelum/sesudah: 120/45\n> Tuning: tidak ada\n> Commit: abc1234'; ok "perf: laporan dalam kutipan -> exit 1" $? 1
g ISSL=needs-perf COMM="${RP/lulus/gagal}"; ok "perf: laporan gagal -> exit 1" $? 1
g ISSL=needs-perf COMM="${RP/abc1234/def4567}" COMM2=$'Catatan\nCommit: abc1234'; ok "perf: bagian laporan tersebar di komentar berbeda -> exit 1" $? 1
g ISSL=needs-perf COMM="$RP"; ok "perf: laporan lengkap untuk head -> exit 0" $? 0
g BODY="Closes #1, #2" ISSL_1=role:qa ISSL_2=needs-perf; ok "gerbang: 'Closes #1, #2' dengan #2 sensitif -> exit 1" $? 1
g BODY="Closes #1, #2" ISSL_1=role:qa ISSL_2=needs-perf COMM="$RP"; ok "gerbang: #2 sensitif dengan laporan -> exit 0" $? 0
g ISSL=needs-perf COMM="Pengecualian disetujui owner (perf): fixture pemindai (Commit: abc1234)"; ok "waiver: perf dengan waiver untuk head -> exit 0" $? 0
g ISSL=needs-perf COMM="Pengecualian disetujui owner (perf): fixture pemindai (Commit: def4567)"; ok "waiver: sha lama -> exit 1" $? 1
g ISSL=needs-security COMM="Pengecualian disetujui owner (perf): coba (Commit: abc1234)"; ok "waiver: tidak berlaku untuk security -> exit 1" $? 1
g ISSL=needs-perf ISSFAIL=1; ok "gerbang: label issue tak terbaca -> exit 1 (fail-closed)" $? 1

# 2e. baseline-scan.sh (fixture rahasia dipecah dengan '' agar diff repo ini tidak memicu pemindainya sendiri) (diff dari stdin) dan integrasinya di pr-merge-check.sh
BS="bash $root/scripts/baseline-scan.sh"; : > "$tmp/empty.txt"; echo "bump github.com/foo/bar, left-pad dan postgres" > "$tmp/mentioned.txt"
D() { printf 'diff --git a/%s b/%s\n--- /dev/null\n+++ b/%s\n@@ -0,0 +1 @@\n%s\n' "$1" "$1" "$1" "$2"; }
sc() { out="$(printf '%s\n' "$1" | $BS --body "${3:-$tmp/empty.txt}" --perf-labeled "${2:-0}" 2>&1)"; rc=$?; }
has() { case "$out" in *"$1"*) echo ada ;; *) echo tidak ;; esac; }
sc "$(D app.go '+k = "AKI''AABCDEFGHIJKLMNOP"')"; ok "scan: kunci AWS -> exit 1" $rc 1; ok "scan: nilai rahasia tidak dicetak" "$(has AKI''AABCDEFGHIJKLMNOP)" tidak; ok "scan: BLOK menyebut berkas" "$(has 'BLOK')" ada
sc "$(D k.pem '+-----BEGIN RSA PRIV''ATE KEY-----')"; ok "scan: kunci privat -> exit 1" $rc 1
sc "$(D cfg.go '+pass''word = "supersecretvalue123"')"; ok "scan: password literal -> exit 1" $rc 1
sc "$(D .env '+X=1')"; ok "scan: berkas .env -> exit 1" $rc 1
sc "$(D .env.example '+X=1')"; ok "scan: .env.example lolos" $rc 0
sc "$(D a.go '-pass''word = "supersecretvalue123"')"; ok "scan: baris yang dihapus tidak dihitung" $rc 0
sc "$(D scripts/a.sh '+sync || true')"; ok "scan: sync || true -> peringatan, exit 0" $rc 0; ok "scan: sync || true bertanda PERINGATAN" "$(has PERINGATAN)" ada
DH() { printf 'diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n@@ -10,2 +20,3 @@\n ctx1\n%s\n ctx2\n' "$1" "$1" "$1" "$1" "$2"; }
sc "$(DH scripts/a.sh '+sync || true')"; ok "scan: peringatan '|| true' menyebut berkas dan nomor baris (berkas:21)" "$(has 'scripts/a.sh:21')" ada
sc "$(DH scripts/a.sh '+pass''word = abcdefghijklmnopqrstu')"; ok "scan: peringatan nilai mirip kredensial menyebut berkas:baris" "$(has 'scripts/a.sh:21')" ada
sc "$(D go.mod $'+\tgithub.com/foo/bar v1.2.3')"; ok "scan: dependensi go.mod tak disebut -> PERINGATAN" "$(has github.com/foo/bar)" ada
sc "$(D go.mod $'+\tgithub.com/foo/bar v1.2.3')" 0 "$tmp/mentioned.txt"; ok "scan: dependensi disebut di badan PR -> tanpa peringatan" "$(has PERINGATAN)" tidak
BUMP() { printf 'diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n@@ -1 +1 @@\n-%s\n+%s\n' "$1" "$1" "$1" "$1" "$2" "$3"; }
sc "$(BUMP go.mod $'\tgithub.com/foo/bar v1.2.2' $'\tgithub.com/foo/bar v1.2.3')"; ok "scan: kenaikan versi go.mod bukan dependensi baru" "$rc:$(has github.com/foo/bar)" "0:tidak"
sc "$(BUMP package.json '    "left-pad": "^1.2.0"' '    "left-pad": "^1.3.0"')"; ok "scan: kenaikan versi package.json bukan dependensi baru" "$rc:$(has left-pad)" "0:tidak"
sc "$(BUMP Dockerfile 'FROM golang:1.26-alpine' 'FROM golang:1.27-alpine')"; ok "scan: kenaikan tag image bukan dependensi baru" "$(has 'dependensi baru')" tidak
sc "$(D package.json '+    "left-pad": "^1.3.0"')"; ok "scan: dependensi package.json tak disebut -> PERINGATAN" "$(has left-pad)" ada
sc "$(D Dockerfile '+FROM postgres:16')"; ok "scan: FROM image baru -> PERINGATAN" "$(has postgres)" ada
sc "$(D db/migrations/001.sql '+create table x(id int);')" 0; ok "scan: migrasi tanpa needs-perf -> PERINGATAN needs-perf" "$(has needs-perf)" ada
sc "$(D db/migrations/001.sql '+create table x(id int);')" 1; ok "scan: migrasi dengan needs-perf -> tanpa peringatan" "$(has needs-perf)" tidak
sc "$(D redis.conf '+save 60 10000')" 0; ok "scan: redis.conf tanpa needs-perf -> PERINGATAN" "$(has needs-perf)" ada
sc "$(D README.md '+halo')"; ok "scan: diff bersih -> exit 0 tanpa keluaran" "$rc:$out" "0:"
g DIFF="$(D app.go '+k = "AKI''AABCDEFGHIJKLMNOP"')"; ok "merge: rahasia di diff tanpa waiver -> exit 1" $? 1
g DIFF="$(D app.go '+k = "AKI''AABCDEFGHIJKLMNOP"')" COMM="Pengecualian disetujui owner (rahasia): fixture (Commit: abc1234)"; ok "merge: rahasia dengan waiver untuk head -> exit 0" $? 0
g DIFF="$(D app.go '+k = "AKI''AABCDEFGHIJKLMNOP"')" COMM="Pengecualian disetujui owner (rahasia): fixture (Commit: def4567)"; ok "merge: rahasia dengan waiver commit lama -> exit 1" $? 1
g DIFFFAIL=1; ok "merge: gh pr diff gagal -> exit 1 (fail-closed)" $? 1
# diff di atas 300 berkas: GitHub menolak, gerbang membaca diff tiga-titik yang sama dari git lokal, terkunci pada SHA PR
lr="$tmp/bigdiff"; git init -q "$lr"; (cd "$lr" && echo a > a.txt && git add a.txt && git commit -qm base)
lb="$(git -C "$lr" rev-parse HEAD)"
(cd "$lr" && git checkout -qb clean && echo halo > b.txt && git add b.txt && git commit -qm clean); lc="$(git -C "$lr" rev-parse HEAD)"
(cd "$lr" && git checkout -qb dirty "$lb" && printf 'k = "%s"\n' "AKI""AABCDEFGHIJKLMNOP" > c.go && git add c.go && git commit -qm dirty); ld="$(git -C "$lr" rev-parse HEAD)"
gl() { (cd "$lr" && env BASE=integrasi BODY="Closes #1" DIFFBIG=1 BASESHA="$lb" "$@" PATH="$P" bash "$root/scripts/pr-merge-check.sh" 9 integrasi >/dev/null 2>&1); }
gl HEAD="$lc"; ok "merge: diff >300 berkas, diff lokal bersih -> exit 0" $? 0
gl HEAD="$ld"; ok "merge: diff >300 berkas, rahasia di diff lokal -> exit 1" $? 1
gl HEAD=0123456789abcdef0123456789abcdef01234567; ok "merge: diff >300 berkas, head tak ada di lokal -> exit 1" $? 1
gl HEAD="$lc" BASESHA=; ok "merge: diff >300 berkas, base.sha kosong -> exit 1" $? 1
(cd "$lr" && env BASE=integrasi BODY="Closes #1" DIFFBIG=1 BASESHA="$lb" HEAD="$lc" PATH="$P" bash "$root/scripts/pr-merge-check.sh" 9 integrasi 2>&1) | grep -q 'git lokal'; ok "merge: diff >300 berkas, sumber diff lokal disebut" $? 0
g DIFF="$(D scripts/a.sh '+sync || true')"; ok "merge: hanya peringatan -> exit 0" $? 0

# 2f. perbaikan hasil review menyeluruh
SEC='+k = "AKI''AABCDEFGHIJKLMNOP"'
g BODY="Closes: #2" ISSL_1=role:qa ISSL_2=needs-perf; ok "review#1: 'Closes: #2' (titik dua) dengan #2 sensitif -> exit 1" $? 1
g BODY="Fixes https://github.com/o/r/issues/2" CLOSING=2 ISSL_2=needs-perf; ok "review#1: issue dari closingIssuesReferences (URL) sensitif -> exit 1" $? 1
g BODY="Resolves owner/repo#2" CLOSING=2 ISSL_2=needs-perf COMM="$RP"; ok "review#1: closingIssuesReferences sensitif dengan laporan -> exit 0" $? 0
g ISSL=needs-perf DIFF="$(D app.go "$SEC")" COMM="Pengecualian disetujui owner (perf): perf tak terukur (Commit: abc1234)"; ok "review#2: waiver perf tidak menutup rahasia -> exit 1" $? 1
g ISSL=needs-perf COMM="Pengecualian disetujui owner (rahasia): fixture (Commit: abc1234)"; ok "review#2: waiver rahasia tidak menutup perf -> exit 1" $? 1
g DIFF="$(D app.go "$SEC")" COMM="Pengecualian disetujui owner (rahasia): fixture (Commit: abc1234)"; ok "review#2: waiver rahasia menutup rahasia -> exit 0" $? 0
printf 'diff --git a/x.go b/x.go\n--- a/x.go\n+++ b/x.go\n@@ -0,0 +1,2 @@\n+++ \n%s\n' "$SEC" > "$tmp/trick.diff"; out="$($BS --body "$tmp/empty.txt" --perf-labeled 0 < "$tmp/trick.diff" 2>&1)"; ok "review#3: baris tambahan '++ ' tidak mematikan pemindai -> exit 1" $? 1
printf 'diff --git a/r.env b/r.env\n--- /dev/null\n+++ "b/r\\303\\251gl\\303\\251/.env"\n@@ -0,0 +1 @@\n+X=1\n' | $BS --body "$tmp/empty.txt" --perf-labeled 0 >/dev/null 2>&1; ok "review#4: .env dengan path non-ASCII (dikutip git) -> exit 1" $? 1
sc "$(D 'dir dengan spasi/.env' '+X=1')"; ok "review#4: .env pada path berspasi -> exit 1" $rc 1
sc "$(D conf.json '+  "api''_key": "sk''_live_abcdefghijklmnop",')"; ok "review#5: JSON \"api_key\": \"...\" -> exit 1" $rc 1
sc "$(D main.go '+	tok''en := "abcdefghijklmnop12"')"; ok "review#5: Go token := \"...\" -> exit 1" $rc 1
sc "$(D ci.sh '+export T=github''_pat_11ABCDEFG0abcdefghijkl_mnopqrstuv')"; ok "review#5: github_pat_ -> exit 1" $rc 1
sc "$(D ci.sh '+export S=xo''xb-1234567890-abcdefghijkl')"; ok "review#5: token Slack xoxb- -> exit 1" $rc 1
sc "$(D app.yml '+password: hunter2hunter2hunter2')"; ok "review#5: YAML password polos -> PERINGATAN, exit 0" "$rc:$(has PERINGATAN)" "0:ada"
g ISSL=needs-perf COMM="$RP" COMM2=$'Laporan perf: gagal\nCommit: abc1234'; ok "review#8: gagal susulan untuk head yang sama -> exit 1" $? 1
g ISSL=needs-perf COMM=$'Laporan perf: gagal\nCommit: abc1234' COMM2="$RP"; ok "review#8: lulus susulan setelah gagal -> exit 0" $? 0
g ISSL=needs-perf COMM=$'Laporan perf: gagal\nLaporan perf: lulus\nAngka sebelum/sesudah: 1/2\nTuning: tidak ada\nCommit: abc1234'; ok "review#8: satu komentar memuat gagal dan lulus -> exit 1" $? 1
out="$(env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 PATH="$P" bash "$root/scripts/pr-merge-check.sh" 9 integrasi 2>&1)"; case "$out" in *"--match-head-commit abc1234567"*) r=ada ;; *) r=tidak ;; esac; ok "review#9: keluaran menyebut --match-head-commit <head>" $r ada
grep -q 'match-head-commit' "$root/skills/orchestrate/SKILL.md"; ok "review#9: orchestrate mewajibkan --match-head-commit" $? 0

g ISSL=needs-perf COMM="Pengecualian disetujui owner (perf):  (Commit: abc1234)"; ok "minor#7: waiver tanpa alasan -> exit 1" $? 1
g ISSL=Needs-Perf; ok "minor#10: label Needs-Perf (beda huruf) tanpa laporan -> exit 1" $? 1
g PRL=NEEDS-SECURITY; ok "minor#10: label NEEDS-SECURITY di PR tanpa laporan -> exit 1" $? 1

# 2b. budget total, resume.sh, autopilot.sh (gh dan claude palsu)
cd "$tmp/r" || exit 1; rm -rf .aicrew
$B iter >/dev/null; $B iter >/dev/null; $B newrun; $B check 5 2 "" 2 >/dev/null; ok "budget: newrun nol-kan putaran, total tetap -> exit 4" $? 4
$B check 5 2 "" 9 >/dev/null; ok "budget: total di bawah batas -> exit 0" $? 0
F="$tmp/fake"; mkdir -p "$F"; export FAKE="$F"
cat > "$tmp/bin/gh" <<'EOF'
#!/usr/bin/env bash
[ -n "${GHFAIL:-}" ] && exit 1
echo "$*" >> "$FAKE/calls"
c="$1 $2"; q=""; head=""; st=""; prev=""
for a in "$@"; do [ "$prev" = -q ] && q="$a"; [ "$prev" = --head ] && head="$a"; [ "$prev" = --state ] && st="$a"; prev="$a"; done
if [ "$c" = "pr list" ]; then data="$(cat "$FAKE/pr.json" 2>/dev/null || echo '[]')"
  [ -n "$head" ] && data="$(jq --arg h "$head" '[.[]|select(.head==$h)]' <<<"$data")"
else data="$(cat "$FAKE/issues.json")"; [ "$st" = open ] && data="$(jq '[.[]|select(.state=="OPEN")]' <<<"$data")"; fi
if [ -n "$q" ]; then jq -r "$q" <<<"$data"; else echo "$data"; fi
EOF
cat > "$tmp/bin/claude" <<'EOF'
#!/usr/bin/env bash
n=$(( $(cat "$FAKE/n" 2>/dev/null || echo 0) + 1 )); echo $n > "$FAKE/n"
case "$(sed -n "${n}p" "$FAKE/script")" in
  limit) echo "Claude usage limit reached. Your limit will reset at 5pm."; exit 1 ;;
  neg) printf 'Round summary\n- reviewed issue 1\n- waited for QA\n- no PR changes\n- budget ok\nNo agent hit a usage limit, and I created no new issues.\n'; exit 0 ;;
  short0) echo "Claude usage limit reached. Your limit will reset at 5pm."; exit 0 ;;
  close) jq 'map(.state="CLOSED")' "$FAKE/issues.json" > "$FAKE/i2" && mv "$FAKE/i2" "$FAKE/issues.json"; echo ok ;;
  fail) echo boom; exit 1 ;;
  *) echo noop ;;
esac
EOF
chmod +x "$tmp/bin/gh" "$tmp/bin/claude"
AP="bash $root/scripts/autopilot.sh --sleep 0"
run_ap() { printf '%s\n' "$2" > "$F/script"; rm -f "$F/n"; echo "$1" > "$F/issues.json"; rm -rf .aicrew
  PATH="$P" AICREW_CAFF=1 AICREW_ERR_SLEEP=0 AICREW_CLAUDE=claude $AP "${@:3}" >/dev/null 2>&1; }
OPEN='[{"number":1,"state":"OPEN","labels":[{"name":"role:qa"}]}]'
run_ap "$OPEN" "close"; ok "autopilot: semua issue selesai -> exit 0" $? 0
run_ap "$OPEN" $'limit\nlimit\nlimit\nclose'; r=$?; ok "autopilot: tiga limit beruntun lalu lanjut -> exit 0" $r 0; ok "autopilot: claude dipanggil 4 kali" "$(cat $F/n)" 4
run_ap "$OPEN" $'noop\nnoop\nnoop\nnoop' --stuck 3; ok "autopilot: tanpa kemajuan -> exit 2" $? 2
run_ap "$OPEN" $'fail\nfail\nfail\nfail'; ok "autopilot: 3 gagal beruntun -> exit 1" $? 1
run_ap '[{"number":1,"state":"OPEN","labels":[{"name":"needs-principal"}]}]' "close"; r=$?; ok "autopilot: hanya needs-principal -> exit 3" $r 3; ok "autopilot: claude tidak dipanggil" "$(cat $F/n 2>/dev/null || echo 0)" 0
run_ap '[{"number":1,"state":"OPEN","labels":[{"name":"di-integrasi"}]},{"number":2,"state":"OPEN","labels":[{"name":"di-integrasi"}]}]' "close"; r=$?; ok "autopilot: issue di-integrasi dianggap selesai -> exit 0" $r 0; ok "autopilot: claude tidak dipanggil (di-integrasi)" "$(cat $F/n 2>/dev/null || echo 0)" 0
run_ap '[{"number":1,"state":"OPEN","labels":[{"name":"di-integrasi"}]},{"number":2,"state":"OPEN","labels":[{"name":"role:qa"}]}]' $'close'; ok "autopilot: sisa satu issue biasa tetap dikerjakan" "$(cat $F/n)" 1
# #18: total kumulatif antar-jalan harus disebut di pesan berhenti; --reset-total memulai dari nol
rm -rf .aicrew; mkdir -p .aicrew; echo 50 > .aicrew/total
printf 'noop\n' > "$F/script"; rm -f "$F/n"; echo "$OPEN" > "$F/issues.json"
o18="$(PATH="$P" AICREW_CAFF=1 AICREW_CLAUDE=claude $AP --max-total 20 2>&1)"; r=$?
ok "autopilot #18: total awal 50 > --max-total 20 -> exit 4" $r 4
ok "autopilot #18: pesan menyebut 50 dan 20" "$(grep -c 'total 50 >= 20 (--max-total)' <<<"$o18")" 1
printf 'close\n' > "$F/script"; rm -f "$F/n"; echo "$OPEN" > "$F/issues.json"
PATH="$P" AICREW_CAFF=1 AICREW_CLAUDE=claude $AP --max-total 20 --reset-total >/dev/null 2>&1; ok "autopilot #18: --reset-total memulai dari nol -> exit 0" $? 0
# 2b1. #24: laporan normal panjang yang memuat kata limit (rc=0) bukan limit; limit sungguhan menunda; rc tercatat; keluaran mencurigakan diarsipkan
APO() { printf '%s\n' "$1" > "$F/script"; rm -f "$F/n"; echo "$OPEN" > "$F/issues.json"; rm -rf .aicrew; PATH="$P" AICREW_CAFF=1 AICREW_ERR_SLEEP=0 AICREW_CLAUDE=claude $AP 2>&1; }
out="$(APO $'neg\nclose')"; rc=$?
ok "autopilot #24: laporan panjang berisi 'No agent hit a usage limit' dengan rc=0 -> bukan limit, dicatat dianggap normal" "$rc|$(grep -c 'kena limit' <<<"$out")|$(grep -c 'dianggap normal' <<<"$out")" '0|0|1'
ok "autopilot #24: rc tercatat tiap putaran di autopilot.log" "$(grep -c 'putaran 1: rc=0' .aicrew/autopilot.log)|$(grep -c 'putaran 2: rc=0' .aicrew/autopilot.log)" '1|1'
ok "autopilot #24: keluaran yang menyebut limit diarsipkan (round-<run>-1-rc0.log), putaran biasa tidak" "$(ls .aicrew/archive 2>/dev/null | grep -c -- '-1-rc0.log$')|$(ls .aicrew/archive 2>/dev/null | grep -c -- '-2-rc')" '1|0'
out="$(APO $'limit\nclose')"; rc=$?
ok "autopilot #24: limit sungguhan (rc!=0 + teks) tetap memicu tunggu dan diarsipkan dengan rc-nya" "$rc|$(grep -c 'kena limit' <<<"$out")|$(grep -c 'dianggap normal' <<<"$out")|$(ls .aicrew/archive | grep -c -- '-1-rc1.log$')" '0|1|0|1'
out="$(APO $'short0\nclose')"; rc=$?
ok "autopilot #24: keluaran limit pendek dengan rc=0 (bug API yang dilaporkan) tetap dianggap limit" "$rc|$(grep -c 'kena limit' <<<"$out")" '0|1'
# 2b2. autopilot menunggu owner (merge/keputusan): polling murah tanpa claude, merge terdeteksi otomatis, tahan restart, notifikasi tidak berulang
printf '#!/usr/bin/env bash\necho "$*" >> "$FAKE/curl.calls"\n' > "$tmp/bin/curl"; chmod +x "$tmp/bin/curl"
WI='[{"number":1,"state":"OPEN","labels":[{"name":"in-review"}]}]'; echo '[{"number":7,"state":"OPEN","head":"issue-1"}]' > "$F/pr.json"
export AICREW_TG_TOKEN=t AICREW_TG_CHAT=c; : > "$F/curl.calls"
run_ap "$WI" $'noop\nnoop\nnoop' --wait 1 --wait-max 3; ok "menunggu: PR terbuka tanpa perubahan -> exit 3 (bukan buntu exit 2)" $? 3
ok "menunggu: claude hanya satu putaran (tidak membakar token)" "$(cat $F/n)" 1
n1=$(wc -l < "$F/curl.calls" | tr -d ' '); ok "menunggu: notifikasi mulai-menunggu dan batas-tunggu (2 pesan)" "$n1" 2
n=$(cat "$F/n"); PATH="$P" AICREW_CAFF=1 AICREW_CLAUDE=claude $AP --wait 1 --wait-max 2 >/dev/null 2>&1; r=$?
ok "menunggu: restart langsung menunggu/berhenti, exit 3" $r 3; ok "menunggu: restart tidak memanggil claude lagi" "$(cat $F/n)" "$n"
ok "menunggu: restart tidak mengirim notifikasi ulang" "$(wc -l < $F/curl.calls | tr -d ' ')" "$n1"
printf 'noop\nclose\n' > "$F/script"; rm -f "$F/n"; echo "$WI" > "$F/issues.json"; echo '[{"number":7,"state":"OPEN","head":"issue-1"}]' > "$F/pr.json"; rm -rf .aicrew
PATH="$P" AICREW_CAFF=1 AICREW_ERR_SLEEP=0 AICREW_CLAUDE=claude $AP --wait 1 --wait-max 30 >/dev/null 2>&1 & bg=$!
sleep 4; echo '[{"number":7,"state":"MERGED","head":"issue-1"}]' > "$F/pr.json"; wait $bg; r=$?
ok "menunggu: merge oleh owner terdeteksi otomatis, lanjut sampai selesai -> exit 0" $r 0; ok "menunggu: dua putaran claude (sebelum menunggu dan setelah merge)" "$(cat $F/n)" 2
echo '[]' > "$F/pr.json"; : > "$F/curl.calls"; PI='[{"number":1,"state":"OPEN","labels":[{"name":"needs-principal"}]}]'
run_ap "$PI" close; ok "needs-principal saja -> exit 3" $? 3
echo "$PI" > "$F/issues.json"; PATH="$P" AICREW_CAFF=1 AICREW_CLAUDE=claude $AP >/dev/null 2>&1; ok "needs-principal: tick berulang tidak mengirim notifikasi ulang" "$(wc -l < $F/curl.calls | tr -d ' ')" 1
run_ap "$OPEN" $'noop\nnoop\nnoop\nnoop' --stuck 3; ok "menunggu: issue tanpa PR tetap dihitung buntu -> exit 2" $? 2
unset AICREW_TG_TOKEN AICREW_TG_CHAT; rm -f "$F/pr.json"
if command -v caffeinate >/dev/null 2>&1; then printf 'close\n' > "$F/script"; rm -f "$F/n"; echo "$OPEN" > "$F/issues.json"; rm -rf .aicrew
  PATH="$P" AICREW_CLAUDE=claude bash "$root/scripts/autopilot.sh" >/dev/null 2>&1; ok "autopilot: jalur caffeinate (tanpa AICREW_CAFF) -> exit 0" $? 0; fi
git init -q "$tmp/rs" && cd "$tmp/rs" && git commit -q --allow-empty -m x && git branch issue-12
echo '[{"number":10,"state":"OPEN","labels":[{"name":"in-progress"}]},{"number":11,"state":"OPEN","labels":[{"name":"in-review"}]},{"number":12,"state":"OPEN","labels":[{"name":"in-progress"}]},{"number":13,"state":"OPEN","labels":[{"name":"in-progress"}]},{"number":14,"state":"OPEN","labels":[{"name":"role:qa"}]}]' > "$F/issues.json"
echo '[{"number":20,"state":"MERGED","head":"issue-10"},{"number":21,"state":"OPEN","head":"issue-11"}]' > "$F/pr.json"
got="$(PATH="$P" bash $root/scripts/resume.sh | cut -f1,2 | tr '\t\n' '::')"
ok "resume: klasifikasi dari fakta (nama Inggris di kolom 2)" "$got" "10:finish-merge:11:continue-pr:12:check-branch:13:requeue:"
ok "resume: nama lama tetap di kolom 4 (alias usang)" "$(PATH="$P" bash $root/scripts/resume.sh | cut -f1,4 | tr '\t\n' '::')" "10:selesaikan-merge:11:lanjut-pr:12:periksa-cabang:13:antre-ulang:"
ok "resume: kolom 3 detail tetap (PR #20)" "$(PATH="$P" bash $root/scripts/resume.sh | awk -F'\t' '$1==10{print $3}')" "PR #20"
rm -f "$F/pr.json"; cd "$root" || exit 1

# 2d. release-report.sh (gh palsu)
git init -q "$tmp/rr" && cd "$tmp/rr" && git commit -q --allow-empty -m x && git branch -M main && git branch integ && mkdir docs && echo "3. Cabang integrasi: integ." > docs/WORKFLOW.md
RR="bash $root/scripts/release-report.sh --out $tmp/rr.md"; OKPR='[{"number":5,"state":"MERGED","baseRefName":"integ","comments":[{"body":"**Bukti selesai** ok"}]}]'
OKI='[{"number":1,"title":"a","state":"CLOSED","labels":[{"name":"di-integrasi"}]}]'
rr() { echo "$1" > "$F/issues.json"; echo "$2" > "$F/pr.json"; rm -f "$F/calls"; shift 2; PATH="$P" $RR "$@" >/dev/null 2>&1; }
rr "$OKI" "$OKPR" --test-cmd true; ok "release: semua fakta lengkap -> SIAP (exit 0), titik di nama cabang dibuang" $? 0
rr "$OKI" "$OKPR" --test-cmd true --buka-pr --dry-run; r=$?; ok "release: dry-run tidak membuka PR" "$(grep -c 'pr create' "$F/calls" 2>/dev/null || true)" 0
rr "$OKI" "$OKPR" --test-cmd true --buka-pr; ok "release: --buka-pr tanpa dry-run membuka PR" "$(grep -c 'pr create' "$F/calls")" 1
rr "$OKI" '[{"number":5,"state":"MERGED","baseRefName":"integ","comments":[]}]' --test-cmd true; ok "release: PR tanpa komentar bukti -> BELUM SIAP" $? 1
rr '[{"number":1,"title":"a","state":"OPEN","labels":[]}]' "$OKPR" --test-cmd true; ok "release: issue terbuka belum di-integrasi -> BELUM SIAP" $? 1
rr '[{"number":1,"title":"a","state":"OPEN","labels":[{"name":"needs-principal"},{"name":"di-integrasi"}]}]' "$OKPR" --test-cmd true; ok "release: needs-principal menunggu -> BELUM SIAP" $? 1
rr "$OKI" "$OKPR" --test-cmd false; ok "release: suite gagal -> BELUM SIAP" $? 1
rr "$OKI" "$OKPR"; ok "release: suite tidak dijalankan -> BELUM SIAP" $? 1
rr "$OKI" "$OKPR" --buka-pr --test-cmd false; ok "release: BELUM SIAP tidak membuka PR" "$(grep -c 'pr create' "$F/calls" 2>/dev/null || true)" 0
# 2d2. release-report.sh: PR berlabel needs-perf/needs-security wajib punya laporan lulus; jejak audit dan waiver tercetak
PP='"number":5,"title":"jalur tulis","state":"MERGED","baseRefName":"integ","body":"Closes #1"'; BE='{"body":"**Bukti selesai** ok"}'
LP='{"body":"Laporan perf: lulus\nAngka sebelum/sesudah: 120/45 fsync/s\nTuning: shared_buffers=2GB, alasan cache, rollback reload\nCommit: abc1234"}'
LS='{"body":"Laporan security: lulus\nCommit: abc1234"}'; WV='{"body":"Pengecualian disetujui owner (perf): fixture (Commit: abc1234)"}'
IP='[{"number":1,"title":"a","state":"CLOSED","labels":[{"name":"di-integrasi"},{"name":"needs-perf"}]}]'
IS='[{"number":1,"title":"a","state":"CLOSED","labels":[{"name":"di-integrasi"},{"name":"needs-security"}]}]'
rr "$IP" "[{$PP,\"labels\":[],\"comments\":[$BE]}]" --test-cmd true; ok "release: needs-perf (via issue) tanpa laporan -> BELUM SIAP" $? 1
rr "$IP" "[{$PP,\"labels\":[],\"comments\":[$BE,$LP]}]" --test-cmd true; ok "release: needs-perf dengan laporan lulus -> SIAP" $? 0
grep -q 'Jejak audit' "$tmp/rr.md" && grep -q '#5' "$tmp/rr.md" && grep -q 'shared_buffers=2GB' "$tmp/rr.md"; ok "release: jejak audit memuat PR dan baris Tuning" $? 0
rr "$IP" "[{$PP,\"labels\":[],\"comments\":[$BE,$WV]}]" --test-cmd true; ok "release: needs-perf dengan waiver -> SIAP" $? 0
grep -q 'Pengecualian owner' "$tmp/rr.md" && grep -q 'fixture' "$tmp/rr.md"; ok "release: waiver tercetak di bagian tersendiri" $? 0
rr "$IS" "[{$PP,\"labels\":[],\"comments\":[$BE]}]" --test-cmd true; ok "release: needs-security tanpa laporan -> BELUM SIAP" $? 1
rr "$IS" "[{$PP,\"labels\":[],\"comments\":[$BE,$LS]}]" --test-cmd true; ok "release: needs-security dengan laporan lulus -> SIAP" $? 0
rr "$IS" "[{$PP,\"labels\":[],\"comments\":[$BE,$WV]}]" --test-cmd true; ok "release: waiver tidak menolong needs-security -> BELUM SIAP" $? 1
rr "$OKI" "[{$PP,\"labels\":[{\"name\":\"needs-security\"}],\"comments\":[$BE]}]" --test-cmd true; ok "release: label langsung di PR tanpa laporan -> BELUM SIAP" $? 1
GHFAIL=1 rr "$OKI" "$OKPR" --test-cmd true; ok "release: gh gagal -> BELUM SIAP (fail-closed)" $? 1
rr "$OKI" "$OKPR" --test-cmd true; grep -q 'uji beban' "$tmp/rr.md"; ok "release: daftar periksa bawaan memuat uji beban dan hardening" $? 0
# 2f2. hasil review: sisi release-report
PW='{"body":"Pengecualian disetujui owner (rahasia): fx (Commit: abc1234)"}'
rr "$OKI" "[{\"number\":5,\"title\":\"t\",\"state\":\"MERGED\",\"baseRefName\":\"integ\",\"labels\":[],\"comments\":[$BE,$PW]}]" --test-cmd true; r=$?; grep -q 'Pengecualian owner' "$tmp/rr.md" && grep -q 'fx' "$tmp/rr.md"; ok "review#6: waiver rahasia pada PR tanpa label tercetak di laporan rilis" "$r:$?" "0:0"
rr "$OKI" "[{\"number\":5,\"title\":\"t\",\"state\":\"MERGED\",\"baseRefName\":\"integ\",\"body\":\"tanpa kata kunci\",\"closingIssuesReferences\":[{\"number\":1}],\"labels\":[],\"comments\":[$BE]}]" --test-cmd true; ok "review#1: rilis memakai closingIssuesReferences (issue 1 di OKI tidak sensitif) -> SIAP" $? 0
rr "$IP" "[{\"number\":5,\"title\":\"t\",\"state\":\"MERGED\",\"baseRefName\":\"integ\",\"body\":\"tanpa kata kunci\",\"closingIssuesReferences\":[{\"number\":1}],\"labels\":[],\"comments\":[$BE]}]" --test-cmd true; ok "review#1: rilis: issue sensitif via closingIssuesReferences tanpa laporan -> BELUM SIAP" $? 1
rr "$IP" "[{$PP,\"labels\":[],\"comments\":[$BE,{\"body\":\"Pengecualian disetujui owner (perf):  (Commit: abc1234)\"}]}]" --test-cmd true; ok "minor#7: rilis: waiver tanpa alasan tidak dihitung -> BELUM SIAP" $? 1
rr '[{"number":1,"title":"a","state":"CLOSED","labels":[{"name":"di-integrasi"},{"name":"Needs-Perf"}]}]' "[{$PP,\"labels\":[],\"comments\":[$BE]}]" --test-cmd true; ok "minor#10: rilis: label Needs-Perf (beda huruf) tanpa laporan -> BELUM SIAP" $? 1
cd "$root" || exit 1

# 2c. install-permissions.sh: gabung tanpa menimpa, idempoten
echo '{"permissions":{"allow":["Bash(gh pr merge:*)"]},"model":"x"}' > "$tmp/s.json"
bash "$root/scripts/install-permissions.sh" "$tmp/s.json" >/dev/null; a1="$(jq -c '[(.permissions.allow|length), (.permissions.allow|index("Bash(gh pr merge:*)")!=null), .model]' "$tmp/s.json")"
bash "$root/scripts/install-permissions.sh" "$tmp/s.json" >/dev/null; a2="$(jq -c '[(.permissions.allow|length), (.permissions.allow|index("Bash(gh pr merge:*)")!=null), .model]' "$tmp/s.json")"
want="$(jq '.permissions.allow|length' "$root/templates/autopilot-permissions.json")"; want=$((want+1))
ok "install-permissions: gabung, pertahankan aturan dan kunci lain" "$a1" "[$want,true,\"x\"]"; ok "install-permissions: idempoten" "$a2" "$a1"
ok "install-permissions: placeholder terisi (tanpa __ tersisa)" "$(grep -c '__' "$tmp/s.json")" 0
jq -e --arg r "Bash(bash $root/scripts/*)" '.permissions.allow|index($r)!=null' "$tmp/s.json" >/dev/null; ok "install-permissions: path plugin milik pengguna terpasang" $? 0
jq -e '.permissions.allow|map(select(startswith("Bash(rtk git:")))|length==1' "$root/templates/autopilot-permissions.json" >/dev/null; ok "izin: varian rtk git ada" $? 0

# 2g. install-permissions: segmen versi path cache menjadi wildcard (izin tahan auto-update)
mkdir -p "$tmp/plugins/cache/mk/pl/9.9.9/scripts" "$tmp/plugins/cache/mk/pl/9.9.9/templates"
cp "$root/scripts/install-permissions.sh" "$tmp/plugins/cache/mk/pl/9.9.9/scripts/"; cp "$root/templates/autopilot-permissions.json" "$tmp/plugins/cache/mk/pl/9.9.9/templates/"
echo '{}' > "$tmp/sv.json"; bash "$tmp/plugins/cache/mk/pl/9.9.9/scripts/install-permissions.sh" "$tmp/sv.json" >/dev/null
jq -e --arg r "Bash(bash $tmp/plugins/cache/mk/pl/*/scripts/*)" '.permissions.allow|index($r)!=null' "$tmp/sv.json" >/dev/null; ok "izin: path cache berversi dijadikan wildcard" $? 0
grep -q '9\.9\.9' "$tmp/sv.json"; ok "izin: versi tidak terkunci di settings" $? 1

# 2h. autostart.sh: LaunchAgent per project, pemulihan setelah laptop mati/hidup (launchctl dilewati lewat AICREW_NO_LAUNCHCTL)
AS="bash $root/scripts/autostart.sh"; RP="$tmp/ar"; LD="$tmp/la"; FB="$tmp/fbin"; mkdir -p "$RP" "$LD" "$FB"
git init -q "$RP"; mkdir -p "$RP/.claude"; echo '{"permissions":{"allow":["Bash(gh issue:*)"]}}' > "$RP/.claude/settings.local.json"
printf '#!/bin/sh\nexit 0\n' > "$FB/claude"; printf '#!/bin/sh\n[ -n "$FAKEGH_FAIL" ] && exit 1\nexit 0\n' > "$FB/gh"; chmod +x "$FB/claude" "$FB/gh"
cat > "$tmp/fakeap.sh" <<'EOF'
#!/usr/bin/env bash
echo "$* probe=${AICREW_PROBE:-}" >> "$AP_CALLS"; [ -f "$AP_SLEEP" ] && sleep "$(cat "$AP_SLEEP")"; exit "$(cat "$AP_RC" 2>/dev/null || echo 0)"
EOF
export AP_CALLS="$tmp/ap.calls" AP_RC="$tmp/ap.rc" AP_SLEEP="$tmp/ap.sleep"; : > "$AP_CALLS"
IN() { AICREW_NO_LAUNCHCTL=1 AICREW_LAUNCH_DIR="$LD" PATH="$FB:$PATH" AICREW_TG_TOKEN=rahasia123 $AS install "$RP" "$@" >"$tmp/in.out" 2>&1; }
IN --interval 900; ok "autostart: install tanpa --max-total ditolak (exit 64)" $? 64
mkdir -p "$tmp/ar2" && git init -q "$tmp/ar2"; AICREW_NO_LAUNCHCTL=1 AICREW_LAUNCH_DIR="$LD" PATH="$FB:$PATH" $AS install "$tmp/ar2" --max-total 5 >/dev/null 2>&1; ok "autostart: install tanpa izin autopilot di project ditolak (exit 1)" $? 1
IN --max-total 50 --dry-run; ok "autostart: install --dry-run exit 0" $? 0
ok "autostart: dry-run tidak menulis plist" "$(ls "$LD" | wc -l | tr -d ' ')" 0
for k in '<key>RunAtLoad</key>' '<integer>900</integer>' "<string>$RP</string>" 'AICREW_MAX_TOTAL' '<string>50</string>' "$FB"; do grep -qF -- "$k" "$tmp/in.out"; ok "autostart: plist memuat $k" $? 0; done
grep -q 'rahasia123\|AICREW_TG' "$tmp/in.out"; ok "autostart: rahasia Telegram tidak masuk plist" $? 1
command -v plutil >/dev/null && { sed -n '/<?xml/,/<\/plist>/p' "$tmp/in.out" > "$tmp/l.plist"; plutil -lint "$tmp/l.plist" >/dev/null; ok "autostart: plist lolos plutil -lint" $? 0; }
IN --max-total 50; ok "autostart: install menulis plist (exit 0)" $? 0; ok "autostart: satu plist terpasang" "$(ls "$LD"/com.aicrew.*.plist | wc -l | tr -d ' ')" 1
c1="$(cat "$LD"/com.aicrew.*.plist | shasum)"; IN --max-total 50; ok "autostart: install idempoten" "$(cat "$LD"/com.aicrew.*.plist | shasum)" "$c1"
AICREW_NO_LAUNCHCTL=1 AICREW_LAUNCH_DIR="$LD" $AS status "$RP" 2>&1 | grep -q 'terpasang: ya'; ok "autostart: status menyebut terpasang: ya" $? 0
AICREW_NO_LAUNCHCTL=1 AICREW_LAUNCH_DIR="$LD" $AS uninstall "$RP" >/dev/null 2>&1; ok "autostart: uninstall menghapus plist" "$(ls "$LD" | wc -l | tr -d ' ')" 0
R() { AICREW_AUTOPILOT="$tmp/fakeap.sh" AICREW_MAX_TOTAL="${MT-50}" AICREW_ENV_FILE="${EF:-/nonexistent}" PATH="$FB:$PATH" $AS run "$RP" >/dev/null 2>&1; }
calls() { wc -l < "$AP_CALLS" | tr -d ' '; }
: > "$AP_CALLS"; rm -f "$AP_RC" "$AP_SLEEP"; rm -rf "$RP/.aicrew"
R; ok "autostart run: jalan normal exit 0" $? 0; ok "autostart run: autopilot dipanggil dengan --max-total 50" "$(grep -c -- '--max-total 50' "$AP_CALLS")" 1
ok "autostart run: exit 0 tidak membuat halted" "$([ -f "$RP/.aicrew/halted" ] && echo ada || echo tidak)" tidak
mkdir -p "$RP/.aicrew"; touch "$RP/.aicrew/PAUSE"; R; ok "autostart run: PAUSE -> tidak memanggil autopilot" "$(calls)" 1; rm -f "$RP/.aicrew/PAUSE"
for rc in 3 4 6; do echo $rc > "$AP_RC"; R; ok "autostart run: exit $rc tidak membuat halted" "$([ -f "$RP/.aicrew/halted" ] && echo ada || echo tidak)" tidak; done
echo 2 > "$AP_RC"; R; ok "autostart run: exit 2 (buntu) membuat halted" "$([ -f "$RP/.aicrew/halted" ] && echo ada || echo tidak)" ada
grep -q 'rc=2' "$RP/.aicrew/halted"; ok "autostart run: halted mencatat rc" $? 0
n=$(calls); R; ok "autostart run: halted -> tidak memanggil autopilot lagi" "$(calls)" "$n"
AICREW_NO_LAUNCHCTL=1 $AS resume "$RP" >/dev/null 2>&1; ok "autostart: resume menghapus halted" "$([ -f "$RP/.aicrew/halted" ] && echo ada || echo tidak)" tidak
mkdir -p "$RP/.aicrew"; echo 2 > "$AP_RC"; R; echo fp > "$RP/.aicrew/stuck"
AICREW_NO_LAUNCHCTL=1 $AS resume "$RP" >/dev/null 2>&1; ok "autostart: resume juga menghapus penanda buntu autopilot (#73)" "$([ -f "$RP/.aicrew/stuck" ] && echo ada || echo tidak)" tidak
echo 0 > "$AP_RC"; n=$(calls); R; ok "autostart run: setelah resume autopilot dipanggil lagi" "$(calls)" $((n+1))
echo 1 > "$AP_RC"; R; ok "autostart run: exit 1 (gagal beruntun) membuat halted" "$([ -f "$RP/.aicrew/halted" ] && echo ada || echo tidak)" ada; rm -f "$RP/.aicrew/halted"; echo 0 > "$AP_RC"
echo 2 > "$AP_SLEEP"; n=$(calls); AICREW_AUTOPILOT="$tmp/fakeap.sh" AICREW_MAX_TOTAL=50 AICREW_ENV_FILE=/nonexistent PATH="$FB:$PATH" $AS run "$RP" >/dev/null 2>&1 &
bg=$!; for _ in 1 2 3 4 5 6 7 8 9 10; do [ -f "$RP/.aicrew/autostart.lock" ] && break; sleep 0.3; done
R; ok "autostart run: kunci mencegah autopilot ganda" "$(calls)" $((n+1)); wait $bg; ok "autostart run: kunci dilepas setelah selesai" "$([ -f "$RP/.aicrew/autostart.lock" ] && echo ada || echo tidak)" tidak
rm -f "$AP_SLEEP"; echo 999999 > "$RP/.aicrew/autostart.lock"; n=$(calls); R; ok "autostart run: kunci PID mati dianggap basi" "$(calls)" $((n+1))
sleep 30 & sp=$!; echo $sp > "$RP/.aicrew/autostart.lock"; n=$(calls); R; ok "autostart run: PID hidup bukan autostart (PID daur ulang) dianggap basi" "$(calls)" $((n+1)); kill $sp 2>/dev/null; rm -f "$RP/.aicrew/autostart.lock"
n=$(calls); FAKEGH_FAIL=1 R; ok "autostart run: gh/jaringan tak tersedia -> keluar tanpa memanggil autopilot" "$(calls)" "$n"
n=$(calls); MT= R; ok "autostart run: tanpa AICREW_MAX_TOTAL ditolak (tidak memanggil autopilot)" "$(calls)" "$n"
echo 'export AICREW_PROBE=ok' > "$tmp/aicrew.env"; EF="$tmp/aicrew.env" R; ok "autostart run: berkas env dibaca" "$(tail -1 "$AP_CALLS" | grep -c 'probe=ok')" 1
cd "$root" || exit 1

# 2e. rilis: sinkron versi tag, isi arsip
v="$(jq -r .version .claude-plugin/plugin.json)"
bash scripts/check-version.sh "v$v" >/dev/null 2>&1; ok "rilis: tag sama dengan versi plugin.json -> exit 0" $? 0
bash scripts/check-version.sh "v9.9.9" >/dev/null 2>&1; ok "rilis: tag beda versi -> exit 1" $? 1
bash scripts/check-version.sh "release-1" >/dev/null 2>&1; ok "rilis: tag bukan vX.Y.Z -> exit 1" $? 1
[ ! -f .gitattributes ] || ! grep -qE 'export-ignore|export-subst' .gitattributes; ok "tanpa export-ignore/export-subst (direktori Anthropic menolaknya)" $? 0
if git rev-parse --git-dir >/dev/null 2>&1 && git rev-parse -q --verify HEAD >/dev/null; then
  bash scripts/build-release.sh 9.9.9 "$tmp/dist" >/dev/null 2>&1; ok "build-release: arsip terbentuk" $? 0
  lst="$(unzip -Z1 "$tmp/dist/aicrew-9.9.9.zip" 2>/dev/null)"
  printf '%s\n' "$lst" | grep -q '^aicrew-9.9.9/LICENSE$'; ok "arsip rilis memuat LICENSE" $? 0
  printf '%s\n' "$lst" | grep -q '^aicrew-9.9.9/.claude-plugin/plugin.json$'; ok "arsip rilis memuat plugin.json" $? 0
  printf '%s\n' "$lst" | grep -qE '/\.github|/\.gitignore|/\.gitattributes'; ok "arsip rilis tanpa infrastruktur repo (.github, .gitignore)" $? 1
  (cd "$tmp/dist" && { command -v sha256sum >/dev/null && sha256sum -c SHA256SUMS || shasum -a 256 -c SHA256SUMS; } >/dev/null 2>&1); ok "arsip rilis: checksum cocok" $? 0
fi

# 2f. notify.sh: token dari userConfig plugin (CLAUDE_PLUGIN_OPTION_*), cadangan AICREW_TG_*, diam bila tidak lengkap
mkdir -p "$tmp/nbin"; cat > "$tmp/nbin/curl" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$CURL_LOG"
EOF
chmod +x "$tmp/nbin/curl"; export CURL_LOG="$tmp/curl.log"
nt() { : > "$CURL_LOG"; echo '{"message":"uji"}' | env -i PATH="$tmp/nbin:$PATH" CURL_LOG="$CURL_LOG" "$@" bash "$root/scripts/notify.sh"; echo $?; }
r="$(nt)"; ok "notify: tanpa kredensial -> exit 0" "$r" 0; ok "notify: tanpa kredensial -> tidak memanggil curl" "$(grep -c . "$CURL_LOG")" 0
nt CLAUDE_PLUGIN_OPTION_TG_TOKEN=tok1 CLAUDE_PLUGIN_OPTION_TG_CHAT=42 >/dev/null; ok "notify: userConfig dipakai (token di URL)" "$(grep -c 'bottok1/sendMessage' "$CURL_LOG")" 1
nt AICREW_TG_TOKEN=tok2 AICREW_TG_CHAT=7 >/dev/null; ok "notify: variabel lama AICREW_TG_* tetap jalan" "$(grep -c 'bottok2/sendMessage' "$CURL_LOG")" 1
nt CLAUDE_PLUGIN_OPTION_TG_TOKEN=tokA CLAUDE_PLUGIN_OPTION_TG_CHAT=1 AICREW_TG_TOKEN=tokB AICREW_TG_CHAT=2 >/dev/null; ok "notify: userConfig menang atas variabel lama" "$(grep -c 'bottokA/' "$CURL_LOG")" 1
nt CLAUDE_PLUGIN_OPTION_TG_TOKEN=tok3 >/dev/null; ok "notify: token tanpa chat -> diam" "$(grep -c . "$CURL_LOG")" 0
jq -e '.userConfig.tg_token.sensitive==true and (.userConfig.tg_token.required//false)==false and (.userConfig.tg_chat|type=="object")' "$root/.claude-plugin/plugin.json" >/dev/null; ok "plugin.json: userConfig tg_token sensitif dan opsional" $? 0
jq -e '.icon and .privacyPolicyUrl and .supportUrl and .documentationUrl' "$root/.claude-plugin/plugin.json" >/dev/null; ok "plugin.json: kolom listing direktori terisi" $? 0
[ -f "$root/PRIVACY.md" ]; ok "PRIVACY.md ada (tautan privasi direktori)" $? 0

# 3. konsistensi plugin
cd "$root" || exit 1
for f in scripts/*.sh tests/run.sh; do bash -n "$f"; ok "sintaks $f" $? 0; done
for s in $(grep -rhoE 'scripts/[a-z-]+\.sh' skills templates agents hooks 2>/dev/null | sort -u); do
  [ -f "$s" ]; ok "dirujuk ada: $s" $? 0
done
for f in templates/WORKFLOW.md skills/kickoff/SKILL.md skills/orchestrate/SKILL.md agents/principal.md; do grep -q 'principal-auto\|ESKALASI' "$f"; ok "principal-auto disebut di $f" $? 0; done
grep -q 'auto-decision' templates/WORKFLOW.md && grep -q 'auto-decision' skills/orchestrate/SKILL.md && grep -q 'auto-decision' scripts/label.sh; ok "label auto-decision konsisten (template, skill, laporan rilis)" $? 0
for k in skills/*/SKILL.md; do head -1 "$k" | grep -q '^---$'; ok "frontmatter $k" $? 0; done

# gerbang kapasitas dan keamanan: role perf, label, bagian host, artefak bukti
head -6 agents/perf.md | grep -q '^name: aicrew-perf$' && head -6 agents/perf.md | grep -q '^model: sonnet$'; ok "perf: frontmatter aicrew-perf, sonnet" $? 0
head -6 agents/perf.md | grep '^tools:' | grep -Eq 'Edit|Write'; ok "perf: read-only (tanpa Edit/Write)" $? 1
for f in templates/WORKFLOW.md skills/breakdown/SKILL.md skills/orchestrate/SKILL.md agents/perf.md; do grep -q 'needs-perf' "$f"; ok "needs-perf disebut di $f" $? 0; done
for f in templates/WORKFLOW.md skills/kickoff/SKILL.md; do grep -qE 'Batas perangkat keras|Hardware limits' "$f"; ok "Batas perangkat keras disebut di $f" $? 0; done
grep -q 'perf' README.md && grep -q 'perf' skills/kickoff/SKILL.md && grep -q 'perf=sonnet' templates/WORKFLOW.md; ok "role perf terdaftar (README, kickoff, model per role)" $? 0
grep -q 'Tuning:' agents/perf.md && grep -q 'Angka sebelum/sesudah:' agents/perf.md && grep -q 'Commit:' agents/perf.md; ok "perf: format vonis memuat Angka, Tuning, Commit" $? 0
grep -qiE 'log audit|audit log' agents/security.md && grep -q 'Commit:' agents/security.md; ok "security: log audit dan Commit di daftar/format" $? 0
grep -q 'Laporan perf: lulus' skills/orchestrate/SKILL.md && grep -q 'Pengecualian disetujui owner' skills/orchestrate/SKILL.md; ok "orchestrate: vonis perf dan larangan agen menulis waiver" $? 0

# aicrew-perf membawa resep ukur baca-saja (dari kasus mailora), bukan hanya daftar periksa
for k in 'PGOPTIONS' 'default_transaction_read_only' 'statement_timeout' 'pg_stat_user_tables' 'n_tup_hot_upd' 'pg_stat_activity' 'pg_stat_database' '/proc/pressure/io' 'vmstat' 'docker stats' '/dev/shm' 'redis-cli' 'server_version' 'must not be run on a real server without explicit owner permission'; do
  grep -qF -- "$k" agents/perf.md; ok "perf: resep ukur memuat '$k'" $? 0
done

grep -q 'autostart.sh' README.md && grep -q -- '--wait-max' README.md && [ -f scripts/autostart.sh ] && grep -q -- '--wait-max' scripts/autopilot.sh; ok "autostart dan menunggu owner terdokumentasi dan ada" $? 0

# Atribusi AI dilarang: aturan harus ada di agen penulis kode dan prompt Codex
for f in agents/senior-coder.md agents/ui-ux.md agents/devops.md agents/perf.md templates/codex-prompt.md; do
  grep -q "No AI attribution" "$f"; ok "aturan tanpa atribusi AI di $f" $? 0
done

# ui-ux: bagian Aset (ikon SVG, logo) memuat kata kunci wajib
grep -q '^## Assets' agents/ui-ux.md; ok "ui-ux: bagian Aset ada" $? 0
for k in 'viewBox' 'currentColor' '<title>' 'owner approval' 'shot.mjs' 'license'; do
  grep -qF -- "$k" agents/ui-ux.md; ok "ui-ux: Aset memuat '$k'" $? 0
done

# guard-attribution.sh memblokir atribusi AI pada commit/PR, tidak pada perintah lain
G="bash scripts/guard-attribution.sh"
echo '{"tool_input":{"command":"git commit -m \"x\n\nCo-Authored-By: Bot\""}}' | $G 2>/dev/null; ok "guard: commit dengan Co-Authored-By -> exit 2" $? 2
echo '{"tool_input":{"command":"gh pr create --body \"Generated with Bot\""}}' | $G 2>/dev/null; ok "guard: PR dengan Generated with -> exit 2" $? 2
echo '{"tool_input":{"command":"git commit -m \"fix bug\""}}' | $G; ok "guard: commit bersih lolos" $? 0
echo '{"tool_input":{"command":"grep -r co-authored ."}}' | $G; ok "guard: perintah lain lolos" $? 0

# 3. perbaikan dari pilot Nexora (0.4.0)
cd "$root" || exit 1
# 3a. notify.sh: driver telegram | orca | both (orca palsu merekam argumen)
mkdir -p "$tmp/nb3"; printf '#!/bin/sh\necho "$@" >> "$ORCA_LOG"\n' > "$tmp/nb3/orca"; printf '#!/bin/sh\necho "$@" >> "$CURL_LOG"\n' > "$tmp/nb3/curl"; chmod +x "$tmp/nb3/orca" "$tmp/nb3/curl"
n3() { : > "$tmp/o.log"; : > "$tmp/c.log"; echo '{"message":"uji","cwd":"/w/x"}' | env -i PATH="$tmp/nb3:$PATH" ORCA_LOG="$tmp/o.log" CURL_LOG="$tmp/c.log" AICREW_ORCA_BIN="$tmp/nb3/orca" "$@" bash "$root/scripts/notify.sh"; }
n3 AICREW_NOTIFY=orca; ok "notify orca: worktree set path:<cwd> --unread --comment" "$(grep -c -- 'worktree set --worktree path:/w/x --unread --comment aicrew: uji' "$tmp/o.log")" 1
ok "notify orca: tanpa Telegram" "$(grep -c . "$tmp/c.log")" 0
n3 AICREW_NOTIFY=both AICREW_TG_TOKEN=t AICREW_TG_CHAT=1; ok "notify both: orca dan telegram" "$(grep -c . "$tmp/o.log")$(grep -c 'bott/sendMessage' "$tmp/c.log")" 11
n3 AICREW_TG_TOKEN=t AICREW_TG_CHAT=1; ok "notify bawaan: telegram saja" "$(grep -c . "$tmp/o.log")$(grep -c . "$tmp/c.log")" 01
n3 CLAUDE_PLUGIN_OPTION_NOTIFY=orca; ok "notify: opsi plugin notify=orca" "$(grep -c . "$tmp/o.log")" 1
n3 AICREW_NOTIFY=orca AICREW_ORCA_BIN="$tmp/tidak-ada"; ok "notify orca: biner tak ada -> exit 0" $? 0
jq -e '.userConfig.notify' .claude-plugin/plugin.json >/dev/null; ok "plugin.json: opsi notify" $? 0

# 3b. board-init.sh membuat view BOARD (gh palsu); "Item closed" tidak bisa lewat API -> terdokumentasi
mkdir -p "$tmp/bi" "$tmp/bib"; cat > "$tmp/bib/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$FAKE/calls"
case "$*" in
  "repo view"*) echo o/r ;;
  "project create"*) echo 3 ;;
  "project view"*) echo PID ;;
  "project field-list"*) echo '{"fields":[{"name":"Status","id":"F1","options":[{"name":"Backlog"},{"name":"Ready"},{"name":"In progress"},{"name":"In review"},{"name":"Done"}]}]}' ;;
  "api graphql --input"*) cat >> "$FAKE/gql" ;;
  "api graphql"*) echo "${VIEWS:-[]}" ;;
esac
EOF
chmod +x "$tmp/bib/gh"; export FAKE="$tmp/bi"; : > "$FAKE/calls"; : > "$FAKE/gql"
PATH="$tmp/bib:$PATH" bash "$root/scripts/board-init.sh" o T 3 >/dev/null; ok "board-init: createProjectV2View BOARD_LAYOUT" "$(grep -c 'createProjectV2View' "$FAKE/gql")$(grep -c 'BOARD_LAYOUT' "$FAKE/gql")" 11
: > "$FAKE/gql"; VIEWS='["BOARD_LAYOUT"]' PATH="$tmp/bib:$PATH" bash "$root/scripts/board-init.sh" o T 3 >/dev/null; ok "board-init: idempoten (view BOARD sudah ada)" "$(grep -c 'createProjectV2View' "$FAKE/gql")" 0
ok "board-init: petunjuk langkah UI manual tercetak di jalur normal" "$(PATH="$tmp/bib:$PATH" bash "$root/scripts/board-init.sh" o T 3 2>&1 >/dev/null | grep -c 'Parent issue')" 1
ok "board-init: nomor project tetap baris terakhir stdout" "$(PATH="$tmp/bib:$PATH" bash "$root/scripts/board-init.sh" o T 3 2>/dev/null | tail -1)" 3
grep -q 'deleteProjectV2Workflow' README.md && grep -q 'Item closed' README.md; ok "README: workflow 'Item closed' tak bisa diaktifkan lewat API" $? 0

# 3c. preflight: peringatan Orca (agen diluncurkan dengan --dangerously-skip-permissions)
mkdir -p "$tmp/home/orca/workspaces/p" "$tmp/plain"; git init -q "$tmp/home/orca/workspaces/p"; git init -q "$tmp/plain"
out="$(cd "$tmp/home/orca/workspaces/p" && bash "$root/scripts/preflight.sh" 2>&1)"; case "$out" in *dangerously-skip-permissions*) r=ada ;; *) r=tidak ;; esac; ok "preflight: di workspace Orca -> peringatan" $r ada
out="$(cd "$tmp/plain" && bash "$root/scripts/preflight.sh" 2>&1)"; case "$out" in *dangerously-skip-permissions*) r=ada ;; *) r=tidak ;; esac; ok "preflight: repo biasa tanpa peringatan Orca" $r tidak

# 3c-2. preflight: aturan izin untuk subagen (#58) dibaca dari settings efektif, menyebut aturan yang hilang
mkdir -p "$tmp/pp/h" "$tmp/pp/r1" "$tmp/pp/r2"; git init -q "$tmp/pp/r1"; git init -q "$tmp/pp/r2"; : > "$tmp/pp/r1/Makefile"; : > "$tmp/pp/r1/go.mod"
pfp() { (cd "$1" && HOME="$tmp/pp/h" bash "$root/scripts/preflight.sh" 2>&1); }
out="$(pfp "$tmp/pp/r1")"
ok "preflight izin: tanpa settings -> AWAS menyebut git worktree, git commit, git push, make, go test" "$(grep '^AWAS.*izin subagen' <<<"$out" | grep -c 'Bash(git worktree.*Bash(git commit.*Bash(git push.*Bash(make.*Bash(go test')" 1
ok "preflight izin: AWAS menyebut install-permissions.sh" "$(grep -c '^AWAS.*izin subagen.*install-permissions.sh' <<<"$out")" 1
out="$(pfp "$tmp/pp/r2")"
ok "preflight izin: repo tanpa Makefile/go.mod -> make dan go test tidak diminta" "$(grep '^AWAS.*izin subagen' <<<"$out" | grep -c 'Bash(make\|Bash(go test')" 0
mkdir -p "$tmp/pp/r1/.claude"; printf '{"permissions":{"allow":["Bash(git worktree:*)","Bash(git commit:*)","Bash(git push:*)","Bash(make:*)","Bash(go test:*)"]}}' > "$tmp/pp/r1/.claude/settings.local.json"
out="$(pfp "$tmp/pp/r1")"
ok "preflight izin: semua aturan ada -> ok dan tanpa AWAS izin" "$(grep -c '^ok.*izin subagen' <<<"$out")|$(grep -c '^AWAS.*izin subagen' <<<"$out")" '1|0'
mkdir -p "$tmp/pp/r2/.claude"; printf '{"permissions":{"defaultMode":"bypassPermissions"}}' > "$tmp/pp/r2/.claude/settings.local.json"
out="$(pfp "$tmp/pp/r2")"
ok "preflight izin: mode bypassPermissions -> info, bukan AWAS" "$(grep -c '^info.*izin subagen.*bypassPermissions' <<<"$out")|$(grep -c '^AWAS.*izin subagen' <<<"$out")" '1|0'

printf '{"permissions":{"allow":["Bash(git worktree:*)","Bash(git commit:*)","Bash(make:*)","Bash(go test:*)"],"deny":["Bash(git push:*)"]}}' > "$tmp/pp/r1/.claude/settings.local.json"
ok "preflight izin: aturan hanya di deny tidak dihitung ada" "$(pfp "$tmp/pp/r1" | grep '^AWAS.*izin subagen' | grep -c 'Bash(git push:\*)')" 1
printf '{"permissions":{"allow":["Bash(git:*)","Bash(make:*)","Bash(go test:*)"]}}' > "$tmp/pp/r1/.claude/settings.local.json"
ok "preflight izin: Bash(git:*) mencukupi aturan git" "$(pfp "$tmp/pp/r1" | grep -c '^ok.*izin subagen')" 1
printf '{"permissions":{"allow":["Bash(git push --force:*)","Bash(git worktree:*)","Bash(git commit:*)","Bash(makeself:*)","Bash(go test:*)"]}}' > "$tmp/pp/r1/.claude/settings.local.json"
ok "preflight izin: aturan sempit/serupa (git push --force, makeself) tidak cocok" "$(pfp "$tmp/pp/r1" | grep '^AWAS.*izin subagen' | grep -c 'Bash(git push:\*).*Bash(make:\*)')" 1
mkdir -p "$tmp/pp/r1/sub" "$tmp/pp/h sp/.claude"; printf '{"permissions":{"allow":["Bash(git worktree:*)","Bash(git commit:*)","Bash(git push:*)","Bash(make:*)","Bash(go test:*)"]}}' > "$tmp/pp/r1/.claude/settings.local.json"
ok "preflight izin: dijalankan dari subdirektori memakai akar repo" "$(pfp "$tmp/pp/r1/sub" | grep -c '^ok.*izin subagen')" 1
rm "$tmp/pp/r1/.claude/settings.local.json"; printf '{"permissions":{"allow":["Bash(git worktree:*)","Bash(git commit:*)","Bash(git push:*)","Bash(make:*)","Bash(go test:*)"]}}' > "$tmp/pp/h sp/.claude/settings.json"
ok "preflight izin: HOME berspasi dibaca" "$(cd "$tmp/pp/r1" && HOME="$tmp/pp/h sp" bash "$root/scripts/preflight.sh" 2>&1 | grep -c '^ok.*izin subagen')" 1

# 3c-3. orchestrate: PR konflik dengan cabang tujuan -> batalkan, worktree bersih, laporkan berkas dan klasifikasi, tanpa mengulang (#59)
SK="$root/skills/orchestrate/SKILL.md"
for k in 'Conflict with the target branch' 'git diff --name-only --diff-filter=U' 'git merge --abort' 'git status --porcelain' 'terblokir: konflik merge' 'mechanical' 'design decision' 'doubt = `design decision`' 'rev-parse -q --verify MERGE_HEAD' 'git fetch origin <target>' 'owner-action: merge origin/<target>' 'push the PR branch' 'latest owner comment' 'Do not repeat'; do grep -qF -- "$k" "$SK"; ok "orchestrate (#59): konflik merge menyebut '$k'" $? 0; done

# 3d. install-permissions: basis worktree absolut, izin merge per mode, deny baru
IP() { (cd "$1" && bash "$root/scripts/install-permissions.sh" "$2" >/dev/null); }
mkdir -p "$tmp/ip1/docs" "$tmp/ip2/docs"; git init -q "$tmp/ip1"; git init -q "$tmp/ip2"
printf -- '- Basis worktree: /opt/orca/ws/ip1\n- Merge PR ke cabang integrasi: agen-setelah-QA.\n' > "$tmp/ip1/docs/WORKFLOW.md"
printf -- '- Merge PR ke cabang integrasi: owner.\n' > "$tmp/ip2/docs/WORKFLOW.md"
IP "$tmp/ip1" "$tmp/ip1/s.json"; IP "$tmp/ip2" "$tmp/ip2/s.json"
jq -e '.permissions.allow|index("Read(//opt/orca/ws/ip1/ip1-wt-*/**)")!=null' "$tmp/ip1/s.json" >/dev/null; ok "install-permissions: __REPO_PARENT__ dari Basis worktree" $? 0
jq -e '.permissions.allow|index("Bash(gh pr merge:*)")!=null' "$tmp/ip1/s.json" >/dev/null; ok "install-permissions: mode agen-setelah-QA mengizinkan gh pr merge" $? 0
jq -e '.permissions.allow|index("Bash(gh pr merge:*)")==null' "$tmp/ip2/s.json" >/dev/null; ok "install-permissions: mode owner tanpa gh pr merge" $? 0
for d in "gh repo delete" "gh ssh-key" "gh gist" "gh auth login" "gh auth token"; do
  jq -e --arg d "Bash($d:*)" '.permissions.deny|index($d)!=null' "$tmp/ip2/s.json" >/dev/null; ok "izin: deny $d" $? 0
done
jq -e '.permissions.allow|index("Bash(gh auth status:*)")!=null' "$tmp/ip2/s.json" >/dev/null; ok "izin: gh auth status tetap diizinkan" $? 0

# 3e. ensure-gitignore.sh (kickoff): .aicrew/ dan .claude/settings.local.json, idempoten
mkdir -p "$tmp/gi"; printf 'node_modules\n' > "$tmp/gi/.gitignore"
bash "$root/scripts/ensure-gitignore.sh" "$tmp/gi" >/dev/null; bash "$root/scripts/ensure-gitignore.sh" "$tmp/gi" >/dev/null
ok "gitignore: dua entri, sekali saja, isi lama utuh" "$(grep -cxF -e '.aicrew/' -e '.claude/settings.local.json' -e node_modules "$tmp/gi/.gitignore")" 3
mkdir -p "$tmp/gi2"; bash "$root/scripts/ensure-gitignore.sh" "$tmp/gi2" >/dev/null; ok "gitignore: dibuat bila belum ada" "$(wc -l < "$tmp/gi2/.gitignore" | tr -d ' ')" 2
grep -q 'ensure-gitignore.sh' skills/kickoff/SKILL.md; ok "kickoff memanggil ensure-gitignore.sh" $? 0

P="$tmp/pmb:$PATH"
# 3f. risk:L0/L1/L2: breakdown memberi label, auto-merge menolak L2 (pr-merge-check.sh --auto)
for l in risk:L0 risk:L1 risk:L2; do grep -q "$l" skills/breakdown/SKILL.md && grep -q "$l" templates/WORKFLOW.md; ok "label $l di breakdown dan WORKFLOW" $? 0; done
a() { env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 "$@" PATH="$P" bash "$root/scripts/pr-merge-check.sh" 9 integrasi --auto >/dev/null; }
a ISSL=risk:L2; ok "auto-merge: issue risk:L2 -> exit 1" $? 1
a PRL=risk:L2; ok "auto-merge: PR risk:L2 -> exit 1" $? 1
a ISSL=risk:L1; ok "auto-merge: risk:L1 lolos" $? 0
g ISSL=risk:L2; ok "merge manual: risk:L2 tidak ditahan oleh gerbang" $? 0
grep -q -- '--auto' skills/orchestrate/SKILL.md; ok "orchestrate: auto-merge memakai --auto" $? 0

# 3g. board.sh --sync: issue ditutup tanpa PR -> Done bila 'Kartu Done: agen-setelah-merge'
mkdir -p "$tmp/bs/docs" "$tmp/bsb"; git init -q "$tmp/bs"; cat > "$tmp/bsb/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$FAKE/calls"
case "$*" in
  "repo view"*) echo o/r ;;
  "project view"*) echo PID ;;
  "project field-list"*) echo '{"fields":[{"name":"Status","id":"F1","options":[{"name":"In review","id":"O1"},{"name":"Done","id":"OD"}]}]}' ;;
  "project item-list"*) echo '{"items":[{"id":"I5","status":"In review","content":{"number":5,"type":"Issue"}},{"id":"I6","status":"In review","content":{"number":6,"type":"Issue"}},{"id":"I7","status":"Done","content":{"number":7,"type":"Issue"}}]}' ;;
  "issue list"*) echo '[{"number":5,"closedByPullRequestsReferences":[]},{"number":6,"closedByPullRequestsReferences":[{"number":9}]},{"number":7,"closedByPullRequestsReferences":[]}]' ;;
esac
EOF
chmod +x "$tmp/bsb/gh"; export FAKE="$tmp/bs"; : > "$FAKE/calls"
printf -- '- Kartu Done: agen-setelah-merge.\n' > "$tmp/bs/docs/WORKFLOW.md"
(cd "$tmp/bs" && PATH="$tmp/bsb:$PATH" bash "$root/scripts/board.sh" o 3 --sync >/dev/null)
ok "board --sync: hanya #5 (tanpa PR, belum Done) dipindah" "$(grep 'item-edit' "$FAKE/calls" | grep -c 'I5.*OD')$(grep -c 'item-edit' "$FAKE/calls")" 11
: > "$FAKE/calls"; printf -- '- Kartu Done: owner.\n' > "$tmp/bs/docs/WORKFLOW.md"
(cd "$tmp/bs" && PATH="$tmp/bsb:$PATH" bash "$root/scripts/board.sh" o 3 --sync >/dev/null); ok "board --sync: Kartu Done owner -> tidak ada perubahan" "$(grep -c 'item-edit' "$FAKE/calls")" 0

# 3h. nama label dapat dikonfigurasi (label.sh, release-report, autopilot, skill)
mkdir -p "$tmp/lb/docs"; printf -- '- Label integrasi: integrated\n- Label keputusan otomatis: auto-decided\n' > "$tmp/lb/docs/WORKFLOW.md"
L() { (cd "$tmp/lb" && env -u AICREW_LABEL_INTEGRATED "$@" bash "$root/scripts/label.sh" "$LK"); }
LK=integrated; ok "label.sh: dari WORKFLOW.md" "$(L)" integrated
LK=auto; ok "label.sh: keputusan otomatis dari WORKFLOW.md" "$(L)" auto-decided
LK=integrated; ok "label.sh: env menang" "$(L AICREW_LABEL_INTEGRATED=zzz)" zzz
LK=integrated; ok "label.sh: bawaan integrated" "$(cd "$tmp/plain" && bash "$root/scripts/label.sh" integrated)" integrated
LK=auto; ok "label.sh: bawaan auto-decision" "$(cd "$tmp/plain" && bash "$root/scripts/label.sh" auto)" auto-decision
! grep -q '"di-integrasi"\|has keputusan-otomatis' scripts/release-report.sh scripts/autopilot.sh; ok "release-report/autopilot tanpa nama label tertanam" $? 0
grep -q 'label.sh' scripts/release-report.sh && grep -q 'label.sh' scripts/autopilot.sh && grep -q 'Integrated label' templates/WORKFLOW.md; ok "label.sh dipakai skrip dan WORKFLOW" $? 0

# 3i. ISSUE.md: boilerplate keamanan untuk issue discovery yang membaca repo lain
grep -q '\.env' templates/ISSUE.md && grep -qi 'data' templates/ISSUE.md && grep -qi 'git history' templates/ISSUE.md; ok "ISSUE.md: boilerplate keamanan discovery" $? 0
cd "$root" || exit 1

# 4. journey dan epic (0.5.0): issue berlabel epic bukan pekerjaan
export FAKE="$F"; Q="$tmp/bin:$PATH"; P="$Q"; EPIC='{"number":9,"title":"[J1] x","state":"OPEN","labels":[{"name":"epic"},{"name":"in-progress"}]}'
cd "$tmp/r" || exit 1
run_epic() { printf 'close\n' > "$F/script"; rm -f "$F/n"; echo "$1" > "$F/issues.json"; rm -rf .aicrew; PATH="$Q" AICREW_CAFF=1 AICREW_CLAUDE=claude bash "$root/scripts/autopilot.sh" --sleep 0 >/dev/null 2>&1; }
run_epic "[$EPIC]"; r=$?; ok "epic: hanya epic terbuka -> autopilot exit 0" $r 0; ok "epic: claude tidak dipanggil" "$(cat $F/n 2>/dev/null || echo 0)" 0
run_epic "[$EPIC,{\"number\":1,\"state\":\"OPEN\",\"labels\":[{\"name\":\"role:qa\"}]}]"; ok "epic: issue biasa tetap dikerjakan di samping epic" "$(cat $F/n)" 1
echo "[$EPIC]" > "$F/issues.json"; [ -z "$(PATH="$Q" bash "$root/scripts/resume.sh")" ]; ok "epic: resume.sh tidak mengklasifikasi epic" $? 0
cd "$tmp/rr" || exit 1
rr "$(jq -c '. + ['"$EPIC"']' <<<"$OKI")" "$OKPR" --test-cmd true; ok "epic: release-report SIAP walau epic masih terbuka" $? 0
# 4b. templat PRD/EPIC dan skill breakdown/orchestrate
cd "$root" || exit 1
grep -q '^## Journeys' templates/PRD.md && grep -q '^## Non-functional requirements' templates/PRD.md; ok "PRD: bagian Journeys dan NFR" $? 0
grep -q 'journey' templates/PRD.md && grep -q 'R-ID' templates/PRD.md; ok "PRD: peta issue menyebut journey" $? 0
[ -f templates/EPIC.md ] && grep -q -- '- \[ \] #' templates/EPIC.md; ok "EPIC.md ada dengan daftar centang anak" $? 0
grep -q '`epic`' templates/WORKFLOW.md; ok "WORKFLOW: label epic" $? 0
grep -q 'templates/EPIC.md' skills/breakdown/SKILL.md && grep -q 'Unassigned' skills/breakdown/SKILL.md && grep -q 'creating an epic does not edit' skills/breakdown/SKILL.md && ! grep -q 'tidak pernah diedit' skills/breakdown/SKILL.md README.md; ok "breakdown: epic, Unassigned, issue lama tidak diedit" $? 0
e1=$(grep -n 'epic' skills/orchestrate/SKILL.md | head -1 | cut -d: -f1); p4=$(grep -n '^4\. Open issues exist' skills/orchestrate/SKILL.md | cut -d: -f1)
[ -n "$e1" ] && [ "$e1" -lt "$p4" ]; ok "orchestrate: pengecualian epic sebelum prasyarat 4" $? 0
sed -n '/^## Closing stage/p' skills/orchestrate/SKILL.md | grep -q 'epic'; ok "orchestrate: tahap penutup mengabaikan epic" $? 0
grep -q 'Journey' README.md && grep -q 'FR' README.md; ok "README: Journey dan epic" $? 0
# 4c. kanban: status epic dihitung dari anak lewat board.sh --sync (gh palsu)
mkdir -p "$tmp/eb" "$tmp/ebb"; cat > "$tmp/ebb/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$FAKE/calls"
case "$*" in
  "repo view"*) echo o/r ;;
  "project view"*) echo PID ;;
  "project field-list"*) echo '{"fields":[{"name":"Status","id":"F1","options":[{"name":"Backlog","id":"OB"},{"name":"In progress","id":"OP"},{"name":"In review","id":"OR"},{"name":"Done","id":"OD"}]}]}' ;;
  "project item-list"*) cat "$FAKE/items.json" ;;
  "project item-add"*) echo '{"id":"NEW"}' ;;
  "issue list --state open --label epic"*) cat "$FAKE/epics.json" ;;
  "issue list --state all"*) cat "$FAKE/states.json" ;;
  "issue list"*) echo '[]' ;;
esac
EOF
chmod +x "$tmp/ebb/gh"; export FAKE="$tmp/eb"; mkdir -p "$tmp/eb/w/docs"; git init -q "$tmp/eb/w"; echo '- Kartu Done: owner.' > "$tmp/eb/w/docs/WORKFLOW.md"
echo '[{"number":20,"body":"## Child issues\n- [ ] #5 a\n- [x] #6 b"}]' > "$FAKE/epics.json"
ES() { : > "$FAKE/calls"; (cd "$tmp/eb/w" && PATH="$tmp/ebb:$PATH" bash "$root/scripts/board.sh" o 3 --sync >/dev/null); }
echo '{"items":[{"id":"I20","status":"Backlog","content":{"number":20,"type":"Issue"}},{"id":"I5","status":"In progress","content":{"number":5,"type":"Issue"}}]}' > "$FAKE/items.json"
echo '[{"number":5,"state":"OPEN"},{"number":6,"state":"CLOSED"}]' > "$FAKE/states.json"; ES
ok "epic kanban: anak berjalan -> epic In progress" "$(grep 'item-edit' "$FAKE/calls" | grep -c 'I20.*OP')" 1
echo '[{"number":5,"state":"CLOSED"},{"number":6,"state":"CLOSED"}]' > "$FAKE/states.json"; ES
ok "epic kanban: semua anak selesai -> epic In review" "$(grep 'item-edit' "$FAKE/calls" | grep -c 'I20.*OR')" 1
echo '{"items":[{"id":"I20","status":"Backlog","content":{"number":20,"type":"Issue"}},{"id":"I5","status":"Backlog","content":{"number":5,"type":"Issue"}}]}' > "$FAKE/items.json"
echo '[{"number":5,"state":"OPEN"},{"number":6,"state":"OPEN"}]' > "$FAKE/states.json"; ES
ok "epic kanban: anak belum mulai, epic sudah Backlog -> tanpa perubahan" "$(grep -c 'item-edit' "$FAKE/calls")" 0
echo '[{"number":5,"state":"OPEN"},{"number":6,"state":"OPEN"}]' > "$FAKE/states.json"
echo '{"items":[{"id":"I5","status":"Backlog","content":{"number":5,"type":"Issue"}}]}' > "$FAKE/items.json"; ES
ok "epic kanban: epic belum di board -> ditambahkan (Backlog)" "$(grep -c 'item-add' "$FAKE/calls")$(grep 'item-edit' "$FAKE/calls" | grep -c 'NEW.*OB')" 11
grep -q 'board.sh' skills/breakdown/SKILL.md && grep -q 'label:epic' README.md; ok "kanban epic: breakdown menaruh epic di board; README: view Journeys" $? 0
# 4e. sub-issue native, progres epic, status epic yang tidak menyesatkan, tutup issue di-integrasi, WORKFLOW dari cabang integrasi (0.6.0)
mkdir -p "$tmp/ec/w/docs" "$tmp/ecb"; git init -q "$tmp/ec/w"; echo '- Kartu Done: owner.' > "$tmp/ec/w/docs/WORKFLOW.md"
cat > "$tmp/ecb/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$FAKE/calls"
case "$*" in
  "repo view"*) echo o/r ;;
  "project view"*) echo PID ;;
  "project field-list"*) echo '{"fields":[{"name":"Status","id":"F1","options":[{"name":"Backlog","id":"OB"},{"name":"In progress","id":"OP"},{"name":"In review","id":"OR"},{"name":"Done","id":"OD"}]}]}' ;;
  "project item-list"*) cat "$FAKE/items.json" ;;
  "project item-add"*) echo '{"id":"NEW"}' ;;
  "api repos/o/r/issues/20/sub_issues"*"--jq"*) cat "$FAKE/native.txt" 2>/dev/null ;;
  "api repos/o/r/issues/"*"/comments"*) cat "$FAKE/comments.txt" 2>/dev/null ;;
  "api repos/o/r/issues/"*"/parent"*) cat "$FAKE/parent.txt" 2>/dev/null || exit 1 ;;
  "api -X POST"*|"api -X PATCH"*) : ;;
  "api repos/o/r/pulls?"*) [ ! -f "$FAKE/pulls.fail" ] || exit 1; cat "$FAKE/pulls.json" 2>/dev/null || echo "[]" ;;
  "api repos/o/r/pulls/"*) cat "$FAKE/pull.json" 2>/dev/null ;;
  "api repos/o/r/issues/"*) n="${2##*/}"; echo $((1000+n)) ;;
  "issue view"*) cat "$FAKE/epicbody.txt" ;;
  "issue edit"*) printf '%s\n' "${@: -1}" > "$FAKE/epicbody.txt" ;;
  "issue close"*) : ;;
  "issue list --state open --label epic"*) cat "$FAKE/epics.json" ;;
  "issue list --state open --label di-integrasi"*) cat "$FAKE/integrated.json" ;;
  "issue list --state all"*) cat "$FAKE/states.json" ;;
  "issue list --state closed"*) cat "$FAKE/closed.json" ;;
  "issue list --state open --limit"*) cat "$FAKE/open.json" ;;
  "issue list"*) echo '[]' ;;
esac
EOF
chmod +x "$tmp/ecb/gh"; export FAKE="$tmp/ec"; rm -f "$FAKE/native.txt" "$FAKE/parent.txt" "$FAKE/comments.txt"
EY() { : > "$FAKE/calls"; (cd "$tmp/ec/w" && PATH="$tmp/ecb:$PATH" bash "$root/scripts/board.sh" o 3 --sync >/dev/null); }
echo '{"items":[{"id":"I20","status":"Backlog","content":{"number":20,"type":"Issue"}}]}' > "$FAKE/items.json"
echo '[{"number":20,"body":"- [ ] #5 a","labels":[]}]' > "$FAKE/epics.json"
echo 7 > "$FAKE/native.txt"; echo '[{"number":5,"state":"CLOSED","labels":[]},{"number":7,"state":"OPEN","labels":[]}]' > "$FAKE/states.json"; EY
ok "epic: anak dibaca dari sub-issue native (bukan daftar centang)" "$(grep -c 'item-edit' "$FAKE/calls")" 0
rm "$FAKE/native.txt"
echo '[{"number":5,"state":"CLOSED","labels":[{"name":"enhancement"}]},{"number":6,"state":"OPEN","labels":[]}]' > "$FAKE/states.json"
echo '[{"number":20,"body":"- [ ] #5 a\n- [ ] #6 b","labels":[]}]' > "$FAKE/epics.json"; EY
ok "epic: sebagian anak Done, belum ada yang berjalan -> In progress (bukan Backlog)" "$(grep 'item-edit' "$FAKE/calls" | grep -c 'I20.*OP')" 1
ok "epic: progres diposting ke epic ('1/2 Done')" "$(grep -c 'aicrew-progress: 1/2 Done' "$FAKE/calls")" 1
ok "epic: sebagian Done -> komentar progres tanpa kalimat siap ditinjau" "$(grep -c 'siap ditinjau pemilik' "$FAKE/calls")" 0
echo '[{"number":5,"state":"CLOSED","labels":[{"name":"phase:discovery"}]},{"number":6,"state":"CLOSED","labels":[{"name":"discovery"}]}]' > "$FAKE/states.json"; EY
ok "epic: semua anak Done tapi hanya discovery -> bukan In review" "$(grep 'item-edit' "$FAKE/calls" | grep -c 'I20.*OR')" 0
ok "epic: hanya discovery -> komentar progres tanpa kalimat siap ditinjau" "$(grep -c 'siap ditinjau pemilik' "$FAKE/calls")" 0
echo '[{"number":5,"state":"CLOSED","labels":[{"name":"discovery"}]},{"number":6,"state":"CLOSED","labels":[]}]' > "$FAKE/states.json"; EY
ok "epic: ada anak non-discovery dan semua Done -> In review" "$(grep 'item-edit' "$FAKE/calls" | grep -c 'I20.*OR')" 1
ok "epic: semua anak Done -> komentar progres menjelaskan siap ditinjau pemilik" "$(grep -c 'semua anak selesai, siap ditinjau pemilik untuk ditutup' "$FAKE/calls")" 1
echo '[{"number":20,"body":"- [ ] #5 a","labels":[{"name":"belum-dipecah"}]}]' > "$FAKE/epics.json"
echo '[{"number":5,"state":"CLOSED","labels":[]}]' > "$FAKE/states.json"; EY
ok "epic: label belum-dipecah -> tidak pernah In review" "$(grep 'item-edit' "$FAKE/calls" | grep -c 'I20.*OR')" 0
echo '[{"number":8,"labels":[{"name":"di-integrasi"}]}]' > "$FAKE/integrated.json"; echo '[]' > "$FAKE/epics.json"
printf -- '- Kartu Done: owner.\n- Tutup issue setelah merge integrasi: ya\n- Cabang integrasi: integ\n' > "$tmp/ec/w/docs/WORKFLOW.md"
echo '[{"number":32,"merged_at":"2026-11-01T00:00:00Z"}]' > "$FAKE/pulls.json"; echo '{"merged_at":"2026-11-01T00:00:00Z","merge_commit_sha":"m","head":{"sha":"h"},"base":{"ref":"integ"}}' > "$FAKE/pull.json"; EY
ok "tutup issue di-integrasi: ya, satu PR merged ke integrasi -> issue close 8" "$(grep -c '^issue close 8' "$FAKE/calls")" 1
echo '{"merged_at":"2026-11-01T00:00:00Z","merge_commit_sha":"m","head":{"sha":"h"},"base":{"ref":"issue-7"}}' > "$FAKE/pull.json"; EY
ok "tutup issue di-integrasi: PR merged ke cabang induk (bukan integrasi, tak bisa dibuktikan) -> TIDAK ditutup" "$(grep -c '^issue close' "$FAKE/calls")" 0
echo '[]' > "$FAKE/pulls.json"; EY; ok "tutup issue di-integrasi: tanpa PR merged -> tidak ditutup" "$(grep -c '^issue close' "$FAKE/calls")" 0
echo '[{"number":32,"merged_at":"2026-11-01T00:00:00Z"},{"number":33,"merged_at":"2026-11-01T00:00:00Z"}]' > "$FAKE/pulls.json"; EY; ok "tutup issue di-integrasi: dua PR merged -> tidak ditutup" "$(grep -c '^issue close' "$FAKE/calls")" 0
echo '[{"number":32,"merged_at":"2026-11-01T00:00:00Z"}]' > "$FAKE/pulls.json"; echo '{"merged_at":"2026-11-01T00:00:00Z","merge_commit_sha":"m","head":{"sha":"h"},"base":{"ref":"integ"}}' > "$FAKE/pull.json"
echo '[{"number":8,"labels":[{"name":"di-integrasi"},{"name":"menunggu-rilis"}]}]' > "$FAKE/integrated.json"; EY
ok "tutup issue di-integrasi: berlabel menunggu-rilis -> tidak ditutup" "$(grep -c '^issue close' "$FAKE/calls")" 0
echo '[{"number":8,"labels":[{"name":"di-integrasi"}]}]' > "$FAKE/integrated.json"; printf -- '- Kartu Done: owner.\n- Tutup issue setelah merge integrasi: ya\n- Cabang integrasi: integ\n' > "$tmp/ec/w/docs/WORKFLOW.md"
touch "$FAKE/pulls.fail"; EY; ok "tutup issue di-integrasi: REST pulls gagal -> --sync tetap exit 0 (tidak fatal), issue tidak ditutup" "$?|$(grep -c '^issue close' "$FAKE/calls")" '0|0'; rm -f "$FAKE/pulls.fail"
echo '[{"number":8,"labels":[{"name":"di-integrasi"}]}]' > "$FAKE/integrated.json"
printf -- '- Kartu Done: owner.\n- Tutup issue setelah merge integrasi: tidak\n' > "$tmp/ec/w/docs/WORKFLOW.md"; EY
ok "tutup issue di-integrasi: tidak -> tidak menutup" "$(grep -c '^issue close' "$FAKE/calls")" 0
printf -- '- Label discovery: eksplorasi\n- Label epic belum dipecah: mentah\n' > "$tmp/ec/w/docs/WORKFLOW.md"
echo '[{"number":20,"body":"- [ ] #5 a","labels":[]}]' > "$FAKE/epics.json"; echo '[{"number":5,"state":"CLOSED","labels":[{"name":"eksplorasi"}]}]' > "$FAKE/states.json"; EY
ok "label discovery dari WORKFLOW: anak 'eksplorasi' = discovery -> bukan In review" "$(grep 'item-edit' "$FAKE/calls" | grep -c 'I20.*OR')" 0
echo '[{"number":20,"body":"- [ ] #5 a","labels":[{"name":"mentah"}]}]' > "$FAKE/epics.json"; echo '[{"number":5,"state":"CLOSED","labels":[]}]' > "$FAKE/states.json"; EY
ok "label belum-dipecah dari WORKFLOW: 'mentah' -> bukan In review" "$(grep 'item-edit' "$FAKE/calls" | grep -c 'I20.*OR')" 0
printf -- '- Kartu Done: agen-setelah-merge\n' > "$tmp/ec/w/docs/WORKFLOW.md"; echo '[]' > "$FAKE/epics.json"
echo '{"items":[{"id":"I20","status":"In review","content":{"number":20,"type":"Issue"}},{"id":"I9","status":"In review","content":{"number":9,"type":"Issue"}}]}' > "$FAKE/items.json"
echo '[{"number":20,"labels":[{"name":"epic"}],"closedByPullRequestsReferences":[]},{"number":9,"labels":[],"closedByPullRequestsReferences":[]}]' > "$FAKE/closed.json"; EY
ok "Done-mirror: epic ditutup tidak ikut dicerminkan, issue biasa ya" "$(grep 'item-edit' "$FAKE/calls" | grep -c 'I9.*OD')$(grep 'item-edit' "$FAKE/calls" | grep -c 'I20')" 10
# epic-link.sh
EL() { : > "$FAKE/calls"; (cd "$tmp/ec/w" && PATH="$tmp/ecb:$PATH" bash "$root/scripts/epic-link.sh" "$@" 2>/dev/null); }
echo '- [ ] #1 x' > "$FAKE/epicbody.txt"; cp "$tmp/ecb/gh" "$tmp/ecb/gh.ok"; sed -i.bak 's#"issue edit"\*) printf.*#"issue edit"*) : ;;#' "$tmp/ecb/gh"
EL 20 7 >/dev/null; ok "epic-link: checklist gagal terpasang setelah 3 percobaan -> exit non-zero" "$([ $? -ne 0 ] && echo gagal)" gagal
mv "$tmp/ecb/gh.ok" "$tmp/ecb/gh"; chmod +x "$tmp/ecb/gh"
# epic-link.sh --check: daftar issue terbuka non-epic tanpa induk
echo '[{"number":5,"title":"a","labels":[]},{"number":6,"title":"b","labels":[]},{"number":20,"title":"[J1]","labels":[{"name":"epic"}]}]' > "$FAKE/open.json"
echo '[{"number":20,"body":"- [ ] #5 a"}]' > "$FAKE/epics.json"; rm -f "$FAKE/parent.txt"
ok "epic-link --check: #6 yatim terdaftar, #5 (di checklist) dan epic tidak" "$(EL --check | tr '\n' ' ')" "yatim: #6 b "
EL --check >/dev/null; ok "epic-link --check: exit 3 bila ada yatim" "$?" 3
echo '[{"number":20,"body":"- [ ] #5 a\n- [ ] #6 b"}]' > "$FAKE/epics.json"; EL --check >/dev/null; ok "epic-link --check: tanpa yatim -> exit 0" "$?" 0
echo '[{"number":6,"title":"b","labels":[{"name":"tanpa-induk"}]}]' > "$FAKE/open.json"; echo '[]' > "$FAKE/epics.json"; EL --check >/dev/null
ok "epic-link --check: label tanpa-induk dilewati (yatim disengaja)" "$?" 0
printf -- '- Label tanpa induk: payung\n' > "$tmp/ec/w/docs/WORKFLOW.md"
echo '[{"number":6,"title":"b","labels":[{"name":"payung"}]}]' > "$FAKE/open.json"; EL --check >/dev/null
ok "epic-link --check: nama label tanpa induk dari WORKFLOW" "$?" 0
# lock.sh: kunci per nama untuk stack bersama (Docker/Keycloak); mkdir atomik, tanpa flock (tak ada di macOS)
export TMPDIR_LOCK="$tmp/lk"; mkdir -p "$TMPDIR_LOCK"; LK() { TMPDIR="$TMPDIR_LOCK" bash "$root/scripts/lock.sh" "$@"; }
LK t --wait 2 -- true; ok "lock.sh: menjalankan perintah dan melepas kunci" "$?$([ -d "$TMPDIR_LOCK/aicrew-lock-t" ] && echo ada)" 0
( LK t -- sleep 3 ) & sleep 1; LK t --wait 1 -- true; ok "lock.sh: kunci dipegang proses lain -> habis waktu (exit 75)" "$?" 75; wait
LK t -- bash -c 'exit 7'; ok "lock.sh: meneruskan exit status perintah" "$?" 7
mkdir "$TMPDIR_LOCK/aicrew-lock-s"; echo 999999 > "$TMPDIR_LOCK/aicrew-lock-s/pid"; LK s --wait 2 -- true; ok "lock.sh: kunci basi (proses mati) diambil alih" "$?" 0
echo '- [ ] #1 x' > "$FAKE/epicbody.txt"; EL 20 6 >/dev/null
ok "epic-link: sub-issue native memakai id numerik, bukan nomor" "$(grep -c 'sub_issues -F sub_issue_id=1006' "$FAKE/calls")" 1
ok "epic-link: daftar centang ikut ditambahkan" "$(grep -c '^- \[ \] #6' "$FAKE/calls")" 1
echo '- [ ] #6 sudah' > "$FAKE/epicbody.txt"; EL 20 6 >/dev/null
ok "epic-link: idempoten untuk daftar centang" "$(grep -c 'issue edit' "$FAKE/calls")" 0
echo 20 > "$FAKE/parent.txt"; echo '- [ ] #1 x' > "$FAKE/epicbody.txt"; EL --inherit 5 9 >/dev/null
ok "epic-link --inherit: anak baru masuk epic induk sumber (native)" "$(grep -c 'sub_issues -F sub_issue_id=1009' "$FAKE/calls")" 1
rm "$FAKE/parent.txt"; echo '[{"number":20,"body":"- [ ] #5 a"}]' > "$FAKE/epics.json"; EL --inherit 5 10 >/dev/null
ok "epic-link --inherit: cadangan lewat daftar centang epic" "$(grep -c 'sub_issues -F sub_issue_id=1010' "$FAKE/calls")" 1
echo '[]' > "$FAKE/epics.json"; EL --inherit 5 11 >/dev/null; ok "epic-link --inherit: sumber yatim -> exit 3" "$?" 3
# workflow.sh: cabang integrasi lebih baru dari checkout aktif
W="$tmp/ec/wf"; mkdir -p "$W/o" "$W/c"; git init -q --bare "$W/o/r.git"; git clone -q "$W/o/r.git" "$W/c/r" 2>/dev/null
( cd "$W/c/r" && git config user.email t@t && git config user.name t && mkdir docs && printf -- 'Cabang integrasi: feat-int\nLama\n' > docs/WORKFLOW.md && git add . && git commit -qm a && git branch -M main && git push -q origin main \
  && git checkout -qb feat-int && printf -- 'Cabang integrasi: feat-int\nBaru\n' > docs/WORKFLOW.md && git commit -qam b && git push -q origin feat-int && git checkout -q main )
ok "workflow.sh: membaca versi cabang integrasi, bukan main yang basi" "$(cd "$W/c/r" && bash "$root/scripts/workflow.sh" | grep -c Baru)" 1
V="$tmp/ec/wf2"; mkdir -p "$V/o" "$V/c"; git init -q --bare "$V/o/r.git"; git clone -q "$V/o/r.git" "$V/c/r" 2>/dev/null
( cd "$V/c/r" && git config user.email t@t && git config user.name t && mkdir docs && printf -- '3. Cabang integrasi: int.v2. Issue yang saling bergantung\nLama\n' > docs/WORKFLOW.md && git add . && git commit -qm a && git branch -M main && git push -q origin main \
  && git checkout -qb int.v2 && printf -- '3. Cabang integrasi: int.v2. Issue yang saling bergantung\nBaru\n' > docs/WORKFLOW.md && git commit -qam b && git push -q origin int.v2 && git checkout -q main )
ok "workflow.sh: titik penutup kalimat tidak ikut nama cabang (titik di tengah tetap)" "$(cd "$V/c/r" && bash "$root/scripts/workflow.sh" | grep -c Baru)" 1
ok "workflow.sh: tanpa cabang integrasi -> berkas lokal" "$(cd "$tmp/ec/w" && printf 'Halo\n' > docs/WORKFLOW.md && bash "$root/scripts/workflow.sh")" Halo
grep -q 'epic-link.sh' skills/breakdown/SKILL.md && grep -q 'epic-link.sh --inherit' skills/orchestrate/SKILL.md && grep -q 'Close issues after integration merge' templates/WORKFLOW.md && grep -q 'native sub-issues' README.md; ok "0.6.0: skill, templat WORKFLOW dan README menyebut epic-link/inherit/tutup issue" $? 0
grep -q 'Journey = epic = parent' README.md && grep -q 'Parent issue' README.md && grep -q 'Parent issue' scripts/board-init.sh && grep -q 'epic-link.sh --check' skills/orchestrate/SKILL.md; ok "0.6.1: README konsep, langkah UI manual, skill menyebut --check" $? 0
grep -q 'lock.sh' skills/orchestrate/SKILL.md && grep -q 'No-parent label' templates/WORKFLOW.md && grep -q 'lock.sh' README.md; ok "0.6.3: skill, templat WORKFLOW dan README menyebut lock.sh dan tanpa-induk" $? 0
# 4d. journey otomatis: skill prd menggali journey saat diskusi; breakdown mengusulkan journey bila PRD belum punya
cd "$root" || exit 1
grep -q 'Journeys' skills/prd/SKILL.md && grep -q 'infrastruktur' skills/prd/SKILL.md && grep -qi 'what can a user accomplish' skills/prd/SKILL.md; ok "prd: menggali journey, tiap kebutuhan masuk journey atau infrastruktur" $? 0
grep -q 'When the PRD does not yet have Journeys' skills/breakdown/SKILL.md && grep -q 'Proposed journeys' skills/breakdown/SKILL.md && grep -qi 'owner approval' skills/breakdown/SKILL.md; ok "breakdown: mengusulkan journey dari kebutuhan dan issue lama, minta persetujuan" $? 0
! grep -q 'bila PRD punya bagian Journeys' skills/breakdown/SKILL.md; ok "breakdown: epic tidak lagi dilewati diam-diam tanpa Journeys" $? 0
cd "$root" || exit 1

# 3i. scripts/ghx.sh: deteksi batas GraphQL dan cadangan REST (gh palsu, tanpa jaringan)
mkdir -p "$tmp/rl/bin" "$tmp/rl/w"; git init -q "$tmp/rl/w"; cat > "$tmp/rl/bin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$FAKE/calls"
case "$1" in issue|project|repo|pr) [ "${GHX_SIM:-0}" = 1 ] && { echo "GraphQL: API rate limit already exceeded for user ID 1" >&2; exit 1; } ;; esac
[ "${ERR404:-0}" = 1 ] && case "$1" in issue|project|repo|pr) echo "HTTP 404: Not Found" >&2; exit 1 ;; esac
case "$*" in
  "repo view"*) echo o/viewed ;;
  "api users/o -q"*) echo "${OWNER_TYPE:-User}" ;;
  "api graphql"*) printf 'HTTP/2.0 200 OK\nX-Ratelimit-Remaining: %s\n' "${REMAINING:-0}"; [ "${NORESET:-0}" = 1 ] || echo 'X-Ratelimit-Reset: 1793490517' ;;
  "issue list"*) echo '[]' ;;
  "api repos/o/r/issues?"*) [ "${RESTFAIL:-0}" = 1 ] && { echo "HTTP 500" >&2; exit 1; }
    a="$*"; p="${a##*page=}"; p="${p%%&*}"; f="$FAKE/issues.json"; case "$a" in *labels=epic*) [ -f "$FAKE/issues-epic.json" ] && f="$FAKE/issues-epic.json" ;; esac
    jq -c ".[$(((p-1)*100)):$((p*100))]" "$f" ;;
  "api repos/o/r/pulls?"*) echo '[{"number":90,"merged_at":"2026-11-01T00:00:00Z"}]' ;;
  "api repos/o/r/pulls/"*) echo '{"merged_at":"2026-11-01T00:00:00Z","merge_commit_sha":"m","head":{"sha":"h"},"base":{"ref":"integ"}}' ;;
  "api repos/o/r/issues/"*"/parent"*) echo "HTTP 404: Not Found" >&2; exit 1 ;;
  "api repos/o/r/issues/7") cat "$FAKE/issue7.json" ;;
  "api repos/o/r/issues/"[59]) a="$*"; n="${a##*/}"; echo "{\"id\":${n}000,\"body\":\"\"}" ;;
  "project item-list"*) echo '{"items":[]}' ;;
  "project view"*) echo PID ;;
  "project field-list"*) echo '{"fields":[{"name":"Status","id":"F1","options":[{"name":"Done","id":"OD"}]}]}' ;;
  "project item-add"*) echo '{"id":"PVTI_new"}' ;;
  "api "*"/projectsV2/3/"*) [ -n "${PROJ_ERR:-}" ] && { echo "gh: Not Found (HTTP $PROJ_ERR)" >&2; echo '{"message":"Not Found"}'; exit 1; }
    case "$*" in
      *"/fields"*) cat "$FAKE/fields.json" ;;
      *"/items?"*) a="$*"; p="${a##*page=}"; p="${p%%&*}"; jq -c ".[$(((p-1)*100)):$((p*100))]" "$FAKE/pitems.json" ;;
      "api -X POST "*) case "$(cat "$FAKE/postmode" 2>/dev/null)" in
        exists) echo "gh: Content already exists in this project (HTTP 422)" >&2; echo '{"message":"Content already exists in this project"}'; exit 1 ;;
        other) echo "gh: Validation Failed (HTTP 422)" >&2; echo '{"message":"Validation Failed"}'; exit 1 ;;
        *) echo '{"id":555}' ;; esac ;;
      "api -X PATCH "*) cat > "$FAKE/patch.json"; echo '{}' ;;
    esac ;;
  "api -X "*) for a in "$@"; do case "$a" in body=*) printf '%s' "${a#body=}" > "$FAKE/body.out"
    case "$*" in "api -X PATCH repos/o/r/issues/7"*) jq -n --arg b "${a#body=}" '{body:$b}' > "$FAKE/issue7.json" ;; esac ;; esac; done ;;
esac
EOF
chmod +x "$tmp/rl/bin/gh"; export FAKE="$tmp/rl"; : > "$FAKE/calls"
RL() { (cd "$tmp/rl/w" && PATH="$tmp/rl/bin:$PATH" bash -c 'source "$1/scripts/ghx.sh" || exit 99; shift; "$@"' _ "$root" "$@"); }
r=""; for t in "GraphQL: API rate limit already exceeded" "RATE_LIMIT" "graphql_rate_limit" "Unknown owner type"; do RL ghx_is_limit "$t" 2>/dev/null; r="$r$?"; done
ok "ghx_is_limit: 4 teks pemicu" "$r" 0000
RL ghx_is_limit "HTTP 404: Not Found" 2>/dev/null; ok "ghx_is_limit: 404 bukan batas" $? 1
ok "ghx_repo: GH_REPO menang" "$(export GH_REPO=x/y; RL ghx_repo 2>/dev/null)" x/y
git -C "$tmp/rl/w" remote add origin git@github.com:a/b.git; ok "ghx_repo: batas -> remote ssh" "$(export GHX_SIM=1; RL ghx_repo 2>/dev/null)" a/b
git -C "$tmp/rl/w" remote set-url origin https://github.com/a/b; ok "ghx_repo: batas -> remote https" "$(export GHX_SIM=1; RL ghx_repo 2>/dev/null)" a/b
git -C "$tmp/rl/w" remote set-url origin https://github.com/a/b.git; ok "ghx_repo: batas -> remote https .git" "$(export GHX_SIM=1; RL ghx_repo 2>/dev/null)" a/b
ok "ghx_repo: tanpa batas -> gh repo view (perilaku lama), remote origin diabaikan" "$(RL ghx_repo 2>/dev/null)" o/viewed
git -C "$tmp/rl/w" remote set-url origin git@github.com-work:a/b.git; ok "ghx_repo: batas -> remote dengan alias host" "$(export GHX_SIM=1; RL ghx_repo 2>/dev/null)" a/b
git -C "$tmp/rl/w" remote remove origin; ok "ghx_repo: tanpa remote -> gh repo view" "$(RL ghx_repo 2>/dev/null)" o/viewed
(export GHX_SIM=1; RL ghx_repo >/dev/null 2>&1); ok "ghx_repo: batas tanpa remote -> exit non-0" $? 1
ok "ghx_gql: sukses meneruskan stdout" "$(RL ghx_gql gh issue list --json number 2>/dev/null)" '[]'
ok "ghx_gql: batas -> exit 75 dan GHX_REST=1" "$(export GHX_SIM=1; RL eval 'ghx_gql gh issue list; echo "rc=$? rest=${GHX_REST:-0}"' 2>/dev/null)" "rc=75 rest=1"
(export GHX_SIM=1; RL ghx_gql gh issue list >/dev/null 2>"$tmp/rl/err"); ok "ghx_gql: satu baris pengumuman" "$(grep -c 'mode cadangan REST' "$tmp/rl/err")" 1
ok "ghx_gql: 404 -> exit asli, GHX_REST tidak diset" "$(export ERR404=1; RL eval 'ghx_gql gh issue list; echo "rc=$? rest=${GHX_REST:-0}"' 2>/dev/null)" "rc=1 rest=0"
ok "ghx_reset_time: epoch 1793490517 -> 23:48:37" "$(RL ghx_reset_time 2>/dev/null)" 23:48:37
ok "ghx_owner_base: User" "$(RL ghx_owner_base o 2>/dev/null)" users/o
ok "ghx_owner_base: Organization" "$(export OWNER_TYPE=Organization; RL ghx_owner_base o 2>/dev/null)" orgs/o
ok "ghx_explain_limit: Remaining 0 -> penyebab dan jam reset" "$(RL ghx_explain_limit 2>/dev/null | grep -c 'batas GraphQL GitHub habis; reset 23:48:37 UTC')" 1
ok "ghx_explain_limit: Remaining > 0 -> diam" "$(export REMAINING=7; RL ghx_explain_limit 2>/dev/null)" ""

# 3i-2. ghx: operasi issue (GraphQL identik; batas -> REST sekali)
git -C "$tmp/rl/w" remote add origin https://github.com/o/r.git
jq -n '[range(1;151)|{number:.,title:"t\(.)",body:(if .%7==0 then null else "b" end),state:"open",labels:[{name:"epic"}]}+(if .%5==0 then {pull_request:{url:"x"}} else {} end)]' > "$FAKE/issues.json"
echo '{"body":null}' > "$FAKE/issue7.json"
: > "$FAKE/calls"; RL ghx_issues open epic 100 number,body >/dev/null 2>&1
ok "ghx_issues: tanpa batas = panggilan identik" "$(grep -c '^issue list --state open --label epic --limit 100 --json number,body$' "$FAKE/calls")" 1
R="$(export GHX_SIM=1; RL ghx_issues open epic 100 number,body 2>/dev/null)"
ok "ghx_issues: batas -> REST tepat limit, tanpa PR" "$(jq 'length' <<<"$R")/$(jq '[.[]|select(.number%5==0)]|length' <<<"$R")" 100/0
ok "ghx_issues: REST state huruf besar" "$(jq -r '.[0].state' <<<"$R")" OPEN
ok "ghx_issues: REST body null -> teks kosong" "$(jq -c '[.[]|select(.number==7)|.body]' <<<"$R")" '[""]'
: > "$FAKE/calls"; (export GHX_SIM=1; RL eval 'set -euo pipefail; a="$(ghx_issues open epic 100 number,body)"; b="$(ghx_issues open epic 100 number,body)"; :' >/dev/null 2>&1)
ok "ghx_issues: setelah batas (di bawah set -e), panggilan berikutnya tidak memanggil 'issue list'" "$(grep -c '^issue list' "$FAKE/calls")" 1
: > "$FAKE/calls"; (export GHX_SIM=1 RESTFAIL=1; RL ghx_issues open epic 100 number,body >/dev/null 2>&1); rc=$?
ok "ghx_issues: REST juga gagal -> exit non-0 tanpa loop" "$([ $rc != 0 ] && echo gagal)/$(grep -c '^api repos/o/r/issues?' "$FAKE/calls")" gagal/1
: > "$FAKE/calls"; (export ERR404=1; RL ghx_issues open epic 100 number,body >/dev/null 2>&1); rc=$?
ok "ghx_issues: 404 bukan batas -> tanpa fallback REST" "$([ $rc != 0 ] && echo gagal)/$(grep -c '^api repos' "$FAKE/calls")" gagal/0
ok "ghx_issue_body: REST body null -> teks kosong, bukan 'null'" "$(export GHX_SIM=1; RL ghx_issue_body 7 2>/dev/null)" ""
echo '{"body":"abc"}' > "$FAKE/issue7.json"; ok "ghx_issue_body: REST teks" "$(export GHX_SIM=1; RL ghx_issue_body 7 2>/dev/null)" abc
B='a "q" $HOME `x`'$'\n''- [ ] #5'
(export GHX_SIM=1; RL ghx_issue_set_body 7 "$B" >/dev/null 2>&1); ok "ghx_issue_set_body: badan utuh via REST" "$(cat "$FAKE/body.out")" "$B"
: > "$FAKE/calls"; (export GHX_SIM=1; RL ghx_issue_close 7 "Sudah masuk" >/dev/null 2>&1)
ok "ghx_issue_close: REST = komentar lalu tutup" "$(grep -E '^api -X (POST|PATCH) repos/o/r/issues/7' "$FAKE/calls" | awk '{print $3}' | tr '\n' ' ')" "POST PATCH "

# 3i-3. epic-link.sh memakai pustaka: GraphQL diblokir -> REST
jq -n '[{number:1,title:"E",body:"- [ ] #3",state:"open",labels:[{name:"epic"}]},{number:2,title:"orfan",body:"",state:"open",labels:[]},{number:3,title:"anak",body:"",state:"open",labels:[]}]' > "$FAKE/issues.json"; jq -c '[.[0]]' "$FAKE/issues.json" > "$FAKE/issues-epic.json"
out="$(cd "$tmp/rl/w" && GHX_SIM=1 PATH="$tmp/rl/bin:$PATH" bash "$root/scripts/epic-link.sh" --check 2>/dev/null)"; rc=$?
ok "epic-link --check: GraphQL diblokir -> yatim lewat REST, exit 3" "$rc|$out" "3|yatim: #2 orfan"
echo '{"body":"- [ ] #4"}' > "$FAKE/issue7.json"
out="$(cd "$tmp/rl/w" && GHX_SIM=1 PATH="$tmp/rl/bin:$PATH" bash "$root/scripts/epic-link.sh" 7 9 2>/dev/null)"
ok "epic-link <epic> <anak>: GraphQL diblokir -> daftar centang lewat REST" "$out|$(jq -r .body "$FAKE/issue7.json" | tail -1)" "epic-link: #9 -> epic #7|- [ ] #9"

# 3i-4. ghx: operasi kartu project (GraphQL identik; batas -> REST; id GraphQL string vs REST angka)
FU='[{"id":434173138,"name":"Title","data_type":"title"},{"id":434173140,"name":"Status","data_type":"single_select","options":[{"id":"f75ad846","name":"Backlog"},{"id":"df73e18b","name":"In review"},{"id":"98236657","name":"Done"}]}]'
FO='[{"id":434173138,"name":{"html":"Title","raw":"Title"}},{"id":434173140,"name":{"html":"Status","raw":"Status"},"options":[{"id":"f75ad846","name":{"html":"Backlog","raw":"Backlog"}},{"id":"df73e18b","name":{"html":"In review","raw":"In review"}},{"id":"98236657","name":{"html":"Done","raw":"Done"}}]}]'
echo "$FU" > "$FAKE/fields.json"
echo '[{"id":285528753,"node_id":"PVTI_x","content_type":"Issue","content":{"number":5},"fields":[{"id":434173140,"value":{"id":"df73e18b","name":{"html":"In review","raw":"In review"}}}]},{"id":285528754,"node_id":"PVTI_y","content_type":"Issue","content":{"number":6},"fields":[]}]' > "$FAKE/pitems.json"
: > "$FAKE/calls"; ok "ghx_items: tanpa batas = panggilan identik" "$(RL ghx_items o 3 2>/dev/null)|$(grep -c '^project item-list 3 --owner o --limit 200 --format json$' "$FAKE/calls")" '{"items":[]}|1'
ok "ghx_items: REST user (nama kolom string)" "$(export GHX_SIM=1; RL ghx_items o 3 2>/dev/null | jq -c '[.items[]|[.content.number,.content.type,.status]]')" '[[5,"Issue","In review"],[6,"Issue",null]]'
echo "$FO" > "$FAKE/fields.json"
: > "$FAKE/calls"; (export GHX_SIM=1 OWNER_TYPE=Organization; RL ghx_items o 3 >/dev/null 2>&1); ok "ghx_items: REST meminta Status dengan fields[]=<id> (bentuk dokumentasi, teruji di org)" "$(grep -c 'items?per_page=100&fields\[\]=434173140&page=1' "$FAKE/calls")" 1
ok "ghx_items: REST org (nama kolom {raw})" "$(export GHX_SIM=1 OWNER_TYPE=Organization; RL ghx_items o 3 2>/dev/null | jq -c '[.items[]|[.content.number,.status]]')" '[[5,"In review"],[6,null]]'
ok "ghx_status_field: REST org, opsi dinormalkan" "$(export GHX_SIM=1 OWNER_TYPE=Organization; RL ghx_status_field o 3 2>/dev/null | jq -c '[.id,(.options|map(.name))]')" '[434173140,["Backlog","In review","Done"]]'
echo "$FU" > "$FAKE/fields.json"
ok "ghx_status_field: REST user, opsi dinormalkan" "$(export GHX_SIM=1; RL ghx_status_field o 3 2>/dev/null | jq -c '[.id,(.options|map(.name))]')" '[434173140,["Backlog","In review","Done"]]'
ok "ghx_status_field: GraphQL = panggilan identik" "$(RL ghx_status_field o 3 2>/dev/null | jq -r .id)" F1
: > "$FAKE/calls"; ok "ghx_card_add: GraphQL = item-add identik" "$(RL ghx_card_add o 3 5 2>/dev/null)|$(grep -c '^project item-add 3 --owner o --url https://github.com/o/viewed/issues/5 --format json$' "$FAKE/calls")" 'PVTI_new|1'
: > "$FAKE/calls"; rm -f "$FAKE/postmode"
ok "ghx_card_add: REST sukses, id kartu dari respons" "$(export GHX_SIM=1; RL ghx_card_add o 3 9 2>/dev/null)" 555
ok "ghx_card_add: REST memakai id NUMERIK issue" "$(grep -c -- '-X POST users/o/projectsV2/3/items -f type=Issue -F id=9000' "$FAKE/calls")" 1
echo exists > "$FAKE/postmode"
ok "ghx_card_add: 422 already exists = sukses, id dari daftar" "$(export GHX_SIM=1; RL ghx_card_add o 3 5 2>/dev/null)" 285528753
echo other > "$FAKE/postmode"; (export GHX_SIM=1; RL ghx_card_add o 3 5 >/dev/null 2>&1); rc=$?
ok "ghx_card_add: 422 selain already exists -> exit non-0" "$([ $rc != 0 ] && [ $rc != 78 ] && echo gagal)" gagal
rm -f "$FAKE/postmode"
(export GHX_SIM=1; RL ghx_card_set o 3 285528753 434173140 df73e18b >/dev/null 2>&1)
ok "ghx_card_set: REST body PATCH persis" "$(jq -c . "$FAKE/patch.json")" '{"fields":[{"id":434173140,"value":"df73e18b"}]}'
: > "$FAKE/calls"; rm -f "$FAKE/patch.json"; (export GHX_SIM=1; RL ghx_card_set o 3 PVTI_x PVTSSF_abc df73e18b >/dev/null 2>&1)
ok "ghx_card_set: id GraphQL (string) diterjemahkan ke id REST" "$(grep -c -- '-X PATCH users/o/projectsV2/3/items/285528753' "$FAKE/calls")|$(jq -c '.fields[0].id' "$FAKE/patch.json")" '1|434173140'
: > "$FAKE/calls"; ok "ghx_card_set: GraphQL = project view lalu item-edit" "$(RL ghx_card_set o 3 PVTI_x F1 OD >/dev/null 2>&1; grep -cE '^project (view 3 --owner o --format json -q .id|item-edit --id PVTI_x --project-id PID --field-id F1 --single-select-option-id OD)$' "$FAKE/calls")" 2
(export GHX_SIM=1 PROJ_ERR=404; RL ghx_items o 3 >/dev/null 2>"$tmp/rl/err"); rc=$?
ok "ghx_items: REST kartu 404 -> exit 77 dengan petunjuk scope project" "$rc|$(grep -c "scope 'project'" "$tmp/rl/err")" '77|1'

# 3i-4b. board.sh: argumen kurang -> Pemakaian + nama argumen di stderr, exit 64 (bukan "line 8: 2: nomor project")
for a in "--sync" "o 3" "o 3 5"; do
  bash "$root/scripts/board.sh" $a >/dev/null 2>"$tmp/bu.err"; rc=$?
  ok "board '$a': argumen kurang -> exit 64" "$rc" 64
  ok "board '$a': stderr memuat Pemakaian dan <owner> <proj>" "$(grep -c 'Pemakaian.*<owner> <proj>' "$tmp/bu.err")" 1
done

# 3i-5. board.sh memakai pustaka: batas -> REST; langkah khusus GraphQL dilewati dengan PERINGATAN
mkdir -p "$tmp/rl/w/docs"; BD() { (cd "$tmp/rl/w" && PATH="$tmp/rl/bin:$PATH" bash "$root/scripts/board.sh" "$@"); }
printf -- '- Kartu Done: agen-setelah-merge.\n' > "$tmp/rl/w/docs/WORKFLOW.md"
: > "$FAKE/calls"; rm -f "$FAKE/patch.json" "$FAKE/body.out"
(export GHX_SIM=1; BD o 3 --sync >"$tmp/rl/out" 2>"$tmp/rl/err"); rc=$?
ok "board --sync: batas -> exit 0, status epic dipindah lewat REST (Backlog)" "$rc|$(jq -c '.fields[0].value' "$FAKE/patch.json" 2>/dev/null)" '0|"f75ad846"'
ok "board --sync: batas -> PERINGATAN 1 langkah dilewati" "$(grep -c 'PERINGATAN: 1 langkah dilewati (batas GraphQL), jalankan --sync lagi setelah reset' "$tmp/rl/err")" 1
ok "board --sync: anak proses tidak memanggil GraphQL lagi (hanya satu percobaan 'project')" "$(grep -c '^project ' "$FAKE/calls")" 1
ok "board --sync: komentar progres epic tetap ditulis" "$(cat "$FAKE/body.out")" $'<!-- aicrew-progress -->\naicrew-progress: 0/1 Done'
: > "$FAKE/calls"; (BD o 3 --sync >"$tmp/rl/out" 2>"$tmp/rl/err"); rc=$?
ok "board --sync: tanpa batas -> exit 0 tanpa PERINGATAN" "$rc|$(grep -c PERINGATAN "$tmp/rl/err")" '0|0'
printf -- '- Kartu Done: agen-setelah-merge.\n- Tutup issue setelah merge integrasi: ya\n- Cabang integrasi: integ\n' > "$tmp/rl/w/docs/WORKFLOW.md"
: > "$FAKE/calls"; rm -f "$FAKE/patch.json"
(export GHX_SIM=1 PROJ_ERR=404; BD o 3 --sync >"$tmp/rl/out" 2>"$tmp/rl/err"); rc=$?
ok "board --sync: REST kartu 404 -> exit 0, 2 langkah dilewati, tidak ada PATCH kartu, tutup issue di-integrasi tetap jalan" "$rc|$(grep -c 'PERINGATAN: 2 langkah dilewati' "$tmp/rl/err")|$([ -e "$FAKE/patch.json" ] && echo patch || echo nopatch)|$(grep -c 'PATCH repos/o/r/issues/[23] -f state=closed' "$FAKE/calls")|$(grep -c -- '-X POST repos/o/r/issues/1/comments' "$FAKE/calls")" '0|1|nopatch|2|0'
ok "board <owner> <n> <issue> Done: batas -> PATCH opsi Done via REST" "$(export GHX_SIM=1; BD o 3 5 Done 2>/dev/null)|$(jq -c '.fields[0].value' "$FAKE/patch.json")" 'board: #5 -> Done|"98236657"'
(export GHX_SIM=1 PROJ_ERR=403; BD o 3 5 Done >/dev/null 2>"$tmp/rl/err"); rc=$?
ok "board <owner> <n> <issue> Done: REST kartu 403 -> exit non-0 dengan petunjuk scope" "$([ $rc != 0 ] && echo gagal)|$(grep -c "scope 'project'" "$tmp/rl/err")" 'gagal|1'

# 3i-6. pr-merge-check.sh: tetap menolak saat GraphQL habis, tetapi menjelaskan penyebab dan jam reset
PM() { (cd "$tmp/rl/w" && GH_REPO=o/r PATH="$tmp/rl/bin:$PATH" bash "$root/scripts/pr-merge-check.sh" 15 "${PMDST:-integ}" 2>&1); }
out="$(export GHX_SIM=1; PM)"; rc=$?
ok "pr-merge-check (#113): GraphQL habis -> gerbang tetap lewat REST, lulus dengan PERINGATAN" "$rc|$(grep -c '^PERINGATAN: GraphQL habis' <<<"$out")|$(grep -c '^ok: gerbang lolos' <<<"$out")" '0|1|1'
out="$(export GHX_SIM=1; PMDST=main PM)"; rc=$?
ok "pr-merge-check (#113): GraphQL habis + basis salah -> tetap ditolak, jam reset dijelaskan" "$rc|$(grep -c '^GAGAL: basis' <<<"$out")|$(grep -c 'batas GraphQL GitHub habis; reset 23:48:37 UTC' <<<"$out")" '1|1|1'
out="$(export GHX_SIM=1 NORESET=1; PMDST=main PM)"; rc=$?
ok "pr-merge-check: header reset hilang -> tetap menolak, pesan batas tanpa jam" "$rc|$(grep -c 'batas GraphQL GitHub habis\. Tunggu' <<<"$out")|$(grep -c 'reset 23' <<<"$out")" '1|1|0'
out="$(export REMAINING=7; PMDST=main PM)"; rc=$?
ok "pr-merge-check: kegagalan biasa (basis salah) -> tanpa baris Penyebab" "$rc|$(grep -c '^GAGAL: basis' <<<"$out")|$(grep -c '^Penyebab' <<<"$out")" '1|1|0'

# 3i-7. README menjelaskan mode cadangan REST dan perilakunya
grep -q 'mode cadangan REST' README.md && grep -q 'langkah dilewati' README.md; ok "README: mode cadangan REST dan PERINGATAN langkah dilewati" $? 0

# 3i-8. perbaikan hasil review akhir
jq -n '[range(1;101)|{number:.,title:"t",body:("x"*12000),state:"open",labels:[]}]' > "$FAKE/issues.json"
R="$(export GHX_SIM=1; RL ghx_issues open - 100 number,body 2>/dev/null)"
ok "ghx_issues: halaman REST >1 MB tidak melewati batas argumen" "$(jq 'length' <<<"$R" 2>/dev/null)" 100
jq -n '[range(1;101)|{id:.,node_id:"n\(.)",content_type:"Issue",content:{number:.},fields:[{id:434173140,value:{name:{raw:"Done"}}}],pad:("x"*12000)}]' > "$FAKE/pitems.json"; echo "$FU" > "$FAKE/fields.json"
ok "ghx_items: halaman REST >1 MB" "$(export GHX_SIM=1; RL ghx_items o 3 2>/dev/null | jq '.items|length')" 100
ok "ghx: GHX_STATE tidak berbasis PID" "$(RL eval 'case "$GHX_STATE" in *.$$) echo pid ;; *) echo acak ;; esac')" acak
D="$(mktemp -d)"; (export TMPDIR="$D" GHX_SIM=1; RL ghx_gql gh issue list >/dev/null 2>&1; PM >/dev/null 2>&1)
ok "ghx: tidak ada berkas status tersisa" "$(ls "$D" | wc -l | tr -d ' ')" 0; rm -rf "$D"

# 3j-1. cve-check.sh --list: pengurai lockfile (tanpa jaringan)
mkdir -p "$tmp/cve"; CV="bash $root/scripts/cve-check.sh"
cat > "$tmp/cve/package-lock.json" <<'EOF'
{"lockfileVersion":3,"packages":{"":{"name":"x"},"node_modules/lodash":{"version":"4.17.15"},"node_modules/@scope/pkg":{"version":"1.2.3"},"node_modules/a/node_modules/lodash":{"version":"3.0.0"},"node_modules/jest":{"version":"29.0.0","dev":true},"node_modules/ln":{"link":true}}}
EOF
L() { $CV --list "$1" 2>"$tmp/cve/err" | tr '\t' ':' | paste -sd'|' -; }
ok "cve --list npm: nama dari node_modules terdalam, dev:true -> dev, link dilewati" "$(L "$tmp/cve/package-lock.json")" 'npm:@scope/pkg:1.2.3:prod|npm:jest:29.0.0:dev|npm:lodash:3.0.0:prod|npm:lodash:4.17.15:prod'
echo '{"lockfileVersion":1,"dependencies":{"a":{"version":"1.0.0"}}}' > "$tmp/cve/v1/package-lock.json" 2>/dev/null || { mkdir -p "$tmp/cve/v1"; echo '{"lockfileVersion":1,"dependencies":{"a":{"version":"1.0.0"}}}' > "$tmp/cve/v1/package-lock.json"; }
ok "cve --list npm lockfileVersion 1 -> kosong + 'tidak lengkap'" "$(L "$tmp/cve/v1/package-lock.json")|$(grep -c 'tidak lengkap' "$tmp/cve/err")" '|1'
mkdir -p "$tmp/cve/go"; printf 'module example.com/m\n\ngo 1.21\n\nrequire (\n\tgolang.org/x/net v0.7.0\n\t// komentar\n\tgithub.com/pkg/errors v0.9.1 // indirect\n)\n\nrequire github.com/google/uuid v1.3.0\n' > "$tmp/cve/go/go.mod"
ok "cve --list go.mod: blok dan baris tunggal, awalan v dibuang, indirect tetap prod" "$(L "$tmp/cve/go/go.mod")" 'Go:github.com/google/uuid:1.3.0:prod|Go:github.com/pkg/errors:0.9.1:prod|Go:golang.org/x/net:0.7.0:prod'
mkdir -p "$tmp/cve/py"; printf '# komentar\nDjango==3.0\nrequests[security]==2.0.0 --hash=sha256:abc\nFlask_Login==0.5.0 ; python_version > "3"\nnumpy>=1.0\n-r other.txt\ngit+https://example.com/x.git#egg=x\n' > "$tmp/cve/py/requirements.txt"
ok "cve --list requirements: nama==versi, extras/hash dibuang, bentuk lain dilewati dan dihitung" "$(L "$tmp/cve/py/requirements.txt")|$(grep -c 'tidak lengkap: 3 baris' "$tmp/cve/err")" 'PyPI:django:3.0:prod|PyPI:flask-login:0.5.0:prod|PyPI:requests:2.0.0:prod|1'
printf 'pytest==7.0.0\n' > "$tmp/cve/py/requirements-dev.txt"; ok "cve --list requirements-dev.txt -> lingkup dev" "$(L "$tmp/cve/py/requirements-dev.txt")" 'PyPI:pytest:7.0.0:dev'
echo "gem 'rails'" > "$tmp/cve/Gemfile"; $CV --list "$tmp/cve/Gemfile" >/dev/null 2>&1; ok "cve --list Gemfile -> exit 64" $? 64

# 3j-2. cve-check.sh: kueri OSV (curl palsu), pengelompokan alias, severity, kode keluar
export CVE_FIX="$tmp/cve/fix"; mkdir -p "$CVE_FIX" "$tmp/cve/bin" "$tmp/cve/w"
cat > "$tmp/cve/bin/curl" <<'EOF'
#!/usr/bin/env bash
d=""; while [ $# -gt 0 ]; do [ "$1" = -d ] && { d="$2"; break; }; shift; done
[ "${CVE_DOWN:-0}" = 1 ] && exit 7
[ "${CVE_HTTP:-0}" != 0 ] && exit "$CVE_HTTP"
e="$(jq -r .package.ecosystem <<<"$d")"; n="$(jq -r .package.name <<<"$d")"; v="$(jq -r .version <<<"$d")"; t="$(jq -r '.page_token // ""' <<<"$d")"
echo "$e $n $v $t" >> "$CVE_FIX/calls"; [ -n "${CVE_SLOW:-}" ] && sleep "$CVE_SLOW"
k="$(printf '%s_%s_%s' "$e" "$n" "$v" | tr '/@' '__')"; f="$CVE_FIX/$k${t:+.$t}.json"
if [ -f "$f" ]; then cat "$f"; else echo '{}'; fi
EOF
chmod +x "$tmp/cve/bin/curl"
FX() { printf '%s' "$4" > "$CVE_FIX/$(printf '%s_%s_%s' "$1" "$2" "$3" | tr '/@' '__').json"; }   # eco nama versi json
CK() { (PATH="$tmp/cve/bin:$PATH" $CV "$@"); }
LOCK() { jq -n --arg n "$1" --arg v "$2" --argjson d "${3:-false}" '{lockfileVersion:3,packages:{"":{},("node_modules/"+$n):({version:$v}+(if $d then {dev:true} else {} end))}}' > "$tmp/cve/w/package-lock.json"; }   # nome versao [dev]
V() { jq -nc --arg id "$1" --arg al "$2" --arg sv "$3" '{id:$id,aliases:($al|split(",")|map(select(.!=""))),database_specific:(if $sv=="" then {} else {severity:$sv} end)}'; }   # id aliases severity
: > "$CVE_FIX/calls"; LOCK lodash 4.17.15
out="$(CK "$tmp/cve/w/package-lock.json" 2>/dev/null)"; ok "cve: bersih -> exit 0, tanpa keluaran" "$?|$out" '0|'
FX npm lodash 4.17.15 "{\"vulns\":[$(V GHSA-aaaa-1111-bbbb CVE-2020-28500 HIGH)]}"
out="$(CK "$tmp/cve/w/package-lock.json" 2>/dev/null)"; rc=$?; ok "cve: HIGH prod -> exit 1 dan baris 9 kolom persis" "$rc|$(tr '\t' '|' <<<"$out")" '1|lodash|4.17.15|GHSA-aaaa-1111-bbbb|CVE-2020-28500|HIGH|prod|-|tanpa-perbaikan|baru'
LOCK @scope/pkg 1.2.3; FX npm @scope/pkg 1.2.3 "{\"vulns\":[$(V GHSA-cccc-2222-dddd CVE-2021-1 CRITICAL)]}"
out="$(CK "$tmp/cve/w/package-lock.json" 2>/dev/null)"; rc=$?; ok "cve: nama berskop @scope/pkg -> kueri dan keluaran benar" "$rc|$(cut -f1,5 <<<"$out" | tr '\t' '|')" '1|@scope/pkg|CRITICAL'
mkdir -p "$tmp/cve/w/go"; printf 'module m\n\nrequire golang.org/x/net v0.7.0\n' > "$tmp/cve/w/go/go.mod"
FX Go golang.org/x/net 0.7.0 "{\"vulns\":[$(V GO-2023-1988 GHSA-2wrh-6pvc-2jm9,CVE-2023-39325 ""),$(V GHSA-2wrh-6pvc-2jm9 CVE-2023-39325 HIGH)]}"
out="$(CK "$tmp/cve/w/go/go.mod" 2>/dev/null)"; rc=$?; ok "cve: GO- tanpa severity memakai kembaran GHSA, satu baris, path Go" "$rc|$(grep -c . <<<"$out")|$(cut -f1,3,4,5 <<<"$out" | tr '\t' '|')" '1|1|golang.org/x/net|GHSA-2wrh-6pvc-2jm9|CVE-2023-39325|HIGH'
mkdir -p "$tmp/cve/w/py"; printf 'oldlib==1.0\n' > "$tmp/cve/w/py/requirements.txt"; FX PyPI oldlib 1.0 "{\"vulns\":[$(V PYSEC-2020-1 CVE-2020-9 "")]}"
out="$(CK "$tmp/cve/w/py/requirements.txt" 2>/dev/null)"; rc=$?; ok "cve: tanpa kembaran -> UNKNOWN dan exit 1" "$rc|$(cut -f5 <<<"$out")" '1|UNKNOWN'
LOCK midlib 2.0; FX npm midlib 2.0 "{\"vulns\":[$(V GHSA-eeee-3333-ffff CVE-2022-2 MODERATE)]}"
out="$(CK "$tmp/cve/w/package-lock.json" 2>/dev/null)"; rc=$?; ok "cve: MODERATE prod -> exit 0 dengan baris" "$rc|$(cut -f5 <<<"$out")" '0|MODERATE'
LOCK devlib 3.0 true; FX npm devlib 3.0 "{\"vulns\":[$(V GHSA-gggg-4444-hhhh CVE-2022-3 HIGH)]}"
out="$(CK "$tmp/cve/w/package-lock.json" 2>/dev/null)"; rc=$?; ok "cve: HIGH dev -> exit 0 dengan baris" "$rc|$(cut -f5,6 <<<"$out" | tr '\t' '|')" '0|HIGH|dev'
LOCK lodash 4.17.15; (export CVE_DOWN=1; CK "$tmp/cve/w/package-lock.json" >/dev/null 2>"$tmp/cve/err"); rc=$?
ok "cve: OSV mati -> exit 2 dan pesan" "$rc|$(grep -c 'OSV tidak terjangkau' "$tmp/cve/err")" '2|1'
(export CVE_HTTP=22; CK "$tmp/cve/w/package-lock.json" >/dev/null 2>&1); ok "cve: HTTP 4xx/5xx (curl -f) -> exit 2, bukan dianggap bersih" $? 2
LOCK paged 1.0; printf '%s' "{\"vulns\":[$(V GHSA-p1p1-0000-aaaa CVE-1 HIGH)],\"next_page_token\":\"T2\"}" > "$CVE_FIX/npm_paged_1.0.json"; printf '%s' "{\"vulns\":[$(V GHSA-p2p2-0000-bbbb CVE-2 HIGH)]}" > "$CVE_FIX/npm_paged_1.0.T2.json"
out="$(CK "$tmp/cve/w/package-lock.json" 2>/dev/null)"; ok "cve: next_page_token -> dua halaman digabung" "$(cut -f3 <<<"$out" | paste -sd, -)" 'GHSA-p1p1-0000-aaaa,GHSA-p2p2-0000-bbbb'
jq -n '{lockfileVersion:3,packages:{"":{},"node_modules/twin":{version:"1.0.0"},"node_modules/a/node_modules/twin":{version:"1.0.0",dev:true}}}' > "$tmp/cve/w/package-lock.json"; : > "$CVE_FIX/calls"; FX npm twin 1.0.0 "{\"vulns\":[$(V GHSA-tttt-0000-cccc CVE-3 LOW)]}"
out="$(CK "$tmp/cve/w/package-lock.json" 2>/dev/null)"; ok "cve: pasangan kembar (prod dan dev) dikueri sekali, dua baris" "$(grep -c '^npm twin 1.0.0' "$CVE_FIX/calls")|$(grep -c . <<<"$out")" '1|2'

# 3j-3. cve-check.sh: target versi, saran, dan paparan baru (--base)
LK() { jq -n --arg n "$2" --arg v "$3" '{lockfileVersion:3,packages:{"":{},("node_modules/"+$n):{version:$v}}}' > "$1"; }   # berkas nama versi
VF() { jq -nc --arg id "$1" --arg al "$2" --arg sv "$3" --arg n "$4" --arg fx "$5" '{id:$id,aliases:($al|split(",")|map(select(.!=""))),database_specific:{severity:$sv},affected:[{package:{name:$n,ecosystem:"npm"},ranges:[{type:"SEMVER",events:([{introduced:"0"}]+($fx|split(",")|map(select(.!=""))|map({fixed:.})))}]}]}'; }   # id aliases sev nama fixed-csv
CKT() { CK "$@" 2>/dev/null | cut -f1,7,8 | tr '\t' '|' | paste -sd';' -; }   # paket|target|saran
W="$tmp/cve/w/t3"; mkdir -p "$W"
LK "$W/a.json" sa 4.17.15; cp "$W/a.json" "$W/package-lock.json"; FX npm sa 4.17.15 "{\"vulns\":[$(VF GHSA-s1s1-0000-aaaa CVE-1 HIGH sa 4.17.21)]}"
ok "cve: saran patch" "$(CKT "$W/package-lock.json")" 'sa|4.17.21|patch'
LK "$W/package-lock.json" sb 1.2.0; FX npm sb 1.2.0 "{\"vulns\":[$(VF GHSA-s2s2-0000-aaaa CVE-2 HIGH sb 1.3.1)]}"; ok "cve: saran minor" "$(CKT "$W/package-lock.json")" 'sb|1.3.1|minor'
LK "$W/package-lock.json" sc 1.2.0; FX npm sc 1.2.0 "{\"vulns\":[$(VF GHSA-s3s3-0000-aaaa CVE-3 HIGH sc 2.0.0)]}"; ok "cve: saran major" "$(CKT "$W/package-lock.json")" 'sc|2.0.0|major'
LK "$W/package-lock.json" sd 4.17.15; FX npm sd 4.17.15 "{\"vulns\":[$(VF GHSA-s4s4-0000-aaaa CVE-4 HIGH sd 4.17.19),$(VF GHSA-s5s5-0000-aaaa CVE-5 HIGH sd 4.17.21)]}"
ok "cve: dua kerentanan (4.17.19 dan 4.17.21) -> target tunggal 4.17.21 di kedua baris" "$(CKT "$W/package-lock.json")" 'sd|4.17.21|patch;sd|4.17.21|patch'
LK "$W/package-lock.json" se 4.17.9; FX npm se 4.17.9 "{\"vulns\":[$(VF GHSA-s6s6-0000-aaaa CVE-6 HIGH se 3.0.0,4.17.21)]}"; ok "cve: 4.17.9 vs 4.17.21 numerik, cabang 3.0.0 diabaikan" "$(CKT "$W/package-lock.json")" 'se|4.17.21|patch'
LK "$W/package-lock.json" sf 1.0.0-rc.1; FX npm sf 1.0.0-rc.1 "{\"vulns\":[$(VF GHSA-s7s7-0000-aaaa CVE-7 HIGH sf 1.0.0-rc.2,1.0.0)]}"; ok "cve: pra-rilis: target terkecil di atas rc.1 adalah rc.2" "$(CKT "$W/package-lock.json")" 'sf|1.0.0-rc.2|patch'
LK "$W/package-lock.json" sg 1.0.0-rc.1; FX npm sg 1.0.0-rc.1 "{\"vulns\":[$(VF GHSA-s8s8-0000-aaaa CVE-8 HIGH sg 1.0.0)]}"; ok "cve: 1.0.0-rc.1 < 1.0.0 (rilis final lebih besar)" "$(CKT "$W/package-lock.json")" 'sg|1.0.0|patch'
LK "$W/package-lock.json" sh 2.0.0; FX npm sh 2.0.0 "{\"vulns\":[$(VF GHSA-s9s9-0000-aaaa CVE-9 HIGH sh ""),$(VF GHSA-t1t1-0000-aaaa CVE-10 HIGH sh 2.0.5)]}"
ok "cve: tanpa versi perbaikan -> tanpa-perbaikan; yang lain tetap punya target" "$(CKT "$W/package-lock.json")" 'sh|-|tanpa-perbaikan;sh|2.0.5|patch'
LK "$W/head.json" sm 4.17.15; LK "$W/base.json" sm 4.17.15; cp "$W/head.json" "$W/package-lock.json"; cp "$W/base.json" "$W/base-lock.json"
FX npm sm 4.17.15 "{\"vulns\":[$(VF GHSA-m1m1-0000-aaaa CVE-11 HIGH sm 4.17.21)]}"
out="$(CK "$W/package-lock.json" --base "$W/base-lock.json" 2>/dev/null)"; rc=$?; ok "cve --base: pasangan identik dikeluarkan, exit 0" "$rc|$out" '0|'
LK "$W/package-lock.json" sm 4.17.19; FX npm sm 4.17.19 "{\"vulns\":[$(VF GHSA-m1m1-0000-aaaa CVE-11 HIGH sm 4.17.21)]}"; FX npm sm 4.17.15 "{\"vulns\":[$(VF GHSA-m1m1-0000-aaaa CVE-11 HIGH sm 4.17.21),$(VF GHSA-m2m2-0000-aaaa CVE-12 HIGH sm 4.17.19)]}"
out="$(CK "$W/package-lock.json" --base "$W/base-lock.json" 2>/dev/null)"; rc=$?; ok "cve --base: naik ke versi yang kerentanannya himpunan-bagian -> paparan=lama, exit 0" "$rc|$(cut -f3,9 <<<"$out" | tr '\t' '|')" '0|GHSA-m1m1-0000-aaaa|lama'
FX npm sm 4.17.19 "{\"vulns\":[$(VF GHSA-m1m1-0000-aaaa CVE-11 HIGH sm 4.17.21),$(VF GHSA-m3m3-0000-aaaa CVE-13 HIGH sm 4.17.21)]}"
out="$(CK "$W/package-lock.json" --base "$W/base-lock.json" 2>/dev/null)"; rc=$?; ok "cve --base: kerentanan baru di versi head -> baru dan exit 1; yang lama tetap lama" "$rc|$(cut -f3,9 <<<"$out" | tr '\t' '|' | paste -sd';' -)" '1|GHSA-m1m1-0000-aaaa|lama;GHSA-m3m3-0000-aaaa|baru'
LK "$W/base-lock.json" other 1.0.0; out="$(CK "$W/package-lock.json" --base "$W/base-lock.json" 2>/dev/null)"; rc=$?; ok "cve --base: paket baru (tak ada di basis) -> semua baru, exit 1" "$rc|$(cut -f9 <<<"$out" | sort -u | paste -sd, -)" '1|baru'
: > "$W/kosong.json"; out="$(CK "$W/package-lock.json" --base "$W/kosong.json" 2>/dev/null)"; rc=$?; ok "cve --base: berkas basis kosong (404) -> semua paket baru" "$rc" 1

# 3j-4. pr-merge-check.sh: gerbang CVE (paket baru/berubah; fail-closed; waiver cve; opt-out)
mkdir -p "$tmp/cve/gbin" "$tmp/cve/gw/docs"; export CF="$tmp/cvegate"; mkdir -p "$CF/abc1234567" "$CF/main"
cat > "$tmp/cve/gbin/gh" <<'EOF'
#!/usr/bin/env bash
case "$*" in
  *"/contents/"*) a="$*"; u="${a##*contents/}"; r="${u##*ref=}"; p="${u%%\?ref=*}"; p="$(printf '%b' "${p//%/\\x}")"
    [ -n "${CF_ERR:-}" ] && { [ -z "${CF_ERR_PATH:-}" ] || [ "$p" = "$CF_ERR_PATH" ]; } && { echo "gh: Server Error (HTTP 500)" >&2; exit 1; }
    if [ -f "$CF/$r/$p" ]; then cat "$CF/$r/$p"; else echo "gh: Not Found (HTTP 404)" >&2; exit 1; fi ;;
  *"/pulls/"*"/files"*) if [ -n "${FILES_JSON:-}" ]; then echo "$FILES_JSON"; else printf '%s\n' "${DIFF:-}" | sed -n 's#^diff --git a/.* b/\(.*\)$#\1#p' | jq -R '{filename:.,status:"modified"}' | jq -cs .; fi ;;
  *"/compare/"*) echo "{\"merge_base_commit\":{\"sha\":\"${MB:-main}\"}}" ;;
  "api repos/o/r") echo "{\"default_branch\":\"${CF_DEFAULT:-main}\"}" ;;
  *) exec "$PMB/gh" "$@" ;;
esac
EOF
chmod +x "$tmp/cve/gbin/gh"; printf '#!/bin/sh\nexit 1\n' > "$tmp/cve/gbin/go"; chmod +x "$tmp/cve/gbin/go"
GE() { (cd "$tmp/cve/gw" && BASE=main BODY=x GH_REPO=o/r PMB="$tmp/pmb" PATH="$tmp/cve/gbin:$tmp/cve/bin:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 main 2>&1); }
DGO=$'diff --git a/go.mod b/go.mod\n--- a/go.mod\n+++ b/go.mod\n@@ -1 +1 @@\n+require golang.org/x/net v0.7.0'
printf 'module m\n\nrequire golang.org/x/net v0.7.0\n' > "$CF/abc1234567/go.mod"
FX Go golang.org/x/net 0.7.0 "{\"vulns\":[$(jq -nc '{id:"GHSA-gate-0000-aaaa",aliases:["CVE-2099-1"],database_specific:{severity:"HIGH"},affected:[{package:{name:"golang.org/x/net",ecosystem:"Go"},ranges:[{type:"SEMVER",events:[{introduced:"0"},{fixed:"0.17.0"}]}]}]}')]}"
: > "$CVE_FIX/calls"; out="$(export DIFF="$DGO"; GE)"; rc=$?
ok "gerbang cve: kerentanan HIGH baru pada go.mod -> exit 1, pesan cve, saran" "$rc|$(grep -c '^GAGAL: cve' <<<"$out")|$(grep -c 'BLOK: cve (go.mod) golang.org/x/net 0.7.0 GHSA-gate-0000-aaaa HIGH.*0.17.0.*minor' <<<"$out")" '1|1|1'
out="$(export DIFF="$DGO" COMM='Pengecualian disetujui owner (cve): belum ada perbaikan upstream (Commit: abc1234)'; GE)"; ok "gerbang cve: waiver (cve) untuk head -> exit 0" $? 0
out="$(export DIFF="$DGO" COMM='Pengecualian disetujui owner (perf): angka ukur belum ada (Commit: abc1234)'; GE)"; ok "gerbang cve: waiver (perf) tidak menutup cve -> exit 1" $? 1
out="$(export DIFF="$DGO" CVE_DOWN=1; GE)"; rc=$?; ok "gerbang cve: OSV mati + manifest -> exit 1 'GAGAL: cve: OSV tidak terjangkau'" "$rc|$(grep -c '^GAGAL: cve: OSV tidak terjangkau' <<<"$out")" '1|1'
out="$(export DIFF="$DGO" CVE_DOWN=1 COMM='Pengecualian disetujui owner (cve): OSV mati, risiko diterima (Commit: abc1234)'; GE)"; ok "gerbang cve: OSV mati + waiver cve -> exit 0" $? 0
: > "$CVE_FIX/calls"; out="$(export DIFF=$'diff --git a/README.md b/README.md\n+x'; GE)"; ok "gerbang cve: diff tanpa manifest -> curl tidak dipanggil, exit 0" "$?|$(wc -l < "$CVE_FIX/calls" | tr -d ' ')" '0|0'
rm -f "$CF/abc1234567/go.mod"; : > "$CVE_FIX/calls"; out="$(export DIFF="$DGO" FILES_JSON='[{"filename":"go.mod","status":"removed"}]'; GE)"; ok "gerbang cve: berkas status removed -> dilewati, exit 0, curl 0" "$?|$(wc -l < "$CVE_FIX/calls" | tr -d ' ')" '0|0'
out="$(export DIFF="$DGO"; GE)"; rc=$?; ok "gerbang cve: 404 pada head untuk berkas yang TIDAK dihapus -> exit 1 (fail-closed)" "$rc|$(grep -c '^GAGAL: cve' <<<"$out")" '1|1'
printf 'module m\n\nrequire golang.org/x/net v0.7.0\n' > "$CF/abc1234567/go.mod"
out="$(export DIFF="$DGO" CF_ERR=1; GE)"; rc=$?; ok "gerbang cve: galat selain 404 saat membaca berkas -> exit 1 (fail-closed)" "$rc|$(grep -c 'tak terbaca' <<<"$out")" '1|1'
FX Go golang.org/x/net 0.7.0 "{\"vulns\":[$(jq -nc '{id:"GHSA-gate-0000-bbbb",aliases:["CVE-2099-2"],database_specific:{severity:"MODERATE"},affected:[]}')]}"
out="$(export DIFF="$DGO"; GE)"; rc=$?; ok "gerbang cve: MODERATE saja -> exit 0 dengan PERINGATAN cve" "$rc|$(grep -c '^PERINGATAN: cve (go.mod)' <<<"$out")" '0|1'
FX Go golang.org/x/net 0.7.0 "{\"vulns\":[$(jq -nc '{id:"GHSA-gate-0000-aaaa",aliases:["CVE-2099-1"],database_specific:{severity:"HIGH"},affected:[]}')]}"
mkdir -p "$CF/main/docs"; printf -- '- CVE check: tidak. Dimatikan untuk uji.\n' > "$CF/main/docs/WORKFLOW.md"; : > "$CVE_FIX/calls"; out="$(export DIFF="$DGO"; GE)"; rc=$?
ok "gerbang cve: opt-out di WORKFLOW.md CABANG TUJUAN -> exit 0, PERINGATAN dimatikan, curl 0" "$rc|$(grep -c 'PERINGATAN: pemeriksaan CVE dimatikan di WORKFLOW.md' <<<"$out")|$(wc -l < "$CVE_FIX/calls" | tr -d ' ')" '0|1|0'
printf 'module m\n\nrequire golang.org/x/net v0.7.0\n' > "$CF/abc1234567/go.mod"; rm -f "$CF/main/docs/WORKFLOW.md"; printf -- '- CVE check: tidak. PR ini mencoba mematikan gerbang.\n' > "$tmp/cve/gw/docs/WORKFLOW.md"
out="$(export DIFF="$DGO"; GE)"; rc=$?; ok "gerbang cve: opt-out hanya di checkout/PR (bukan cabang tujuan) tidak mematikan gerbang -> exit 1" "$rc|$(grep -c 'dimatikan' <<<"$out")" '1|0'
rm -f "$tmp/cve/gw/docs/WORKFLOW.md"; rm -f "$CF/abc1234567/go.mod"; mkdir -p "$CF/abc1234567/sub dir"; printf 'module m\n\nrequire golang.org/x/net v0.7.0\n' > "$CF/abc1234567/sub dir/go.mod"; rm -f "$CF/abc1234567/go.mod"
out="$(export DIFF=$'diff --git a/sub dir/go.mod b/sub dir/go.mod\n+x'; GE)"; rc=$?; ok "gerbang cve: path bersepasi (sub dir/go.mod) dibaca dan diperiksa -> exit 1" "$rc|$(grep -c 'BLOK: cve (sub dir/go.mod)' <<<"$out")" '1|1'

# 3j-5. cve-audit.sh: audit seluruh repo -> satu issue per paket rentan (REST), tanpa duplikat; skill dan dokumen
mkdir -p "$tmp/cve/abin" "$tmp/cve/au"; export CFA="$tmp/cveaudit"; mkdir -p "$CFA"
cat > "$tmp/cve/abin/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" | tr '\n' '~' >> "$CFA/calls"; echo >> "$CFA/calls"
case "$*" in
  "issue list"*) cat "$CFA/open.json" 2>/dev/null || echo '[]' ;;
  "api -X POST"*) for a in "$@"; do case "$a" in body=*) printf '%s' "${a#body=}" > "$CFA/last-body" ;; esac; done; echo '{"number":99}' ;;
esac
EOF
chmod +x "$tmp/cve/abin/gh"
AU() { (cd "$tmp/cve/au" && GH_REPO=o/r PATH="$tmp/cve/abin:$tmp/cve/bin:$PATH" bash "$root/scripts/cve-audit.sh" "$@" 2>&1); }
jq -n '{lockfileVersion:3,packages:{"":{},"node_modules/aa":{version:"1.0.0"},"node_modules/bb":{version:"1.0.0"},"node_modules/cc":{version:"1.0.0"},"node_modules/dd":{version:"1.0.0"}}}' > "$tmp/cve/au/package-lock.json"
git init -q "$tmp/cve/au" 2>/dev/null; git -C "$tmp/cve/au" add package-lock.json 2>/dev/null
FX npm aa 1.0.0 "{\"vulns\":[$(VF GHSA-aaaa-0001-aaaa CVE-A1 HIGH aa 1.0.1),$(VF GHSA-aaaa-0002-aaaa CVE-A2 MODERATE aa 1.0.2)]}"
FX npm bb 1.0.0 "{\"vulns\":[$(VF GHSA-bbbb-0001-aaaa CVE-B1 CRITICAL bb 2.0.0)]}"
FX npm cc 1.0.0 "{\"vulns\":[$(VF GHSA-cccc-0001-aaaa CVE-C1 HIGH cc "")]}"
FX npm dd 1.0.0 "{\"vulns\":[$(VF GHSA-dddd-0001-aaaa CVE-D1 HIGH dd 1.0.1)]}"
echo '[{"number":7,"title":"CVE: dd 1.0.0 -> 1.0.1 (patch)"}]' > "$CFA/open.json"; : > "$CFA/calls"
out="$(AU)"; rc=$?   # tanpa argumen: berkas dikenali dari git ls-files
ok "audit: tiga issue dibuat (aa, bb, cc); dd dilewati karena issue terbuka berawalan sama" "$rc|$(grep -c '^api -X POST' "$CFA/calls")|$(grep -c 'title=CVE: dd' "$CFA/calls")" '0|3|0'
ok "audit: dua temuan satu paket -> satu issue, target tunggal, hanya needs-security" "$(grep -c 'title=CVE: aa 1.0.0 -> 1.0.2 (patch)' "$CFA/calls")|$(grep 'title=CVE: aa ' "$CFA/calls" | grep -c 'labels\[\]=needs-principal')|$(grep 'title=CVE: aa ' "$CFA/calls" | grep -c 'labels\[\]=needs-security')" '1|0|1'
ok "audit: saran major -> needs-security dan needs-principal" "$(grep 'title=CVE: bb 1.0.0 -> 2.0.0 (major)' "$CFA/calls" | grep -c 'labels\[\]=needs-security.*labels\[\]=needs-principal\|labels\[\]=needs-principal.*labels\[\]=needs-security')" 1
ok "audit: tanpa perbaikan -> judul tanpa target dan needs-principal" "$(grep 'title=CVE: cc 1.0.0 (tanpa-perbaikan)' "$CFA/calls" | grep -c 'labels\[\]=needs-principal')" 1
ok "audit: badan memuat tanggal, sumber OSV, dan batas klaim" "$(grep -c "per $(date -u +%F)" "$CFA/last-body")|$(grep -c 'osv.dev' "$CFA/last-body")|$(grep -ci 'bebas CVE' "$CFA/last-body")" '1|1|1'
: > "$CFA/calls"; out="$(AU --dry-run)"; ok "audit: --dry-run tidak memanggil POST, mencetak tiga rencana" "$(grep -c '^api -X POST' "$CFA/calls")|$(grep -c '^\[dry-run\]' <<<"$out")" '0|3'
jq -n '{lockfileVersion:3,packages:{"":{},"node_modules/zz":{version:"1.0.0"}}}' > "$tmp/cve/au/clean-lock/package-lock.json" 2>/dev/null || { mkdir -p "$tmp/cve/au/clean-lock"; jq -n '{lockfileVersion:3,packages:{"":{},"node_modules/zz":{version:"1.0.0"}}}' > "$tmp/cve/au/clean-lock/package-lock.json"; }
: > "$CFA/calls"; out="$(AU clean-lock/package-lock.json)"; rc=$?
ok "audit: bersih -> kalimat per tanggal, tanpa POST, exit 0" "$rc|$(grep -c "tidak ada kerentanan diketahui di OSV per $(date -u +%F) untuk clean-lock/package-lock.json" <<<"$out")|$(grep -c '^api -X POST' "$CFA/calls")" '0|1|0'
: > "$CFA/calls"; out="$(export CVE_DOWN=1; AU)"; rc=$?; ok "audit: OSV mati -> exit 2, tanpa POST" "$rc|$(grep -c '^api -X POST' "$CFA/calls")" '2|0'
grep -q 'cve-audit.sh' skills/cve-audit/SKILL.md && grep -q 'dry-run' skills/cve-audit/SKILL.md && grep -q '^name: cve-audit' skills/cve-audit/SKILL.md; ok "skill cve-audit: ada, memanggil cve-audit.sh dan dry-run" $? 0
grep -q 'CVE check:' templates/WORKFLOW.md; ok "templat WORKFLOW memuat 'CVE check:'" $? 0
grep -q 'cve-check.sh' agents/security.md; ok "agen security menyebut cve-check.sh" $? 0

# 3j-6. PRIVACY.md dan README menjelaskan pemeriksaan CVE (jaringan keluar ke OSV)
grep -q 'api.osv.dev' PRIVACY.md && ! grep -q 'Satu-satunya jaringan keluar' PRIVACY.md; ok "PRIVACY: menyebut api.osv.dev dan tidak lagi mengaku 'satu-satunya' jaringan keluar" $? 0
grep -q 'cve-check.sh' README.md && grep -q 'owner waiver `(cve)`' README.md && grep -q 'CVE check:' README.md && grep -q 'cve-audit' README.md; ok "README: cve-check.sh, waiver (cve), CVE check, cve-audit" $? 0

# 3j-7. perbaikan hasil review akhir
mkdir -p "$CF/abc1234567/x b/y" "$CF/abc1234567/é" "$CF/mb1234"; printf 'module m\n\nrequire golang.org/x/net v0.7.0\n' > "$CF/abc1234567/x b/y/go.mod"; cp "$CF/abc1234567/x b/y/go.mod" "$CF/abc1234567/é/go.mod"
FX Go golang.org/x/net 0.7.0 "{\"vulns\":[$(jq -nc '{id:"GHSA-gate-0000-aaaa",aliases:["CVE-2099-1"],database_specific:{severity:"HIGH"},affected:[]}')]}"
out="$(export DIFF=$'diff --git a/x b/y/go.mod b/x b/y/go.mod\n+x' FILES_JSON='[{"filename":"x b/y/go.mod","status":"modified"}]'; GE)"; rc=$?
ok "gerbang cve: path berisi ' b/' tidak lolos (daftar berkas dari REST, bukan header diff)" "$rc|$(grep -c 'BLOK: cve (x b/y/go.mod)' <<<"$out")" '1|1'
out="$(export DIFF=$'diff --git "a/\\303\\251/go.mod" "b/\\303\\251/go.mod"\n+x' FILES_JSON='[{"filename":"é/go.mod","status":"modified"}]'; GE)"; rc=$?
ok "gerbang cve: path non-ASCII ber-kutip git tidak lolos" "$rc|$(grep -c 'BLOK: cve (é/go.mod)' <<<"$out")" '1|1'
mkdir -p "$CF/abc1234567"; echo '{"lockfileVersion":1,"dependencies":{"a":{"version":"1.0.0"}}}' > "$CF/abc1234567/package-lock.json"
out="$(export DIFF=$'diff --git a/package-lock.json b/package-lock.json\n+x'; GE)"; rc=$?
ok "gerbang cve: lockfile yang tak terparsir -> PERINGATAN 'tidak lengkap' di keluaran gerbang" "$rc|$(grep -c '^PERINGATAN: cve (package-lock.json) tidak lengkap' <<<"$out")" '0|1'
rm -f "$CF/abc1234567/package-lock.json"
# merge-base: cabang PR tertinggal; ujung cabang tujuan lebih baru, merge-base sama dengan head -> tidak berubah
printf 'module m\n\nrequire golang.org/x/net v0.7.0\n' > "$CF/abc1234567/go.mod"; printf 'module m\n\nrequire golang.org/x/net v0.7.0\n' > "$CF/mb1234/go.mod"; printf 'module m\n\nrequire golang.org/x/net v0.62.0\n' > "$CF/main/go.mod"
out="$(export DIFF="$DGO" MB=mb1234; GE)"; rc=$?; ok "gerbang cve: dibanding merge-base (bukan ujung cabang tujuan) -> paket tak disentuh PR tidak dianggap baru" "$rc|$(grep -c '^BLOK' <<<"$out")" '0|0'
rm -f "$CF/main/go.mod" "$CF/mb1234/go.mod" "$CF/abc1234567/go.mod"
# cve-check: range tipe GIT (fixed = hash commit) diabaikan
LK "$W/package-lock.json" gg 1.0.0
FX npm gg 1.0.0 "{\"vulns\":[$(jq -nc '{id:"GHSA-gitg-0000-aaaa",aliases:["CVE-2099-5"],database_specific:{severity:"HIGH"},affected:[{package:{name:"gg",ecosystem:"npm"},ranges:[{type:"GIT",repo:"https://x",events:[{introduced:"0"},{fixed:"a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2"}]},{type:"SEMVER",events:[{introduced:"0"},{fixed:"1.0.5"}]}]}]}')]}"
ok "cve: range GIT diabaikan, target dari range SEMVER" "$(CKT "$W/package-lock.json")" 'gg|1.0.5|patch'
FX npm gg 1.0.0 "{\"vulns\":[$(jq -nc '{id:"GHSA-gitg-0000-bbbb",aliases:[],database_specific:{severity:"HIGH"},affected:[{package:{name:"gg",ecosystem:"npm"},ranges:[{type:"GIT",repo:"https://x",events:[{introduced:"0"},{fixed:"a1b2c3d4e5f6a1b2c3d4e5f6a1b2c3d4e5f6a1b2"}]}]}]}')]}"
ok "cve: hanya range GIT -> tanpa-perbaikan (hash tidak jadi target)" "$(CKT "$W/package-lock.json")" 'gg|-|tanpa-perbaikan'
# kueri paralel: 16 paket x 0.3 dtk berurutan = 4,8 dtk; paralel (8) < 3 dtk, hasil sama, tiap pasangan sekali
jq -n '{lockfileVersion:3,packages:({"":{}}+([range(1;17)|{key:("node_modules/pp\(.)"),value:{version:"1.0.0"}}]|from_entries))}' > "$W/package-lock.json"; : > "$CVE_FIX/calls"
for i in $(seq 1 16); do FX npm "pp$i" 1.0.0 "{\"vulns\":[$(VF GHSA-pp$i-0000-aaaa CVE-2099-$i MODERATE pp$i 1.0.1)]}"; done
t0="$(date +%s)"; out="$( (export CVE_SLOW=0.3; CK "$W/package-lock.json" 2>/dev/null) )"; t1="$(date +%s)"
ok "cve: 16 paket dikueri paralel (<3 dtk), semua baris ada, tiap pasangan sekali" "$([ $((t1-t0)) -lt 3 ] && echo cepat)|$(grep -c . <<<"$out")|$(wc -l < "$CVE_FIX/calls" | tr -d ' ')" 'cepat|16|16'
# audit: paket sama pada dua versi (npm bersarang) -> satu issue dalam satu putaran
jq -n '{lockfileVersion:3,packages:{"":{},"node_modules/aa":{version:"1.0.0"},"node_modules/x/node_modules/aa":{version:"0.9.0"}}}' > "$tmp/cve/au/dup-lock/package-lock.json" 2>/dev/null || { mkdir -p "$tmp/cve/au/dup-lock"; jq -n '{lockfileVersion:3,packages:{"":{},"node_modules/aa":{version:"1.0.0"},"node_modules/x/node_modules/aa":{version:"0.9.0"}}}' > "$tmp/cve/au/dup-lock/package-lock.json"; }
FX npm aa 0.9.0 "{\"vulns\":[$(VF GHSA-aaaa-0009-aaaa CVE-A9 HIGH aa 1.0.2)]}"; echo '[]' > "$CFA/open.json"; : > "$CFA/calls"; out="$(AU dup-lock/package-lock.json)"
ok "audit: paket sama di dua versi -> satu issue dalam satu putaran" "$(grep -c '^api -X POST' "$CFA/calls")" 1
grep -q 'privat' PRIVACY.md; ok "PRIVACY: menyebut nama paket privat/internal ikut terkirim" $? 0
grep -q 'yarn.lock' README.md && grep -q 'pnpm-lock.yaml' README.md; ok "README: jujur soal lockfile yang belum tercakup (yarn.lock, pnpm-lock.yaml)" $? 0

# 3l-1. cve-check.sh: paket privat tidak pernah dikirim ke OSV (#25)
P="$tmp/cve/w/priv"; mkdir -p "$P"
PL() { printf "$@" > "$P/pat"; }   # tulis berkas pola (printf: \t = tab)
LK2() { jq -n --arg n1 "$2" --arg v1 "$3" --arg n2 "$4" --arg v2 "$5" '{lockfileVersion:3,packages:{"":{},("node_modules/"+$n1):{version:$v1},("node_modules/"+$n2):{version:$v2}}}' > "$1"; }   # berkas n1 v1 n2 v2
CP() { (PATH="$tmp/cve/bin:$PATH" $CV "$@" 2>"$P/err"); }
LK2 "$P/package-lock.json" @acme/x 1.0.0 lodash 4.17.15; FX npm @acme/x 1.0.0 "{\"vulns\":[$(V GHSA-priv-0000-aaaa CVE-P1 HIGH)]}"
rm -f "$CVE_FIX/npm_lodash_4.17.15.json"; PL 'npm\t@acme/*\n'; : > "$CVE_FIX/calls"; out="$(CP "$P/package-lock.json" --private "$P/pat")"; rc=$?
ok "cve privat: npm @acme/x tidak dikueri, publik tetap, 1 laporan dilewati" "$rc|$(grep -c '@acme' "$CVE_FIX/calls")|$(grep -c '^npm lodash 4.17.15' "$CVE_FIX/calls")|$(grep -c '^dilewati (privat): @acme/x@1.0.0$' "$P/err")" '0|0|1|1'
LK2 "$P/h.json" @acme/x 2.0.0 lodash 4.17.15; LK2 "$P/b.json" @acme/x 1.0.0 lodash 4.17.15; cp "$P/h.json" "$P/package-lock.json"; : > "$CVE_FIX/calls"
out="$(CP "$P/package-lock.json" --base "$P/b.json" --private "$P/pat")"; ok "cve privat: kueri basis tidak membocorkan nama" "$(grep -c '@acme' "$CVE_FIX/calls")|$(grep -c '^dilewati (privat): @acme/x@' "$P/err")" '0|1'
mkdir -p "$P/go"; printf 'module m\n\nrequire (\n\tgit.corp.com/team/x v1.0.0\n\tgit.corp.com/teamx/y v1.0.0\n)\n' > "$P/go/go.mod"; PL 'Go\tgit.corp.com/team\n'; : > "$CVE_FIX/calls"
out="$(CP "$P/go/go.mod" --private "$P/pat")"; ok "cve privat: Go awalan modul (team/x dilewati, teamx/y tidak)" "$(grep -c ' git.corp.com/team/x ' "$CVE_FIX/calls")|$(grep -c ' git.corp.com/teamx/y ' "$CVE_FIX/calls")" '0|1'
PL 'Go\t@acme/*\n'; cp "$P/h.json" "$P/package-lock.json"; : > "$CVE_FIX/calls"; out="$(CP "$P/package-lock.json" --private "$P/pat")"
ok "cve privat: pola ekosistem lain tidak berlaku" "$(grep -c '@acme/x' "$CVE_FIX/calls")" 1
mkdir -p "$P/py"; printf 'Internal_Lib==1.0\nrequests==2.0.0\n' > "$P/py/requirements.txt"; PL 'Internal.Lib\n'; : > "$CVE_FIX/calls"; out="$(CP "$P/py/requirements.txt" --private "$P/pat")"
ok "cve privat: PyPI dinormalisasi, pola tanpa tab berlaku untuk semua ekosistem" "$(grep -c 'internal-lib' "$CVE_FIX/calls")|$(grep -c '^PyPI requests' "$CVE_FIX/calls")" '0|1'
cp "$P/h.json" "$P/package-lock.json"; : > "$CVE_FIX/calls"; out="$( (export CVE_PRIVATE='zzz,@acme/*'; CP "$P/package-lock.json") )"
ok "cve privat: env CVE_PRIVATE dipisah koma" "$(grep -c '@acme/x' "$CVE_FIX/calls")" 0
for pat in '*' '**'; do PL '%s\n' "$pat"; : > "$CVE_FIX/calls"; out="$(CP "$P/package-lock.json" --private "$P/pat")"
  ok "cve privat: pola '$pat' diabaikan dengan PERINGATAN (lodash tetap dikueri)" "$(grep -c '^npm lodash' "$CVE_FIX/calls")|$(grep -c "^PERINGATAN: pola '\*' mematikan pemeriksaan" "$P/err")" '1|1'; done
PL 'npm\t*\n'; : > "$CVE_FIX/calls"; out="$(CP "$P/package-lock.json" --private "$P/pat")"; ok "cve privat: pola 'npm<tab>*' juga diabaikan" "$(grep -c '^npm lodash' "$CVE_FIX/calls")" 1
LK2 "$P/package-lock.json" @acme/x 1.0.0 @acme/y 1.0.0; PL 'npm\t@acme/*\n'; out="$(CP "$P/package-lock.json" --private "$P/pat")"; rc=$?
ok "cve privat: semua entri dilewati -> exit 0 tanpa keluaran" "$rc|$out" '0|'
LK2 "$P/package-lock.json" @acme/x 1.0.0 lodash 4.17.15; FX npm lodash 4.17.15 "{\"vulns\":[$(V GHSA-pub-0000-aaaa CVE-P2 HIGH)]}"; out="$(CP "$P/package-lock.json" --private "$P/pat")"; rc=$?
ok "cve privat: publik HIGH di lockfile campuran -> exit 1 dan hanya lodash" "$rc|$(cut -f1 <<<"$out")" '1|lodash'
$CV --list "$P/package-lock.json" 2>/dev/null | grep -q '@acme/x'; ok "cve --list tidak menyaring" $? 0

# 3l-2. cve-private.sh: pengumpul pola dari WORKFLOW, .npmrc, GOPRIVATE (#25)
CPV="$root/scripts/cve-private.sh"; Q="$tmp/cve/w/priv2"; mkdir -p "$Q"
CQ() { (unset GOPRIVATE; PATH="$Q/nogo:$PATH" bash "$CPV" "$@" 2>&1 | tr '\t' ':' | paste -sd'|' -); }
printf -- '# t\n- Paket privat: @acme/*, git.corp.com/team,  internal-lib.\n' > "$Q/wf.md"
ok "cve-private: baris Paket privat dari WORKFLOW (spasi dipangkas, titik penutup dibuang)" "$(CQ --workflow "$Q/wf.md")" '*:@acme/*|*:git.corp.com/team|*:internal-lib'
printf -- '- Paket privat: \n- CVE check: ya\n' > "$Q/wf0.md"; ok "cve-private: baris Paket privat kosong -> tanpa pola" "$(CQ --workflow "$Q/wf0.md")" ''
printf '@acme:registry=https://corp.example/npm/\n@pub:registry=https://REGISTRY.npmjs.org/\n@y:registry="https://registry.yarnpkg.com"\n' > "$Q/.npmrc"
ok "cve-private: .npmrc scope ke proxy -> npm @scope/*; npmjs/yarnpkg (huruf besar, kutip, / akhir) -> publik" "$(CQ --npmrc "$Q/.npmrc")" 'npm:@acme/*'
printf '//corp.example/:_authToken=SECRET123\nregistry=https://proxy.example/\n@acme:registry=https://corp.example/\n' > "$Q/.npmrc2"; o="$(CQ --npmrc "$Q/.npmrc2")"
ok "cve-private: token dan registry global .npmrc tidak pernah tampil" "$o|$(grep -c 'SECRET123\|proxy.example\|_authToken' <<<"$o")" 'npm:@acme/*|0'
mkdir -p "$Q/nogo"; printf '#!/bin/sh\nexit 1\n' > "$Q/nogo/go"; chmod +x "$Q/nogo/go"
ok "cve-private: GOPRIVATE env -> pola Go per koma" "$( (export GOPRIVATE='git.corp.com/*,x.io/y'; PATH="$Q/nogo:$PATH" bash "$CPV" --goprivate | tr '\t' ':' | paste -sd'|' -) )" 'Go:git.corp.com/*|Go:x.io/y'
ok "cve-private: GOPRIVATE kosong dan go gagal -> kosong" "$(CQ --goprivate)" ''
ok "cve-private: berkas tak ada -> kosong, exit 0" "$(CQ --workflow "$Q/tidak.md" --npmrc "$Q/tidak")|$(bash "$CPV" --workflow "$Q/tidak.md" >/dev/null 2>&1; echo $?)" '|0'
ok "cve-private: dua sumber digabung tanpa duplikat" "$(CQ --workflow "$Q/wf.md" --workflow "$Q/wf.md" | tr '|' '\n' | grep -c .)" 3

# 3l-3. pr-merge-check.sh: pola privat dari cabang tujuan (#25)
rm -rf "$CF/main" "$CF/abc1234567"; mkdir -p "$CF/main/docs" "$CF/abc1234567/docs" "$CF/abc1234567/web" "$CF/main/web"
printf 'module m\n\nrequire git.corp.com/team/x v1.0.0\n' > "$CF/abc1234567/go.mod"
FX Go git.corp.com/team/x 1.0.0 "{\"vulns\":[$(jq -nc '{id:"GHSA-priv-0000-gate",aliases:["CVE-2099-7"],database_specific:{severity:"HIGH"},affected:[]}')]}"
printf -- '- Paket privat: git.corp.com/team\n' > "$CF/main/docs/WORKFLOW.md"; : > "$CVE_FIX/calls"
out="$(export DIFF="$DGO"; GE)"; rc=$?
ok "gerbang privat: pola WORKFLOW cabang tujuan -> exit 0, curl tanpa nama, PERINGATAN jumlah tanpa nama" "$rc|$(grep -c 'git.corp.com' "$CVE_FIX/calls")|$(grep -c '^PERINGATAN: cve (go.mod) 1 paket privat tidak diperiksa$' <<<"$out")|$(grep -c 'git.corp.com' <<<"$out")" '0|0|1|0'
rm -f "$CF/main/docs/WORKFLOW.md"; printf -- '- Paket privat: git.corp.com/team\n' > "$CF/abc1234567/docs/WORKFLOW.md"
out="$(export DIFF="$DGO"; GE)"; rc=$?
ok "gerbang privat: pola hanya di PR (bukan cabang tujuan) -> tetap BLOK dan PERINGATAN pola baru" "$rc|$(grep -c '^BLOK: cve (go.mod)' <<<"$out")|$(grep -c '^PERINGATAN: cve (go.mod) pola privat baru' <<<"$out")" '1|1|1'
rm -f "$CF/abc1234567/docs/WORKFLOW.md"
DNPM=$'diff --git a/web/package-lock.json b/web/package-lock.json\n+x'
jq -n '{lockfileVersion:3,packages:{"":{},"node_modules/@acme/x":{version:"1.0.0"}}}' > "$CF/abc1234567/web/package-lock.json"; FX npm @acme/x 1.0.0 "{\"vulns\":[$(V GHSA-priv-0000-npm CVE-2099-8 HIGH)]}"
printf '@acme:registry=https://corp.example/\n//corp.example/:_authToken=SECRET123\n' > "$CF/main/web/.npmrc"; : > "$CVE_FIX/calls"
out="$(export DIFF="$DNPM"; GE)"; rc=$?; ok "gerbang privat: .npmrc di direktori lockfile (cabang tujuan) -> exit 0, tanpa token di keluaran, curl tanpa nama" "$rc|$(grep -c '@acme' "$CVE_FIX/calls")|$(grep -c 'SECRET123' <<<"$out")" '0|0|0'
rm -f "$CF/main/web/.npmrc"; printf '@acme:registry=https://corp.example/\n' > "$CF/main/.npmrc"; : > "$CVE_FIX/calls"
out="$(export DIFF="$DNPM"; GE)"; rc=$?; ok "gerbang privat: .npmrc di akar repo juga dibaca -> exit 0" "$rc|$(grep -c '@acme' "$CVE_FIX/calls")" '0|0'
out="$(export DIFF="$DNPM" CF_ERR=1 CF_ERR_PATH=.npmrc; GE)"; rc=$?; ok "gerbang privat: .npmrc 500 di cabang tujuan -> GAGAL cve (fail-closed)" "$rc|$(grep -c '^GAGAL: cve: .*npmrc' <<<"$out")" '1|1'
rm -f "$CF/main/.npmrc"; printf -- '- Paket privat: git.corp.com/team\n' > "$CF/main/docs/WORKFLOW.md"
out="$(export DIFF="$DGO" CF_ERR=1 CF_ERR_PATH=docs/WORKFLOW.md; GE)"; rc=$?; ok "gerbang privat: WORKFLOW 500 di cabang tujuan -> GAGAL cve (fail-closed), nama tidak terkirim" "$rc|$(grep -c '^GAGAL: cve: .*WORKFLOW' <<<"$out")" '1|1'
rm -f "$CF/main/docs/WORKFLOW.md"; : > "$CVE_FIX/calls"; out="$(export DIFF="$DNPM"; GE)"; rc=$?
ok "gerbang privat: .npmrc dan WORKFLOW 404 = tanpa pola -> normal (BLOK, nama dikueri)" "$rc|$(grep -c '^BLOK: cve (web/package-lock.json)' <<<"$out")|$(grep -c '@acme/x' "$CVE_FIX/calls")" '1|1|1'
printf -- '- CVE check: tidak. uji\n- Paket privat: git.corp.com/team\n' > "$CF/main/docs/WORKFLOW.md"; out="$(export DIFF="$DGO"; GE)"; rc=$?
ok "gerbang privat: opt-out WORKFLOW tetap menang bersama pola" "$rc|$(grep -c 'dimatikan' <<<"$out")" '0|1'
rm -rf "$CF/main" "$CF/abc1234567"; mkdir -p "$CF/main" "$CF/abc1234567"

# 3l-4. cve-audit.sh dan dokumen: paket privat (#25)
AUD="$tmp/cve/au"; mkdir -p "$AUD/priv" "$AUD/allpriv" "$AUD/np" "$AUD/docs"; : > "$CFA/calls"; echo '[]' > "$CFA/open.json"
jq -n '{lockfileVersion:3,packages:{"":{},"node_modules/@acme/x":{version:"1.0.0"},"node_modules/zz":{version:"1.0.0"}}}' > "$AUD/priv/package-lock.json"
jq -n '{lockfileVersion:3,packages:{"":{},"node_modules/@acme/x":{version:"1.0.0"},"node_modules/@acme/y":{version:"1.0.0"}}}' > "$AUD/allpriv/package-lock.json"
FX npm @acme/x 1.0.0 "{\"vulns\":[$(VF GHSA-pa00-0001-aaaa CVE-PA1 HIGH @acme/x 1.0.1)]}"
printf -- '- Paket privat: @acme/*\n' > "$AUD/docs/WORKFLOW.md"; : > "$CVE_FIX/calls"
out="$(AU priv/package-lock.json)"; rc=$?
ok "audit privat: pola WORKFLOW -> kalimat dengan jumlah, tanpa nama, curl tanpa nama, tanpa POST" "$rc|$(grep -c "tidak ada kerentanan diketahui di OSV per $(date -u +%F) untuk priv/package-lock.json (1 paket privat tidak diperiksa)" <<<"$out")|$(grep -c '@acme' <<<"$out")|$(grep -c '@acme' "$CVE_FIX/calls")|$(grep -c '^api -X POST' "$CFA/calls")" '0|1|0|0|0'
out="$(AU allpriv/package-lock.json)"; ok "audit privat: semua dilewati -> kalimat khusus, bukan 'tidak ada kerentanan'" "$(grep -c 'semua dependensi dilewati (privat); tidak ada yang diperiksa untuk allpriv/package-lock.json' <<<"$out")|$(grep -c 'tidak ada kerentanan' <<<"$out")" '1|0'
rm -f "$AUD/docs/WORKFLOW.md"; cp "$AUD/allpriv/package-lock.json" "$AUD/np/package-lock.json"; printf '@acme:registry=https://corp.example/\n//corp.example/:_authToken=SECRET123\n' > "$AUD/np/.npmrc"
out="$(AU np/package-lock.json)"; ok "audit privat: .npmrc di direktori lockfile dibaca; token tidak tampil" "$(grep -c 'semua dependensi dilewati (privat)' <<<"$out")|$(grep -c 'SECRET123' <<<"$out")" '1|0'
rm -f "$AUD/np/.npmrc"; printf '@acme:registry=https://corp.example/\n' > "$AUD/.npmrc"; out="$(AU np/package-lock.json)"; ok "audit privat: .npmrc di akar repo juga dibaca" "$(grep -c 'semua dependensi dilewati (privat)' <<<"$out")" 1
rm -f "$AUD/.npmrc"
jq -n '{lockfileVersion:3,packages:{"":{},"node_modules/@acme/x":{version:"1.0.0"},"node_modules/aa":{version:"1.0.0"}}}' > "$AUD/priv/package-lock.json"; printf -- '- Paket privat: @acme/*\n' > "$AUD/docs/WORKFLOW.md"; : > "$CFA/calls"; : > "$CFA/last-body"
out="$(AU priv/package-lock.json)"; ok "audit privat: issue untuk paket publik tidak memuat nama privat (judul, badan, keluaran)" "$(grep -c '^api -X POST' "$CFA/calls")|$(grep -c '@acme' "$CFA/calls")|$(grep -c '@acme' "$CFA/last-body")|$(grep -c '@acme' <<<"$out")" '1|0|0|0'
rm -f "$AUD/docs/WORKFLOW.md"
grep -q 'Private packages:' templates/WORKFLOW.md; ok "templat WORKFLOW memuat 'Private packages:'" $? 0
grep -q 'Private packages:' PRIVACY.md && grep -q '~/.npmrc' PRIVACY.md; ok "PRIVACY: sumber pola dan ~/.npmrc tidak dibaca" $? 0
grep -q 'Private packages:' README.md; ok "README menyebut 'Private packages:'" $? 0
grep -q 'Private packages' skills/cve-audit/SKILL.md; ok "skill cve-audit menyebut paket privat" $? 0
grep -q '"version": "1.7.0"' .claude-plugin/plugin.json; ok "plugin.json versi 1.7.0" $? 0
# 0.12.0: watchdog idle autopilot terdokumentasi (#48, #17)
grep -q 'Unattended mode (autopilot)' skills/orchestrate/SKILL.md && grep -q 'exec claude' skills/orchestrate/SKILL.md; ok "orchestrate: subbagian Mode tanpa pengawasan (autopilot) memuat aturan exec claude" $? 0
grep -q 'Idle watchdog' README.md && grep -q -- '--idle-limit' README.md; ok "README: Idle watchdog menyebut --idle-limit" $? 0
grep -q 'AICREW_IDLE_LIMIT' scripts/autopilot.sh && grep -q 'AICREW_TERM_GRACE' scripts/autopilot.sh && grep -q 'AICREW_TRANSCRIPT_DIR' scripts/autopilot.sh; ok "autopilot.sh: komentar kepala mendokumentasikan variabel watchdog" $? 0
grep -q 'git-ignored files' templates/WORKFLOW.md; ok "templat WORKFLOW: Clean up after merge menyebut file yang di-ignore ikut terhapus (#44)" $? 0
# 0.10.0: skill orchestrate, templat WORKFLOW, README memuat integrasi terverifikasi dan menunggu-rilis (#28, #32)
for k in 'integrated.sh' 'periksa-rilis' 'check-release' 'awaiting-release.sh --mark' 'scheduled-workflow.sh'; do grep -qF -- "$k" skills/orchestrate/SKILL.md; ok "orchestrate memuat '$k'" $? 0; done
grep -q 'Awaiting-release label' templates/WORKFLOW.md; ok "templat WORKFLOW: Awaiting-release label" $? 0
grep -q 'Integration is verified' README.md; ok "README: integrasi terverifikasi (integrated.sh)" $? 0

# 3l-5. perbaikan hasil review akhir #25
printf -- '- Paket privat: @acme/*, git.corp.com/tim. Penjelasan, panjang.\n' > "$Q/wfa.md"
ok "final: kalimat penjelas sesudah '. ' tidak jadi pola" "$(CQ --workflow "$Q/wfa.md")" '*:@acme/*|*:git.corp.com/tim'
sed -n 's/^\(- Private packages: \).*/\1@a\/*, git.x.com\/t. x/p' templates/WORKFLOW.md > "$Q/wft.md"; ok "final: templat WORKFLOW terisi contoh tetap terurai bersih" "$(CQ --workflow "$Q/wft.md")" '*:@a/*|*:git.x.com/t'
printf '@acme:registry=https://npm.corp.com/' > "$Q/nonl.npmrc"; ok "final: baris .npmrc terakhir tanpa newline tetap dibaca" "$(CQ --npmrc "$Q/nonl.npmrc")" 'npm:@acme/*'
printf '@acme:registry=//npm.corp.com/\n' > "$Q/pr.npmrc"; ok "final: URL protokol-relatif (//host/) dianggap privat" "$(CQ --npmrc "$Q/pr.npmrc")" 'npm:@acme/*'
printf -- '- Paket privat: a-lib\n- Paket privat: b-lib\n' > "$Q/wf2.md"; ok "final: beberapa baris Paket privat semuanya berlaku" "$(CQ --workflow "$Q/wf2.md")" '*:a-lib|*:b-lib'
cp "$P/h.json" "$P/package-lock.json"
for pat in '***' '?*' '?'; do PL '%s\n' "$pat"; : > "$CVE_FIX/calls"; out="$(CP "$P/package-lock.json" --private "$P/pat")"
  ok "final: pola '$pat' (cocok semua) diabaikan dengan PERINGATAN" "$(grep -c '^npm lodash' "$CVE_FIX/calls")|$(grep -c "^PERINGATAN: pola '\*' mematikan pemeriksaan" "$P/err")" '1|1'; done
printf 'Foo__Bar==1.0\nrequests==2.0.0\n' > "$P/py/requirements.txt"; ok "final: --list PyPI melipat deretan pemisah (PEP 503)" "$($CV --list "$P/py/requirements.txt" 2>/dev/null | cut -f2 | paste -sd, -)" 'foo-bar,requests'
PL 'foo-bar\n'; : > "$CVE_FIX/calls"; out="$(CP "$P/py/requirements.txt" --private "$P/pat")"; ok "final: pola PyPI cocok nama dengan deretan pemisah" "$(grep -c 'foo-' "$CVE_FIX/calls")|$(grep -c '^PyPI requests' "$CVE_FIX/calls")" '0|1'

# 3k-1. cleanup.sh: laporan kandidat cabang/worktree ter-merge (repo git nyata + remote bare lokal; gh palsu untuk REST)
CL="$tmp/cl"; mkdir -p "$CL/bin"; export CL
cat > "$CL/bin/gh" <<'EOF'
#!/usr/bin/env bash
a="$*"; [ -n "${GHLOG:-}" ] && echo "$a" >> "$GHLOG"
case "$a" in
  "api repos/o/r") [ -n "${REPO_FAIL:-}" ] && { echo "HTTP 500" >&2; exit 1; }; echo "{\"default_branch\":\"main\",\"delete_branch_on_merge\":${DBM:-false}}" ;;
  "api repos/o/r/pulls?state=open"*) [ -n "${OPEN_FAIL:-}" ] && { echo "HTTP 500" >&2; exit 1; }; cat "$CL/open.json" ;;
  "api repos/o/r/pulls?head="*) b="${a##*head=}"; b="${b%%&*}"; b="$(printf '%b' "${b//%/\\x}")"; b="${b#o:}"; f="$CL/pr-$(printf '%s' "$b" | tr / _).json"; if [ -f "$f" ]; then cat "$f"; else echo '[]'; fi ;;
esac
EOF
chmod +x "$CL/bin/gh"
G() { git -C "$CL/w" "$@"; }
MK() {   # repo sementara: main (bawaan), integ (integrasi), cabang ter-merge/squash/belum, worktree bersih/kotor/terkunci/terlepas/Orca
  rm -rf "$CL/w" "$CL/remote.git" "$CL"/w-* "$CL/orca"; git init -q --bare "$CL/remote.git"; git --git-dir="$CL/remote.git" symbolic-ref HEAD refs/heads/main
  git clone -q "$CL/remote.git" "$CL/w" 2>/dev/null; G checkout -q -b main; mkdir -p "$CL/w/docs"
  printf -- '- Backend: github — repo: o/r\n3. Cabang integrasi: integ\n' > "$CL/w/docs/WORKFLOW.md"; G add -A; G commit -q -m base; G push -q -u origin main; G remote set-head origin main >/dev/null
  G branch integ; G push -q origin integ
  for n in issue-1 issue-5 issue-6 issue-7 issue-8 fitur/x stack-base; do G checkout -q -b "$n" main; echo "$n" > "$CL/w/$(tr / _ <<<"$n").txt"; G add -A; G commit -q -m "$n"; G push -q origin "$n"; G checkout -q main; G merge -q --no-ff "$n" -m "merge $n"; done
  G push -q origin main
  for n in issue-2 stack-child; do G checkout -q -b "$n" main; echo "$n" > "$CL/w/$n.txt"; G add -A; G commit -q -m "$n"; G push -q origin "$n"; G checkout -q main; done
  for n in issue-3 issue-4; do G checkout -q -b "$n" main; echo "$n" > "$CL/w/$n.txt"; G add -A; G commit -q -m "$n"; G push -q origin "$n"; G checkout -q main; G merge -q --squash "$n"; G commit -q -m "squash $n"; done
  G push -q origin main; S3="$(G rev-parse issue-3)"; S4="$(G rev-parse issue-4)"
  G checkout -q issue-4; echo extra > "$CL/w/extra.txt"; G add -A; G commit -q -m extra; G checkout -q main   # ujung lokal issue-4 menyimpang dari PR
  G worktree add -q "$CL/w-wt-5" issue-5; G worktree add -q "$CL/w-wt-6" issue-6; echo dirty > "$CL/w-wt-6/kotor.txt"
  G worktree add -q "$CL/w-wt-7" issue-7; G worktree lock "$CL/w-wt-7"; G worktree add -q --detach "$CL/w-detached" main
  mkdir -p "$CL/orca/workspaces"; G worktree add -q "$CL/orca/workspaces/w-wt-8" issue-8
  for n in 3 4; do v="S$n"; printf '[{"number":%s,"merged_at":"2026-11-01T00:00:00Z","head":{"ref":"issue-%s","sha":"%s"},"base":{"ref":"main"}}]' "1$n" "$n" "${!v}" > "$CL/pr-issue-$n.json"; done
  printf '[{"number":21,"head":{"ref":"fitur/x"},"base":{"ref":"main"}},{"number":22,"head":{"ref":"stack-child"},"base":{"ref":"stack-base"}}]' > "$CL/open.json"
}
CLN() { (cd "$CL/w" && GH_REPO=o/r PATH="$CL/bin:$PATH" bash "$root/scripts/cleanup.sh" "$@" 2>"$CL/err"); }
TBL() { cut -f1,2,4,5 | LC_ALL=C sort | paste -sd'|' -; }
MK
EXP='cabang-lokal	fitur/x	leluhur	lewati:pr-terbuka|cabang-lokal	issue-1	leluhur	hapus|cabang-lokal	issue-2	-	lewati:belum-ter-merge|cabang-lokal	issue-3	pr-merged	hapus|cabang-lokal	issue-4	-	lewati:belum-ter-merge|cabang-lokal	issue-5	leluhur	hapus|cabang-lokal	issue-6	leluhur	lewati:checkout|cabang-lokal	issue-7	leluhur	lewati:checkout|cabang-lokal	issue-8	leluhur	lewati:checkout|cabang-lokal	stack-base	leluhur	lewati:base-pr-terbuka|cabang-lokal	stack-child	-	lewati:pr-terbuka|cabang-remote	fitur/x	leluhur	lewati:pr-terbuka|cabang-remote	issue-1	leluhur	hapus|cabang-remote	issue-2	-	lewati:belum-ter-merge|cabang-remote	issue-3	pr-merged	hapus|cabang-remote	issue-4	pr-merged	hapus|cabang-remote	issue-5	leluhur	hapus|cabang-remote	issue-6	leluhur	hapus|cabang-remote	issue-7	leluhur	hapus|cabang-remote	issue-8	leluhur	hapus|cabang-remote	stack-base	leluhur	lewati:base-pr-terbuka|cabang-remote	stack-child	-	lewati:pr-terbuka|worktree	w-detached	-	lewati:tanpa-cabang|worktree	w-wt-5	leluhur	hapus|worktree	w-wt-6	-	lewati:kotor|worktree	w-wt-7	-	lewati:terkunci|worktree	w-wt-8	-	lewati:orca'
ok "cleanup laporan: kandidat, bukti, dan semua perlindungan (tabel lengkap)" "$(CLN --no-fetch | TBL)" "$EXP"
ok "cleanup laporan: bawaan tidak menghapus apa pun" "$(G for-each-ref refs/heads | wc -l | tr -d ' ')" 13
ok "cleanup laporan: main dan integ (bawaan dan integrasi) tidak pernah tampil" "$(CLN --no-fetch | cut -f2 | grep -cxE 'main|integ')" 0
ok "cleanup laporan: dengan fetch (tanpa --no-fetch) hasilnya sama" "$(CLN | TBL)" "$EXP"
ok "cleanup laporan: --only orkestrator hanya issue-N dan w-wt-N" "$(CLN --no-fetch --only orkestrator | cut -f2 | grep -cvE '^(issue-[0-9]+|w-wt-[0-9]+)$')" 0
OPEN_FAIL=1 CLN --no-fetch | grep -q "^cabang-remote.issue-1.*lewati:pr-tak-terbaca"; ok "cleanup laporan: daftar PR terbuka tak terbaca -> remote lewati:pr-tak-terbaca" $? 0
G remote set-head origin integ >/dev/null; ok "cleanup laporan: cabang bawaan bukan main (origin/HEAD=integ) dikenali" "$(CLN --no-fetch | cut -f2 | grep -cxE 'integ')" 0; G remote set-head origin main >/dev/null
printf -- '- Backend: gitlab — repo: o/r\n' > "$CL/w/docs/WORKFLOW.md"; out="$(CLN --no-fetch)"; rc=$?; ok "cleanup: Backend gitlab -> exit 0, pesan tidak didukung, tanpa tabel" "$rc|$(grep -c 'tidak didukung' "$CL/err")|$(grep -c . <<<"$out")" '0|1|0'

# 3k-2. cleanup.sh --apply: urutan worktree -> cabang lokal -> remote; hanya yang terbukti; SHA dicetak; idempoten
LB() { G for-each-ref --format='%(refname:short)' refs/heads | LC_ALL=C sort | paste -sd' ' -; }
RB() { git --git-dir="$CL/remote.git" for-each-ref --format='%(refname:short)' refs/heads | LC_ALL=C sort | paste -sd' ' -; }
MK; OUT="$(CLN --no-fetch --apply)"; rc=$?
ok "cleanup apply: exit 0" $rc 0
ok "cleanup apply: cabang lokal tersisa hanya yang tak terbukti/dilindungi" "$(LB)" 'fitur/x integ issue-2 issue-4 issue-6 issue-7 issue-8 main stack-base stack-child'
ok "cleanup apply: cabang remote tersisa hanya yang tak terbukti/dilindungi" "$(RB)" 'fitur/x integ issue-2 main stack-base stack-child'
ok "cleanup apply: worktree bersih dihapus; kotor, terkunci, terlepas, Orca tetap ada" "$([ -d "$CL/w-wt-5" ] && echo ada || echo hilang)|$([ -d "$CL/w-wt-6" ] && echo ada)|$([ -d "$CL/w-wt-7" ] && echo ada)|$([ -d "$CL/w-detached" ] && echo ada)|$([ -d "$CL/orca/workspaces/w-wt-8" ] && echo ada)" 'hilang|ada|ada|ada|ada'
SHA1="$(awk -F'\t' '$1=="cabang-lokal" && $2=="issue-1"{print $3}' <<<"$OUT")"
ok "cleanup apply: SHA ujung dicetak (40 hex) dan aksi dihapus" "$(grep -c "^cabang-lokal.issue-1.${SHA1}.leluhur.dihapus" <<<"$OUT")|${#SHA1}" '1|40'
G branch pulih "$SHA1" 2>/dev/null; ok "cleanup apply: cabang yang dihapus dapat dipulihkan dari SHA yang dicetak" "$(G rev-parse --verify -q refs/heads/pulih >/dev/null && echo pulih)" pulih
G branch -q -D pulih; OUT2="$(CLN --no-fetch --apply)"; rc=$?; ok "cleanup apply: dijalankan lagi -> tak ada yang dihapus, exit 0" "$rc|$(grep -c $'\tdihapus$' <<<"$OUT2")" '0|0'
MK; CLN --no-fetch --issue 1 --apply >/dev/null; ok "cleanup apply --issue 1: hanya issue-1 yang hilang" "$(LB | tr ' ' '\n' | grep -cE '^issue-(1)$')|$(LB | tr ' ' '\n' | grep -cE '^issue-3$')" '0|1'
MK; G checkout -q -b bebas main; echo b > "$CL/w/bebas.txt"; G add -A; G commit -q -m bebas; G push -q origin bebas; G checkout -q main; G merge -q --no-ff bebas -m "merge bebas"; G push -q origin main
CLN --no-fetch --only orkestrator --apply >/dev/null; ok "cleanup apply --only orkestrator: cabang ter-merge bernama bebas tidak disentuh" "$(LB | tr ' ' '\n' | grep -cx bebas)|$(RB | tr ' ' '\n' | grep -cx bebas)" '1|1'
MK; git --git-dir="$CL/remote.git" branch -q -D issue-1; OUT="$(CLN --no-fetch --apply)"; rc=$?
ok "cleanup apply: cabang remote yang sudah dihapus GitHub -> dihapus (idempoten), exit 0" "$rc|$(grep -c $'^cabang-remote\tissue-1\t.*\tdihapus$' <<<"$OUT")" '0|1'
MK; G remote set-url origin "$CL/tidak-ada.git"; OUT="$(CLN --no-fetch --apply)"; rc=$?
ok "cleanup apply: push gagal (bukan 'sudah terhapus') -> lewati:gagal dan exit 1, lokal tetap diproses" "$rc|$(grep -c $'^cabang-remote.*lewati:gagal' <<<"$OUT" | awk '{print ($1>0)?"ada":"nol"}')|$(LB | tr ' ' '\n' | grep -cx issue-1)" '1|ada|0'

# 3k-3. cleanup.sh --after-merge: opsi WORKFLOW "Clean up after merge", langkah 8 orchestrate, izin update-ref
WFO() { printf -- '- Backend: github — repo: o/r\n%s' "$1" > "$CL/w/docs/WORKFLOW.md"; }   # tanpa baris Cabang integrasi: workflow.sh memakai berkas lokal
MK; WFO '- Clean up after merge: ya\n'; CLN --no-fetch --after-merge --issue 1 >/dev/null
ok "setelah-merge: opsi ya -> issue-1 terhapus (lokal dan remote), issue-3 tidak disentuh" "$(LB | tr ' ' '\n' | grep -cx issue-1)|$(RB | tr ' ' '\n' | grep -cx issue-1)|$(LB | tr ' ' '\n' | grep -cx issue-3)" '0|0|1'
MK; WFO ''; CLN --no-fetch --after-merge --issue 1 >/dev/null; ok "setelah-merge: baris hilang = bawaan ya -> terhapus" "$(LB | tr ' ' '\n' | grep -cx issue-1)" 0
MK; WFO '- Clean up after merge: laporkan\n'; out="$(CLN --no-fetch --after-merge --issue 1)"; rc=$?
ok "setelah-merge: opsi laporkan -> hanya melaporkan, tidak ada yang terhapus" "$rc|$(LB | tr ' ' '\n' | grep -cx issue-1)|$(grep -c $'\thapus$' <<<"$out")" '0|1|2'
MK; WFO '- Clean up after merge: tidak\n'; out="$(CLN --no-fetch --after-merge --issue 1)"; rc=$?
ok "setelah-merge: opsi tidak -> tanpa keluaran, tidak terhapus, exit 0" "$rc|$(grep -c . <<<"$out")|$(LB | tr ' ' '\n' | grep -cx issue-1)" '0|0|1'
MK; WFO '- Clean up after merge: mungkin\n'; CLN --no-fetch --after-merge --issue 1 >/dev/null; ok "setelah-merge: nilai tak dikenal diperlakukan laporkan (aman)" "$(LB | tr ' ' '\n' | grep -cx issue-1)" 1
CLN --after-merge >/dev/null 2>&1; ok "setelah-merge tanpa --issue -> exit 64" $? 64
MK; WFO '- Clean up after merge: ya\n'; CLN --no-fetch --after-merge --issue 5 >/dev/null
ok "setelah-merge --issue 5: worktree w-wt-5 dan cabang issue-5 terhapus dalam satu putaran" "$([ -d "$CL/w-wt-5" ] && echo ada || echo hilang)|$(LB | tr ' ' '\n' | grep -cx issue-5)" 'hilang|0'
grep -q 'Clean up after merge:' templates/WORKFLOW.md; ok "templat WORKFLOW memuat 'Clean up after merge:'" $? 0
grep -q 'cleanup.sh --after-merge' skills/orchestrate/SKILL.md && grep -q 'never stops the flow' skills/orchestrate/SKILL.md; ok "orchestrate langkah 8 memanggil cleanup.sh --after-merge dan 'tidak pernah menghentikan'" $? 0
jq -e '.permissions.allow|index("Bash(git update-ref:*)")' templates/autopilot-permissions.json >/dev/null; ok "autopilot-permissions.json memuat git update-ref" $? 0
for r in 'Bash(git merge:*)' 'Bash(make:*)' 'Bash(go test:*)'; do jq -e --arg r "$r" '.permissions.allow|index($r)' templates/autopilot-permissions.json >/dev/null; ok "autopilot-permissions.json memuat $r (#59, #58)" $? 0; done
jq -e '.permissions.deny|map(select(startswith("Bash(git merge")))|length==0' templates/autopilot-permissions.json >/dev/null; ok "autopilot-permissions.json: tidak ada deny yang membatalkan git merge" $? 0

# 3k-4. preflight.sh: setelan GitHub hapus-cabang-saat-merge dan jumlah cabang ter-merge (bukti offline)
PF() { (cd "$CL/w" && GH_REPO=o/r PATH="$CL/bin:$PATH" bash "$root/scripts/preflight.sh" github 2>&1); }
MK; out="$(DBM=false PF)"; ok "preflight: delete_branch_on_merge=false -> AWAS beserta perintah PATCH" "$(grep -c '^AWAS.*delete_branch_on_merge=false.*gh api -X PATCH repos/o/r -F delete_branch_on_merge=true' <<<"$out")" 1
out="$(DBM=true PF)"; ok "preflight: delete_branch_on_merge=true -> ok" "$(grep -c '^ok.*cabang dihapus otomatis saat merge' <<<"$out")|$(grep -c 'delete_branch_on_merge=false' <<<"$out")" '1|0'
# 3k-5. preflight (#66 D): aturan 'gh pr merge' dituntut sesuai mode merge (agent-after-qa -> AWAS, owner -> info)
PFM() { (cd "$CL/w" && HOME="$tmp/pp/h" AICREW_MERGE_MODE="$1" GH_REPO=o/r PATH="$CL/bin:$PATH" DBM=true bash "$root/scripts/preflight.sh" github 2>&1); }
rm -rf "$CL/w/.claude"; out="$(PFM agent-after-qa)"; ok "preflight (#66): mode agent-after-qa tanpa aturan gh pr merge -> AWAS" "$(grep -c '^AWAS.*agent-after-qa.*gh pr merge' <<<"$out")|$(grep -c '^info.*gh pr merge' <<<"$out")" '1|0'
out="$(PFM owner)"; ok "preflight (#66): mode owner tanpa aturan gh pr merge -> tetap info" "$(grep -c '^info.*gh pr merge' <<<"$out")|$(grep -c '^AWAS.*gh pr merge' <<<"$out")" '1|0'
mkdir -p "$CL/w/.claude"; printf '{"permissions":{"allow":["Bash(gh pr merge:*)"]}}' > "$CL/w/.claude/settings.local.json"; out="$(PFM agent-after-qa)"
ok "preflight (#66): mode agent-after-qa dengan aturan -> ok, tanpa AWAS gh pr merge" "$(grep -c "^ok.*'gh pr merge' ada" <<<"$out")|$(grep -c '^AWAS.*gh pr merge' <<<"$out")" '1|0'
grep -qF 'merge mode `agent-after-qa`' "$root/README.md"; ok "README (#66): preflight dan mode merge agent-after-qa" $? 0
rm -rf "$CL/w/.claude"; out="$(AICREW_MERGE_MODE= PFM '')"; ok "preflight (#66): mode kosong -> owner (info)" "$(grep -c '^info.*gh pr merge' <<<"$out")" 1
ok "preflight: ada cabang ter-merge -> info jumlah (bukti offline)" "$(DBM=true PF | grep -c '^info.* 7 cabang ter-merge')" 1
rm -f "$CL/ghlog"; DBM=true GHLOG="$CL/ghlog" PF >/dev/null; ok "preflight: tidak memanggil REST pulls (bukti offline saja)" "$(grep -c 'pulls' "$CL/ghlog" 2>/dev/null; true)" 0
G remote remove origin; ok "preflight: tanpa remote -> tanpa baris info jumlah" "$(DBM=true PF | grep -c 'cabang ter-merge')" 0

# 3k-5. README menjelaskan pembersihan cabang/worktree dan perubahan perilaku bawaan
grep -q 'cleanup.sh' README.md && grep -q 'Clean up after merge' README.md && grep -q 'default `yes`' README.md && grep -q 'delete_branch_on_merge' README.md; ok "README: cleanup.sh, Clean up after merge, bawaan ya, delete_branch_on_merge" $? 0

# 3k-6. perbaikan hasil review akhir (keselamatan data)
RG="$(command -v git)"; mkdir -p "$CL/gbin"; printf '#!/usr/bin/env bash\nif [ "$1" = worktree ] && [ "$2" = remove ]; then echo "fatal: simulasi gagal" >&2; exit 1; fi\nexec "$REAL_GIT" "$@"\n' > "$CL/gbin/git"; chmod +x "$CL/gbin/git"
# opsi WORKFLOW: huruf kapital, markup, baris ada tapi tak terbaca, dan WORKFLOW.md tak terbaca -> tidak menghapus
for wv in '- Clean up after merge: Tidak' '- **Clean up after merge:** tidak' '- Clean up after merge: `Laporkan`' '- Clean up after merge: {{ya (bawaan) | laporkan | tidak}}'; do
  MK; WFO "$wv"$'\n'; CLN --no-fetch --after-merge --issue 1 >/dev/null; ok "setelah-merge: '$wv' -> tidak menghapus" "$(LB | tr ' ' '\n' | grep -cx issue-1)" 1
done
MK; WFO '- Clean up after merge: YA\n'; CLN --no-fetch --after-merge --issue 1 >/dev/null; ok "setelah-merge: 'YA' (kapital) dibaca sebagai ya -> menghapus" "$(LB | tr ' ' '\n' | grep -cx issue-1)" 0
MK; rm -f "$CL/w/docs/WORKFLOW.md"; CLN --no-fetch --after-merge --issue 1 >/dev/null; ok "setelah-merge: WORKFLOW.md tak terbaca -> tidak menghapus" "$(LB | tr ' ' '\n' | grep -cx issue-1)" 1
# hapus remote dengan CAS: teman mendorong commit setelah fetch -> tidak boleh hilang
MK; rm -rf "$CL/mate"; git clone -q "$CL/remote.git" "$CL/mate" 2>/dev/null; git -C "$CL/mate" checkout -q issue-1; echo more > "$CL/mate/more.txt"; git -C "$CL/mate" add -A; git -C "$CL/mate" commit -q -m more; git -C "$CL/mate" push -q origin issue-1
OUT="$(CLN --no-fetch --apply)"; rc=$?; ok "apply: remote didorong orang lain setelah fetch -> tidak dihapus (CAS), exit 1" "$rc|$(RB | tr ' ' '\n' | grep -cx issue-1)|$(grep -c $'^cabang-remote\tissue-1\t.*lewati:gagal' <<<"$OUT")" '1|1|1'
rm -rf "$CL/mate"
# worktree gagal dihapus -> cabangnya tidak boleh ikut terhapus
MK; OUT="$( (cd "$CL/w" && REAL_GIT="$RG" GH_REPO=o/r PATH="$CL/gbin:$CL/bin:$PATH" bash "$root/scripts/cleanup.sh" --no-fetch --apply 2>/dev/null) )"; rc=$?
ok "apply: git worktree remove gagal -> worktree dan cabang issue-5 tetap ada, exit 1" "$rc|$([ -d "$CL/w-wt-5" ] && echo ada)|$(LB | tr ' ' '\n' | grep -cx issue-5)|$(grep -c $'^worktree\tw-wt-5\t.*lewati:gagal' <<<"$OUT")" '1|ada|1|1'
# cabang bawaan tak dapat ditentukan -> fail-closed
MK; G remote set-head origin -d >/dev/null; out="$(REPO_FAIL=1 CLN --no-fetch --apply)"; rc=$?
ok "apply: cabang bawaan tak diketahui -> exit 1, main tetap ada, pesan jelas" "$rc|$(LB | tr ' ' '\n' | grep -cx main)|$(grep -c 'cabang bawaan' "$CL/err")" '1|1|1'
ok "hitung: cabang bawaan tak diketahui -> 0 (preflight diam)" "$(REPO_FAIL=1 CLN --hitung)" 0
# cabang dan worktree baru tanpa commit (ujung sama dengan basis) tidak boleh dihapus
MK; G branch issue-9 main; G push -q origin issue-9; G worktree add -q "$CL/w-wt-9" issue-9; OUT="$(CLN --no-fetch --apply)"
ok "apply: issue-9 baru (ujung = basis) -> worktree, cabang lokal, dan remote tetap ada" "$([ -d "$CL/w-wt-9" ] && echo ada)|$(LB | tr ' ' '\n' | grep -cx issue-9)|$(RB | tr ' ' '\n' | grep -cx issue-9)|$(grep -c 'lewati:baru-tanpa-commit' <<<"$OUT")" 'ada|1|1|3'
grep -q 'git-ignored files' README.md; ok "README: menyebut berkas yang di-.gitignore ikut terhapus bersama worktree" $? 0

# 3k-7. PR bertumpuk: bukti pr-merged hanya sah bila base PR = cabang bawaan/integrasi (kasus nyata Nexora: PR di-merge ke cabang induk, bukan ke integrasi)
MK
for n in 11 12; do G checkout -q -b "issue-$n" main; echo "$n" > "$CL/w/issue-$n.txt"; G add -A; G commit -q -m "issue-$n"; G push -q origin "issue-$n"; G checkout -q main; done
T11="$(G rev-parse issue-11)"; T12="$(G rev-parse issue-12)"
printf '[{"number":31,"merged_at":"2026-11-01T01:32:00Z","head":{"ref":"issue-11","sha":"%s"},"base":{"ref":"issue-10"}}]' "$T11" > "$CL/pr-issue-11.json"   # di-merge ke cabang induk issue-10
printf '[{"number":32,"merged_at":"2026-11-01T01:32:00Z","head":{"ref":"issue-12","sha":"%s"},"base":{"ref":"integ"}}]' "$T12" > "$CL/pr-issue-12.json"      # di-merge ke cabang integrasi
OUT="$(CLN --no-fetch --apply)"
ok "PR merged ke cabang induk (bukan bawaan/integrasi) -> bukan bukti ter-merge, issue-11 tetap ada (lokal dan remote)" "$(LB | tr ' ' '\n' | grep -cx issue-11)|$(RB | tr ' ' '\n' | grep -cx issue-11)|$(grep -c $'^cabang-lokal\tissue-11\t.*\t-\tlewati:belum-ter-merge' <<<"$OUT")" '1|1|1'
ok "PR merged ke cabang integrasi -> tetap bukti sah, issue-12 dihapus" "$(LB | tr ' ' '\n' | grep -cx issue-12)|$(RB | tr ' ' '\n' | grep -cx issue-12)" '0|0'
MK; DBM=false out="$(cd "$CL/w" && GH_REPO=o/r PATH="$CL/bin:$PATH" bash "$root/scripts/preflight.sh" github 2>&1)"; ok "preflight: AWAS menyebut dampak PR bertumpuk salah-base" "$(grep -c 'PR bertumpuk' <<<"$out")" 1

# 3m. integrasi terverifikasi (#28, #32): gh palsu REST (berkas $MI_FX/<path dgn / ? = & jadi _>), repo git sementara + remote bare
MI="$tmp/mi"; mkdir -p "$MI/bin" "$MI/fx"
cat > "$MI/bin/gh" <<'GHEOF'
#!/usr/bin/env bash
# gh palsu: hanya `gh api [-X M] [-H x] [--paginate] [-f k=v] <path>`; GET membaca $MI_FX/<path>, selain GET dicatat di $MI_FX/calls
ORIG="$*"; [ "$1" = api ] || exit 1; shift; m=GET; path=""
while [ $# -gt 0 ]; do case "$1" in -X) m="$2"; shift 2 ;; -H|-f|-F|--jq|-q|--input) shift 2 ;; --paginate) shift ;; -*) shift ;; *) path="$1"; shift ;; esac; done
[ "${MI_FAIL:-}" != 1 ] || { echo "HTTP 500" >&2; exit 1; }
[ "$m" = GET ] || { echo "$m $path :: $ORIG" >> "$MI_FX/calls"; echo '{}'; exit 0; }
f="$MI_FX/$(printf '%s' "$path" | sed 's#[/?=&]#_#g')"; [ -f "$f" ] && cat "$f" || { echo "HTTP 404 Not Found" >&2; exit 1; }
GHEOF
chmod +x "$MI/bin/gh"
git init -q --bare "$MI/o.git"; git init -q "$MI/w" && cd "$MI/w" || exit 1
git remote add origin "$MI/o.git"; git checkout -q -b main; echo a > a; git add a; git commit -q -m A; git push -q origin main
git checkout -q -b integrasi; echo i > i; git add i; git commit -q -m I1; I1="$(git rev-parse HEAD)"; git push -q origin integrasi
git checkout -q -b induk main; echo x > x; git add x; git commit -q -m X; X1="$(git rev-parse HEAD)"; git push -q origin induk; git checkout -q main
mkdir -p docs; printf -- '- Cabang integrasi: integrasi\n' > docs/WORKFLOW.md
MIPR() { printf '{"merged_at":%s,"merge_commit_sha":"%s","head":{"sha":"%s"},"base":{"ref":"%s"}}' "$2" "$3" "$4" "$5" > "$MI/fx/repos_o_r_pulls_$1"; } # n merged_at merge_sha head_sha base
echo '{"default_branch":"main"}' > "$MI/fx/repos_o_r"
TI() { (cd "$MI/w" && GH_REPO=o/r MI_FX="$MI/fx" PATH="$MI/bin:$PATH" bash "$root/scripts/integrated.sh" "$@" 2>&1); }
MIPR 1 '"2026-11-01T00:00:00Z"' "$X1" "$X1" integrasi; out="$(TI 1)"; ok "terintegrasi: base = integrasi dan merged -> 0" "$?" 0
MIPR 2 '"2026-11-01T00:00:00Z"' "$I1" "$X1" induk; out="$(TI 2)"; ok "terintegrasi: base induk, merge_commit_sha leluhur integrasi -> 0" "$?" 0
MIPR 3 '"2026-11-01T00:00:00Z"' "$X1" "$I1" induk; out="$(TI 3)"; ok "terintegrasi: base induk, head.sha leluhur integrasi -> 0" "$?" 0
MIPR 4 '"2026-11-01T00:00:00Z"' "$X1" "$X1" induk; out="$(TI 4)"; rc=$?; ok "terintegrasi: base induk, tak ada SHA leluhur -> 1, pesan menyebut induk dan integrasi" "$rc|$(grep -c 'ter-merge ke induk, belum ke integrasi' <<<"$out")" '1|1'
MIPR 5 null "$X1" "$X1" integrasi; out="$(TI 5)"; rc=$?; ok "terintegrasi: merged_at kosong walau base = integrasi -> 1" "$rc|$(grep -c 'belum merged' <<<"$out")" '1|1'
mv "$MI/w/docs/WORKFLOW.md" "$MI/w/docs/WF.bak"; out="$(TI 4)"; ok "terintegrasi: WORKFLOW tak terbaca dan base bukan bawaan -> 2 (bukan 'tanpa integrasi')" "$?" 2
MIPR 6 '"2026-11-01T00:00:00Z"' "$X1" "$X1" main; out="$(TI 6)"; ok "terintegrasi: WORKFLOW tak terbaca tetapi base = bawaan -> 0" "$?" 0
mv "$MI/w/docs/WF.bak" "$MI/w/docs/WORKFLOW.md"; printf -- '- CVE check: ya\n' > "$MI/w/docs/WORKFLOW.md"; out="$(TI 6)"; ok "terintegrasi: WORKFLOW terbaca tanpa baris Cabang integrasi, PR ke cabang bawaan -> 0" "$?" 0
out="$(TI 4)"; ok "terintegrasi: tanpa baris Cabang integrasi, PR ke cabang induk (bukan bawaan) -> 2 (tidak lolos diam-diam)" "$?" 2
printf -- '- Cabang integrasi: tidak ada\n' > "$MI/w/docs/WORKFLOW.md"; out="$(TI 6)"; ok "terintegrasi: 'Cabang integrasi: tidak ada' bukan nama cabang -> PR ke bawaan 0" "$?" 0
out="$(TI 4)"; ok "terintegrasi: 'Cabang integrasi: tidak ada' dan PR ke induk -> 2 (bukan fetch 'tidak')" "$?|$(grep -c 'origin/tidak' <<<"$out")" '2|0'
printf -- '- Cabang integrasi: integrasi\n' > "$MI/w/docs/WORKFLOW.md"; out="$(MI_FAIL=1 TI 4)"; ok "terintegrasi: REST gagal -> 2" "$?" 2

# 3m-2. scheduled-workflow.sh dan peringatan gerbang (#32)
AT() { (cd "$MI/w" && GH_REPO=o/r MI_FX="$MI/fx" PATH="$MI/bin:$PATH" bash "$root/scripts/scheduled-workflow.sh" "$@" 2>&1); }
WF=".github_workflows"; pf() { printf '%s' "$2" > "$MI/fx/repos_o_r_contents_.github_workflows_$1_ref_H1"; }
pf v.yml $'on:\n  schedule:\n    - cron: "0 3 * * *"\njobs: {}\n'; pf d.yml $'on:\n  workflow_dispatch:\njobs: {}\n'; pf inline.yml $'on: [push, workflow_dispatch]\n'; pf ci.yml $'on:\n  push:\njobs: {}\n'
echo '[{"filename":".github/workflows/v.yml","status":"added"},{"filename":".github/workflows/ci.yml","status":"modified"},{"filename":".github/workflows/gone.yml","status":"removed"},{"filename":".github/workflows/d.yml","status":"renamed"},{"filename":".github/dependabot.yml","status":"added"},{"filename":"README.md","status":"modified"}]' > "$MI/fx/repos_o_r_pulls_7_files"
out="$(AT 7 H1)"; rc=$?; ok "alur-terjadwal: schedule, workflow_dispatch (rename), dependabot terdaftar; ci biasa, removed, README tidak" "$rc|$(sort <<<"$out" | tr '\n' ' ')" '0|.github/dependabot.yml .github/workflows/d.yml .github/workflows/v.yml '
echo '[{"filename":".github/workflows/inline.yml","status":"added"}]' > "$MI/fx/repos_o_r_pulls_8_files"; out="$(AT 8 H1)"; ok "alur-terjadwal: workflow_dispatch bentuk inline (on: [push, workflow_dispatch]) terdaftar" "$out" ".github/workflows/inline.yml"
echo '[{"filename":"README.md","status":"modified"}]' > "$MI/fx/repos_o_r_pulls_9_files"; out="$(AT 9 H1)"; ok "alur-terjadwal: PR tanpa berkas .github -> kosong, exit 0" "$?|$out" '0|'
echo '[{"filename":".github/workflows/missing.yml","status":"added"}]' > "$MI/fx/repos_o_r_pulls_10_files"; out="$(AT 10 H1)"; ok "alur-terjadwal: isi workflow tak terbaca -> exit 2" "$?" 2
out="$(MI_FAIL=1 AT 7 H1)"; ok "alur-terjadwal: daftar berkas gagal (REST) -> exit 2" "$?" 2
# gerbang: berkas workflow terjadwal di PR ke cabang non-bawaan -> PERINGATAN (tidak memblokir); ke cabang bawaan -> tanpa peringatan
mkdir -p "$CF/abc1234567/.github/workflows"; printf 'on:\n  schedule:\n    - cron: "0 3 * * *"\n' > "$CF/abc1234567/.github/workflows/v.yml"; printf 'on:\n  push:\n' > "$CF/abc1234567/.github/workflows/ci.yml"
DWF=$'diff --git a/.github/workflows/v.yml b/.github/workflows/v.yml\n+x'; DCI=$'diff --git a/.github/workflows/ci.yml b/.github/workflows/ci.yml\n+x'
out="$(export DIFF="$DWF" CF_DEFAULT=trunk; GE)"; rc=$?; ok "gerbang alur: workflow terjadwal, tujuan main bukan bawaan (trunk) -> PERINGATAN, exit 0" "$rc|$(grep -c '^PERINGATAN: alur terjadwal .github/workflows/v.yml tidak aktif sampai ada di cabang bawaan (trunk)' <<<"$out")" '0|1'
out="$(export DIFF="$DWF" CF_DEFAULT=main; GE)"; rc=$?; ok "gerbang alur: tujuan = cabang bawaan -> tanpa peringatan" "$rc|$(grep -c 'alur terjadwal' <<<"$out")" '0|0'
out="$(export DIFF="$DCI" CF_DEFAULT=trunk; GE)"; rc=$?; ok "gerbang alur: workflow tanpa pemicu terjadwal -> tanpa peringatan" "$rc|$(grep -c 'alur terjadwal' <<<"$out")" '0|0'
out="$(export DIFF="$DWF" CF_DEFAULT=trunk CF_ERR=1 CF_ERR_PATH=.github/workflows/v.yml; GE)"; rc=$?; ok "gerbang alur: isi workflow tak terbaca -> PERINGATAN 'tidak dapat diperiksa', tetap exit 0 (bukan penghalang)" "$rc|$(grep -c '^PERINGATAN: alur terjadwal tidak dapat diperiksa' <<<"$out")" '0|1'
rm -rf "$CF/abc1234567/.github"

# 3m-3. label menunggu-rilis, awaiting-release.sh --mark/--cek, resume.sh periksa-rilis (#32)
LB() { (cd "$MI/w" && env -u AICREW_LABEL_WAITING "$@" bash "$root/scripts/label.sh" waiting 2>&1); }
ok "label waiting: bawaan awaiting-release" "$(LB)" awaiting-release
ok "label waiting: env AICREW_LABEL_WAITING" "$(AICREW_LABEL_WAITING=tunggu-x; cd "$MI/w" && AICREW_LABEL_WAITING=tunggu-x bash "$root/scripts/label.sh" waiting)" tunggu-x
printf -- '- Cabang integrasi: integrasi\n- Awaiting-release label: tunggu-rilis\n' > "$MI/w/docs/WORKFLOW.md"; ok "label waiting: baris 'Awaiting-release label' di WORKFLOW" "$(LB)" tunggu-rilis
printf -- '- Cabang integrasi: integrasi\n' > "$MI/w/docs/WORKFLOW.md"
MR() { (cd "$MI/w" && GH_REPO=o/r MI_FX="$MI/fx" PATH="$MI/bin:$PATH" bash "$root/scripts/awaiting-release.sh" "$@" 2>&1); }
MIPR 7 '"2026-11-01T00:00:00Z"' "$I1" H1 integrasi; : > "$MI/fx/calls"
out="$(MR --mark 55 7)"; rc=$?
ok "menunggu-rilis --mark: komentar berpenanda memuat jalur berkas, label dipasang" "$rc|$(grep -c '^POST repos/o/r/issues/55/comments' "$MI/fx/calls")|$(grep -c 'aicrew-menunggu-rilis' "$MI/fx/calls")|$(grep -c -- '- .github/workflows/v.yml' "$MI/fx/calls")|$(grep -c '^POST repos/o/r/issues/55/labels .*awaiting-release' "$MI/fx/calls")" '0|1|1|1|1'
MIPR 9 '"2026-11-01T00:00:00Z"' "$I1" H1 integrasi; : > "$MI/fx/calls"; out="$(MR --mark 56 9)"; ok "menunggu-rilis --mark: PR tanpa berkas pemicu -> tidak menulis apa pun, exit 0" "$?|$(wc -l < "$MI/fx/calls" | tr -d ' ')" '0|0'
out="$(MI_FAIL=1 MR --mark 55 7)"; ok "menunggu-rilis --mark: REST gagal -> exit 2" "$?" 2
printf '[{"body":"komentar lain"},{"body":"<!-- aicrew-menunggu-rilis -->\\nMenunggu rilis.\\n- .github/workflows/v.yml\\n- .github/dependabot.yml"}]' > "$MI/fx/repos_o_r_issues_55_comments"
printf 'x' > "$MI/fx/repos_o_r_contents_.github_workflows_v.yml_ref_main"
out="$(MR --check 55)"; rc=$?; ok "menunggu-rilis --check: dependabot.yml belum ada di cabang bawaan -> exit 1, menyebut jalur yang belum" "$rc|$(grep -c '.github/dependabot.yml' <<<"$out")|$(grep -c 'siap' <<<"$out")" '1|1|0'
printf 'x' > "$MI/fx/repos_o_r_contents_.github_dependabot.yml_ref_main"; out="$(MR --check 55)"; ok "menunggu-rilis --check: semua berkas ada di cabang bawaan -> exit 0 'siap'" "$?|$out" '0|siap'
printf '[{"body":"komentar lain"}]' > "$MI/fx/repos_o_r_issues_57_comments"; out="$(MR --check 57)"; ok "menunggu-rilis --check: tanpa komentar berpenanda -> exit 2" "$?" 2
out="$(MI_FAIL=1 MR --check 55)"; ok "menunggu-rilis --check: REST gagal -> exit 2" "$?" 2
printf '[{"body":"<!-- aicrew-menunggu-rilis -->\\nPR lama.\\n- .github/workflows/old.yml"},{"body":"<!-- aicrew-menunggu-rilis -->\\nPR baru.\\n- .github/workflows/v.yml"}]' > "$MI/fx/repos_o_r_issues_58_comments"
out="$(MR --check 58)"; rc=$?; ok "menunggu-rilis --check: jalur dari SEMUA komentar berpenanda dihitung (old.yml belum ada -> exit 1)" "$rc|$(grep -c 'old.yml' <<<"$out")" '1|1'
# resume.sh: issue terbuka berlabel menunggu-rilis -> aksi periksa-rilis
echo '[{"number":55,"labels":[{"name":"di-integrasi"},{"name":"menunggu-rilis"}]},{"number":56,"pull_request":{},"labels":[{"name":"menunggu-rilis"}]}]' > "$MI/fx/repos_o_r_issues_state_open_labels_menunggu-rilis_per_page_100"
out="$(cd "$MI/w" && GH_REPO=o/r MI_FX="$MI/fx" PATH="$MI/bin:$PATH" bash "$root/scripts/resume.sh" 2>&1 | cut -f1,2 | tr '\t\n' '::')"; ok "resume: issue berlabel menunggu-rilis -> check-release (PR diabaikan)" "$out" "55:check-release:"
ok "resume: check-release membawa nama lama periksa-rilis di kolom 4" "$(cd "$MI/w" && GH_REPO=o/r MI_FX="$MI/fx" PATH="$MI/bin:$PATH" bash "$root/scripts/resume.sh" 2>&1 | cut -f1,4 | tr '\t\n' '::')" "55:periksa-rilis:"

# 3m-4. cve-audit.sh: alur terjadwal/dependabot yang hanya ada di cabang integrasi (#32)
CAU() { (cd "$MI/w" && PATH="$MI/bin:$PATH" GH_REPO=o/r bash "$root/scripts/cve-audit.sh" 2>&1); }
(cd "$MI/w" && git checkout -q integrasi && mkdir -p .github/workflows && printf 'on:\n  schedule:\n    - cron: "0 3 * * *"\n' > .github/workflows/v.yml && printf 'on:\n  push:\n' > .github/workflows/ci.yml && printf 'version: 2\n' > .github/dependabot.yml && git add .github && git commit -q -m alur && git push -q origin integrasi && git checkout -q main)
ok "cve-audit: schedule + dependabot hanya di integrasi (ci biasa tidak dihitung) -> '2 alur terjadwal belum aktif'" "$(grep -c '^2 alur terjadwal belum aktif (hanya di integrasi)$' <<<"$(CAU)")" 1
printf -- '- CVE check: ya\n' > "$MI/w/docs/WORKFLOW.md"; ok "cve-audit: tanpa cabang integrasi -> tanpa baris alur" "$(grep -c 'alur terjadwal' <<<"$(CAU)")" 0
printf -- '- Cabang integrasi: integrasi\n' > "$MI/w/docs/WORKFLOW.md"
(cd "$MI/w" && git merge -q --no-edit integrasi && git push -q origin main)
ok "cve-audit: alur sudah ada di cabang bawaan -> tanpa baris" "$(grep -c 'alur terjadwal' <<<"$(CAU)")" 0
cd "$root" || exit 1

# templat dependabot.yml: pengelompokan action dan aturan keputusan toolchain (#43)
DB="$root/templates/dependabot.yml"
[ -f "$DB" ]; ok "dependabot.yml: berkas templat ada" $? 0
for k in 'version: 2' 'groups' 'github-actions' 'target-branch' 'needs-principal'; do grep -q -- "$k" "$DB" 2>/dev/null; ok "dependabot.yml memuat '$k'" $? 0; done
if python3 -c 'import yaml' 2>/dev/null; then python3 -c 'import sys,yaml; yaml.safe_load(open(sys.argv[1]))' "$DB" 2>/dev/null; ok "dependabot.yml: YAML valid" $? 0; else ok "dependabot.yml: YAML dilewati (PyYAML tak ada)" 0 0; fi

# 3m-5. skill cve-audit: pola jembatan untuk repo yang dirilis dari cabang non-bawaan (#42)
grep -q 'Repos released from a non-default branch' skills/cve-audit/SKILL.md && grep -q 'target-branch' skills/cve-audit/SKILL.md && grep -q 'ref:' skills/cve-audit/SKILL.md && grep -q 'add/add' skills/cve-audit/SKILL.md && grep -q 'awaiting-release' skills/cve-audit/SKILL.md; ok "skill cve-audit: pola jembatan (target-branch, ref:, add/add, menunggu-rilis)" $? 0

# 3n-1. release-notes.sh: bagian catatan rilis dari baris bertanda di badan PR (#30)
RN="$tmp/rn"; mkdir -p "$RN/fx" "$RN/w/docs"; git init -q --bare "$RN/o.git"; git init -q "$RN/w"
(cd "$RN/w" && git remote add origin "$RN/o.git" && git checkout -q -b main && git commit -q --allow-empty -m A && git tag v0.1.0 && git commit -q --allow-empty -m PR10 && git tag v0.2.0 \
  && for n in 11 12 13 14 15 16 17; do git commit -q --allow-empty -m "PR$n"; git tag "p$n"; done \
  && git checkout -q -b integrasi v0.2.0 && git commit -q --allow-empty -m PR30 && git tag p30 && git checkout -q main && git push -q origin main integrasi --tags)
SH() { git -C "$RN/w" rev-parse "$1"; }
NP() { jq -nc --argjson n "$1" --arg base "$2" --arg sha "$3" --arg body "$4" --arg lab "$5" --argjson merged "${6:-true}" '{number:$n,title:("PR "+($n|tostring)),merged_at:(if $merged then "2026-11-01T00:00:00Z" else null end),merge_commit_sha:$sha,base:{ref:$base},body:$body,labels:($lab|split(",")|map(select(.!="")|{name:.}))}'; }
PG="$RN/fx/repos_o_r_pulls_state_closed_per_page_100_page"
{ NP 12 main "$(SH p12)" $'Release note: Fixed - bug dua\r\nBehavior change: bawaan x berubah\r' ""
  NP 13 main "$(SH p13)" $'intro\n```\nRelease note: Added - dalam blok kode\n```\n<!--\nRelease note: Changed - dalam komentar\n-->\nRelease note: -' ""
  NP 14 main "$(SH p14)" 'tidak ada baris bertanda' ""
  NP 15 main "$(SH p15)" 'Release note: Secuirty - typo kategori' ""
  NP 16 main "$(SH p16)" 'Release note: Changed - perbaikan auth' "needs-security"
  NP 17 main "$(SH p17)" '- Release note: Security - perbaiki sesi' ""
  NP 30 integrasi "$(SH p30)" 'Release note: Added - fitur integrasi' ""; } | jq -sc . > "${PG}_1"
{ NP 11 main "$(SH p11)" 'Release note: Added - fitur satu' ""
  NP 10 main "$(SH v0.2.0)" 'Release note: Added - fitur lama' ""
  NP 7 main "$(SH v0.1.0)" 'Release note: Added - sangat lama' ""
  NP 18 main "$(SH p18 2>/dev/null || SH p17)" 'Release note: Added - tidak di-merge' "" false
  NP 19 fitur "$(SH p17)" 'Release note: Added - basis lain' ""; } | jq -sc . > "${PG}_2"
echo '[]' > "${PG}_3"; echo '{"default_branch":"main"}' > "$RN/fx/repos_o_r"
printf -- '- Release notes: CHANGELOG.md\n' > "$RN/w/docs/WORKFLOW.md"
RNS() { (cd "$RN/w" && GH_REPO=o/r MI_FX="$RN/fx" PATH="$MI/bin:$PATH" bash "$root/scripts/release-notes.sh" "$@"); }
EXP=$'## [0.3.0] - 2026-11-02\n\n### Added\n\n- fitur satu (#11)\n\n### Changed\n\n- perbaikan auth (#16)\n\n### Fixed\n\n- bug dua (#12)\n\n### Security\n\n- perbaiki sesi (#17)\n\n### Behavior changes\n\n- bawaan x berubah (#12)'
out="$(RNS --versi 0.3.0 --tanggal 2026-11-02 2>"$RN/err")"; rc=$?
ok "release-notes: bagian tersusun urut kategori dan nomor PR (halaman 2, CRLF, '- ' di depan baris, tag lama dan PR basis lain/tak ter-merge tidak ikut)" "$rc|$([ "$out" = "$EXP" ] && echo sama || echo beda)" '0|sama'
ok "release-notes: tanpa \\r, tanpa isi blok kode/komentar HTML di keluaran" "$(printf '%s' "$out" | grep -c $'\r')|$(grep -c 'dalam blok kode\|dalam komentar' <<<"$out")" '0|0'
ok "release-notes: PERINGATAN untuk PR tanpa baris (#14), kategori tak dikenal (#15), needs-security tanpa Security (#16); PR internal (#13) tanpa peringatan" "$(grep -c '^PERINGATAN: PR #14 ' "$RN/err")|$(grep -c '^PERINGATAN: PR #15 .*kategori tak dikenal' "$RN/err")|$(grep -c '^PERINGATAN: PR #16 .*needs-security' "$RN/err")|$(grep -c '#13' "$RN/err")" '1|1|1|0'
out2="$(RNS --versi 0.3.0 --tanggal 2026-11-02 2>/dev/null)"; ok "release-notes: dijalankan ulang -> keluaran sama" "$([ "$out" = "$out2" ] && echo sama || echo beda)" sama
out="$(RNS --versi 0.2.0 --tanggal 2026-11-02 2>/dev/null)"; ok "release-notes: versi yang sudah bertag memakai tag di bawahnya dan batas atas tag itu (hanya PR #10)" "$(grep -c 'fitur lama (#10)' <<<"$out")|$(grep -c 'fitur satu' <<<"$out")|$(grep -c 'sangat lama' <<<"$out")" '1|0|0'
out="$(RNS --versi 0.1.0 2>"$RN/err")"; rc=$?; ok "release-notes: tanpa tag sebelumnya dan tanpa --since -> exit 2, stdout kosong, petunjuk --since" "$rc|$out|$(grep -c -- '--since' "$RN/err")" '2||1'
out="$(RNS --versi 0.9.0 --sejak "$(SH v0.1.0)" --tanggal 2026-11-02 2>/dev/null)"; ok "release-notes: --sejak <ref> menggantikan tag sebelumnya (v0.9.0 belum bertag: #10 dan #11 ikut, #7 tidak)" "$(grep -c 'fitur lama (#10)' <<<"$out")|$(grep -c 'fitur satu (#11)' <<<"$out")|$(grep -c 'sangat lama' <<<"$out")" '1|1|0'
out="$(MI_FAIL=1 RNS --versi 0.3.0 2>/dev/null)"; rc=$?; ok "release-notes: REST gagal -> exit 2, stdout kosong" "$rc|$out" '2|'
printf -- '- Release notes: CHANGELOG.md\n- Cabang integrasi: integrasi\n' > "$RN/w/docs/WORKFLOW.md"
out="$(RNS --versi 0.3.0 --tanggal 2026-11-02 2>/dev/null)"; ok "release-notes: PR ke cabang integrasi ikut bila WORKFLOW menyebut integrasi" "$(grep -c 'fitur integrasi (#30)' <<<"$out")" 1
for v in 'none' 'external' ; do printf -- "- Release notes: $v\n" > "$RN/w/docs/WORKFLOW.md"; out="$(RNS --versi 0.3.0 2>/dev/null)"; ok "release-notes: opsi '$v' -> stdout kosong, exit 0" "$?|$out" '0|'; done
printf -- '- Release notes: {{CHANGELOG.md | external | none (default)}}\n' > "$RN/w/docs/WORKFLOW.md"; out="$(RNS --versi 0.3.0 2>/dev/null)"; ok "release-notes: placeholder belum diisi = tidak ada" "$?|$out" '0|'
rm "$RN/w/docs/WORKFLOW.md"; out="$(RNS --versi 0.3.0 2>/dev/null)"; ok "release-notes: tanpa WORKFLOW.md = tidak ada" "$?|$out" '0|'
printf -- '- Release notes: CHANGELOG.md\n' > "$RN/w/docs/WORKFLOW.md"
RNS --versi bukan-semver >/dev/null 2>&1; ok "release-notes: --versi bukan semver -> exit 64" "$?" 64

# 3n-2. release-notes.sh --tulis (idempoten, opt-in) dan --ekstrak (#30)
printf -- '- Release notes: CHANGELOG.md\n' > "$RN/w/docs/WORKFLOW.md"; rm -f "$RN/w/CHANGELOG.md"
RNS --versi 0.3.0 --tulis --tanggal 2026-11-02 >/dev/null 2>&1; rc=$?
ok "release-notes --tulis: berkas baru dibuat dengan header Keep a Changelog dan satu bagian [0.3.0]" "$rc|$(head -1 "$RN/w/CHANGELOG.md")|$(grep -c '^## \[' "$RN/w/CHANGELOG.md")|$(grep -c 'fitur satu (#11)' "$RN/w/CHANGELOG.md")" '0|# Changelog|1|1'
cp "$RN/w/CHANGELOG.md" "$RN/cl1"; RNS --versi 0.3.0 --tulis --tanggal 2026-11-02 >/dev/null 2>&1
ok "release-notes --tulis: dijalankan ulang -> berkas identik (idempoten)" "$(cmp -s "$RN/cl1" "$RN/w/CHANGELOG.md" && echo sama || echo beda)" sama
printf '# Changelog\n\nIntro.\n\n## [0.2.0] - 2026-10-01\n\n### Added\n\n- fitur lama (#10)\n' > "$RN/w/CHANGELOG.md"
RNS --versi 0.3.0 --tulis --tanggal 2026-11-02 >/dev/null 2>&1
ok "release-notes --tulis: bagian baru di atas bagian lama; bagian lama utuh; intro utuh" "$(grep -n '^## \[' "$RN/w/CHANGELOG.md" | cut -d: -f2 | tr '\n' ' ')|$(grep -c '^Intro\.$' "$RN/w/CHANGELOG.md")|$(grep -c 'fitur lama (#10)' "$RN/w/CHANGELOG.md")" '## [0.3.0] - 2026-11-02 ## [0.2.0] - 2026-10-01 |1|1'
printf '# Changelog\n\n## [0.3.0] - 2026-11-01\n\n### Added\n\n- basi\n\n## [0.2.0] - 2026-10-01\n\n### Added\n\n- fitur lama (#10)\n' > "$RN/w/CHANGELOG.md"
RNS --versi 0.3.0 --tulis --tanggal 2026-11-02 >/dev/null 2>&1
ok "release-notes --tulis: bagian versi yang sama diganti (tanpa 'basi'), satu bagian [0.3.0], [0.2.0] utuh" "$(grep -c 'basi' "$RN/w/CHANGELOG.md")|$(grep -c '^## \[0.3.0\]' "$RN/w/CHANGELOG.md")|$(grep -c 'fitur lama (#10)' "$RN/w/CHANGELOG.md")" '0|1|1'
cp "$RN/w/CHANGELOG.md" "$RN/cl2"; MI_FAIL=1 RNS --versi 0.3.0 --tulis >/dev/null 2>&1; rc=$?
ok "release-notes --tulis: REST gagal -> exit 2 dan berkas tidak berubah" "$rc|$(cmp -s "$RN/cl2" "$RN/w/CHANGELOG.md" && echo sama || echo beda)" '2|sama'
for v in 'none' 'external'; do rm -f "$RN/w/CHANGELOG.md"; printf -- "- Release notes: $v\n" > "$RN/w/docs/WORKFLOW.md"; RNS --versi 0.3.0 --tulis >/dev/null 2>&1; ok "release-notes --tulis: opsi '$v' -> exit 0, CHANGELOG.md tidak dibuat" "$?|$([ -e "$RN/w/CHANGELOG.md" ] && echo ada || echo tidak)" '0|tidak'; done
printf '# Changelog\n\n## [0.3.0] - 2026-11-02\n\n### Added\n\n- fitur satu (#11)\n\n## [0.2.0] - 2026-10-01\n\n### Added\n\n- fitur lama (#10)\n' > "$RN/w/CHANGELOG.md"
out="$(RNS --versi 0.2.0 --ekstrak)"; rc=$?; ok "release-notes --ekstrak: hanya bagian versi itu (opsi apa pun)" "$rc|$(grep -c 'fitur lama (#10)' <<<"$out")|$(grep -c 'fitur satu' <<<"$out")|$(head -1 <<<"$out")" '0|1|0|## [0.2.0] - 2026-10-01'
out="$(RNS --versi 9.9.9 --ekstrak 2>/dev/null)"; rc=$?; ok "release-notes --ekstrak: versi tak ada -> exit 1, stdout kosong" "$rc|$out" '1|'
rm -f "$RN/w/CHANGELOG.md"; printf -- '- Release notes: CHANGELOG.md\n' > "$RN/w/docs/WORKFLOW.md"

# 3n-3. gerbang: PR tanpa baris 'Release note:'; check-version.sh: peringatan bagian versi; release.yml memakai --ekstrak (#30)
GE2() { (cd "$tmp/cve/gw" && BASE=main BODY="${GBODY:-x}" GH_REPO=o/r PMB="$tmp/pmb" PATH="$tmp/cve/gbin:$tmp/cve/bin:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 main 2>&1); }
DRM=$'diff --git a/README.md b/README.md\n+x'
mkdir -p "$CF/main/docs"; printf -- '- Release notes: CHANGELOG.md\n' > "$CF/main/docs/WORKFLOW.md"
out="$(export DIFF="$DRM" GBODY="Closes #1"; GE2)"; rc=$?; ok "gerbang catatan: opsi CHANGELOG.md + badan tanpa baris -> PERINGATAN, exit 0" "$rc|$(grep -c "^PERINGATAN: PR tanpa baris 'Release note:'" <<<"$out")" '0|1'
out="$(export DIFF="$DRM" GBODY=$'Closes #1\r\nRelease note: Fixed - x\r'; GE2)"; ok "gerbang catatan: dengan baris (CRLF) -> tanpa peringatan" "$(grep -c "baris 'Release note:'" <<<"$out")" 0
out="$(export DIFF="$DRM" GBODY=$'Closes #1\n- Release note: -'; GE2)"; ok "gerbang catatan: penanda internal -> tanpa peringatan" "$(grep -c "baris 'Release note:'" <<<"$out")" 0
printf -- '- Release notes: none\n' > "$CF/main/docs/WORKFLOW.md"; out="$(export DIFF="$DRM" GBODY="Closes #1"; GE2)"; ok "gerbang catatan: opsi tidak ada -> tanpa peringatan" "$(grep -c "baris 'Release note:'" <<<"$out")" 0
rm -f "$CF/main/docs/WORKFLOW.md"; out="$(export DIFF="$DRM" GBODY="Closes #1"; GE2)"; ok "gerbang catatan: WORKFLOW 404 -> tanpa peringatan, exit 0" "$?|$(grep -c "baris 'Release note:'" <<<"$out")" '0|0'
printf -- '- Release notes: CHANGELOG.md\n' > "$CF/main/docs/WORKFLOW.md"; out="$(export DIFF="$DRM" GBODY="Closes #1" CF_ERR=1 CF_ERR_PATH=docs/WORKFLOW.md; GE2)"; ok "gerbang catatan: WORKFLOW galat 500 -> tidak memblokir, tanpa peringatan palsu" "$?|$(grep -c "baris 'Release note:'" <<<"$out")" '0|0'
rm -rf "$CF/main/docs"
CV="$tmp/cv"; mkdir -p "$CV/.claude-plugin" "$CV/scripts" "$CV/docs"; cp "$root/scripts/check-version.sh" "$root/scripts/workflow.sh" "$CV/scripts/"; cp -r "$root/scripts/lib" "$CV/scripts/"; echo '{"version":"0.3.0"}' > "$CV/.claude-plugin/plugin.json"
CVR() { (cd "$CV" && bash scripts/check-version.sh v0.3.0 2>&1); }
printf -- '- Release notes: CHANGELOG.md\n' > "$CV/docs/WORKFLOW.md"; out="$(CVR)"; rc=$?; ok "check-version: opsi CHANGELOG.md tanpa berkas -> ::warning:: dan exit 0" "$rc|$(grep -c '^::warning::' <<<"$out")" '0|1'
printf '# Changelog\n\n## [0.3.0] - 2026-11-02\n' > "$CV/CHANGELOG.md"; out="$(CVR)"; ok "check-version: bagian [0.3.0] ada -> tanpa peringatan" "$(grep -c '::warning::' <<<"$out")" 0
printf '# Changelog\n\n## [0.2.0] - 2026-10-01\n' > "$CV/CHANGELOG.md"; out="$(CVR)"; ok "check-version: bagian versi hilang -> ::warning::" "$(grep -c '^::warning::' <<<"$out")" 1
printf -- '- Release notes: none\n' > "$CV/docs/WORKFLOW.md"; out="$(CVR)"; ok "check-version: opsi tidak ada -> tanpa peringatan" "$(grep -c '::warning::' <<<"$out")" 0
for k in 'release-notes.sh' '--extract' '--notes-file' '--generate-notes'; do grep -qF -- "$k" .github/workflows/release.yml; ok "release.yml memuat '$k'" $? 0; done

# 3n-4. agen, templat, kickoff, README, dogfooding, laporan rilis (#30)
cd "$root" || exit 1
for k in 'Release note:' 'Behavior change:'; do grep -qF -- "$k" agents/senior-coder.md; ok "senior-coder memuat '$k'" $? 0; done
grep -q 'Release notes:' templates/WORKFLOW.md; ok "templat WORKFLOW memuat opsi Release notes" $? 0
grep -q 'Release notes' skills/kickoff/SKILL.md; ok "kickoff menanyakan Release notes" $? 0
[ -f templates/pull_request_template.md ] && grep -q '<!--' templates/pull_request_template.md && grep -q 'Release note: Added' templates/pull_request_template.md; ok "templat badan PR ada, contoh baris di dalam komentar HTML" $? 0
grep -q '^- Release notes: CHANGELOG.md' docs/WORKFLOW.md; ok "docs/WORKFLOW.md aicrew memakai Release notes: CHANGELOG.md (dogfooding)" $? 0
grep -q 'Release notes (opt-in)' README.md; ok "README: Release notes (opt-in) memuat kunci Inggris" $? 0
mkdir -p "$tmp/rrb"; cat > "$tmp/rrb/gh" <<'GHEOF'
#!/bin/sh
case "$*" in "issue list"*) echo '[{"number":1,"title":"a","state":"CLOSED","labels":[{"name":"di-integrasi"}]}]';; "pr list"*) echo '[{"number":5,"state":"MERGED","baseRefName":"integ","comments":[{"body":"**Bukti selesai** ok"}]}]';; *) echo '{}';; esac
GHEOF
chmod +x "$tmp/rrb/gh"
RR2() { (cd "$tmp/rr" && PATH="$tmp/rrb:$PATH" bash "$root/scripts/release-report.sh" --out "$tmp/rr.md" --test-cmd true "$@" >/dev/null 2>&1); }
printf '3. Cabang integrasi: integ.\n- Release notes: CHANGELOG.md\n' > "$tmp/rr/docs/WORKFLOW.md"
RR2 --versi 0.3.0; ok "release-report: opsi CHANGELOG.md + --versi -> bagian 'Catatan rilis (draf)'" "$(grep -c '^## Catatan rilis (draf)' "$tmp/rr.md")" 1
RR2; ok "release-report: tanpa --versi -> tanpa bagian draf" "$(grep -c '^## Catatan rilis (draf)' "$tmp/rr.md")" 0
echo "3. Cabang integrasi: integ." > "$tmp/rr/docs/WORKFLOW.md"; RR2 --versi 0.3.0; ok "release-report: tanpa opsi Catatan rilis -> tanpa bagian draf" "$(grep -c '^## Catatan rilis (draf)' "$tmp/rr.md")" 0
cd "$root" || exit 1

# 3n-5. perbaikan hasil review akhir #30
grep -q '^- Clean up after merge: no' docs/WORKFLOW.md; ok "docs/WORKFLOW.md aicrew: Clean up after merge: tidak (berkas baru tak mengaktifkan hapus otomatis)" $? 0
mkdir -p "$CF/main/docs"; printf -- '- Release notes: CHANGELOG.md\n' > "$CF/main/docs/WORKFLOW.md"
out="$(export DIFF="$DRM" GBODY=$'Closes #1\n<!--\nRelease note: Added - contoh templat\n-->'; GE2)"; ok "gerbang catatan: contoh di komentar HTML (templat tak diisi) tetap diperingatkan" "$(grep -c "baris 'Release note:'" <<<"$out")" 1
out="$(export DIFF="$DRM" GBODY=$'Closes #1\n```\nRelease note: Added - dalam blok kode\n```'; GE2)"; ok "gerbang catatan: contoh di blok kode tetap diperingatkan" "$(grep -c "baris 'Release note:'" <<<"$out")" 1
rm -rf "$CF/main/docs"
! grep -q -- '--argjson a "\$all"' scripts/release-notes.sh; ok "release-notes: daftar PR tidak dikirim sebagai argumen proses (batas 128 KB per argumen di Linux)" $? 0
printf '# Changelog\n\n## [0.2.0] - 2026-10-01\n\n### Added\n\n- fitur satu (#11)\n' > "$RN/w/CHANGELOG.md"
out="$(RNS --versi 0.3.0 --tanggal 2026-11-02 2>/dev/null)"; ok "release-notes: PR yang nomornya sudah ada di bagian lain CHANGELOG.md tidak muncul lagi (#11), PR lain tetap (#12)" "$(grep -c 'fitur satu' <<<"$out")|$(grep -c 'bug dua (#12)' <<<"$out")" '0|1'
printf '# Changelog\n\n## [0.3.0] - 2026-11-02\n\n### Added\n\n- fitur satu (#11)\n\n## [0.2.0] - 2026-10-01\n' > "$RN/w/CHANGELOG.md"
out="$(RNS --versi 0.3.0 --tanggal 2026-11-02 2>/dev/null)"; ok "release-notes: nomor di bagian versi yang sedang disusun tidak dihitung 'sudah ada' (jalan ulang tetap memuat #11)" "$(grep -c 'fitur satu (#11)' <<<"$out")" 1
rm -f "$RN/w/CHANGELOG.md"

# 3o. 0.11.1: kunci catatan rilis berbahasa Inggris (tanpa alias Indonesia) dan aturan bahasa artefak diperluas
mkdir -p "$CF/main/docs"; printf -- '- Release notes: CHANGELOG.md\n' > "$CF/main/docs/WORKFLOW.md"
out="$(export DIFF="$DRM" GBODY=$'Closes #1\nCatatan rilis: Fixed - x'; GE2)"; ok "gerbang catatan: kunci Indonesia tidak lagi dikenali (tanpa alias) -> PERINGATAN" "$(grep -c "baris 'Release note:'" <<<"$out")" 1
rm -rf "$CF/main/docs"
for f in agents/senior-coder.md agents/devops.md agents/ui-ux.md templates/codex-prompt.md; do grep -q 'database and table names' "$f" && grep -q 'config key names' "$f"; ok "aturan bahasa artefak di $f mencakup database, cabang, perintah, flag, kunci konfigurasi" $? 0; done
grep -q 'branch/database names' templates/WORKFLOW.md; ok "templat WORKFLOW: Bahasa artefak menyebut nama cabang/database" $? 0

# 3p. autopilot: watchdog idle dan status (#48, #17) — harness mandiri (gh, claude, sleep palsu)
AP3="$tmp/ap3"; mkdir -p "$AP3/bin" "$AP3/w" "$AP3/fx" "$AP3/tr"; git init -q "$AP3/w"; export AP3FX="$AP3/fx"; mkfifo "$AP3/fx/fifo"
cat > "$AP3/bin/gh" <<'GHEOF'
#!/usr/bin/env bash
echo "$*" >> "$AP3FX/calls"
[ -f "$AP3FX/ghfail" ] && exit 1
case "$*" in "api repos/"*"/check-runs"*) cat "$AP3FX/checks.json" 2>/dev/null || exit 1; exit 0 ;; esac   # CI check-runs fake (#80)
if [ -s "$AP3FX/ghfailn" ]; then k=$(cat "$AP3FX/ghfailn"); if [ "$k" -gt 0 ]; then echo $((k-1)) > "$AP3FX/ghfailn"; exit 1; fi; fi   # gagal k kali lalu pulih
c="$1 $2"; q=""; head=""; st=""; prev=""
for a in "$@"; do [ "$prev" = -q ] && q="$a"; [ "$prev" = --head ] && head="$a"; [ "$prev" = --state ] && st="$a"; prev="$a"; done
if [ "$c" = "pr list" ]; then data="$(cat "$AP3FX/pr.json" 2>/dev/null || echo '[]')"
  [ -n "$head" ] && data="$(jq --arg h "$head" '[.[]|select(.head==$h)]' <<<"$data")"
else data="$(cat "$AP3FX/issues.json")"; [ "$st" = open ] && data="$(jq '[.[]|select(.state=="OPEN")]' <<<"$data")"; fi
if [ -n "$q" ]; then jq -r "$q" <<<"$data"; else echo "$data"; fi
GHEOF
cat > "$AP3/bin/sleep" <<'SLEOF'
#!/usr/bin/env bash
[ -f .aicrew/autopilot.json ] && cat .aicrew/autopilot.json >> "$AP3FX/sleeps"; echo >> "$AP3FX/sleeps"; exec /bin/sleep "$@"
SLEOF
cat > "$AP3/bin/claude" <<'CLEOF'
#!/usr/bin/env bash
n=$(( $(cat "$AP3FX/n" 2>/dev/null || echo 0) + 1 )); echo $n > "$AP3FX/n"
closeall() { jq 'map(.state="CLOSED")' "$AP3FX/issues.json" > "$AP3FX/i2" && mv "$AP3FX/i2" "$AP3FX/issues.json"; }
case "$(sed -n "${n}p" "$AP3FX/script")" in
  close) closeall; echo ok ;;
  peek) cp .aicrew/autopilot.json "$AP3FX/peek.json"; head -1 .aicrew/autopilot.status > "$AP3FX/peek.status"; closeall; echo ok ;;
  limit) echo "Claude usage limit reached. Your limit will reset at 5pm."; exit 1 ;;
  noop) echo noop ;;
  mergepr) now="$(date -u +%Y-%m-%dT%H:%M:%SZ)"; echo "[{\"number\":5,\"state\":\"MERGED\",\"isDraft\":false,\"mergedAt\":\"2020-01-01T00:00:00Z\",\"headRefOid\":\"1111111aaaa\"},{\"number\":7,\"state\":\"MERGED\",\"isDraft\":false,\"mergedAt\":\"${now%Z}.123Z\",\"headRefOid\":\"2222222bbbb\"},{\"number\":8,\"state\":\"OPEN\",\"isDraft\":false,\"mergedAt\":null,\"headRefOid\":\"abcdef1234567\"}]" > "$AP3FX/pr.json"; echo ok ;;
  slowclose) /bin/sleep 2; closeall; echo ok ;;
  breakgh) touch "$AP3FX/ghfail"; echo noop ;;
  idle) echo "menunggu owner"; exec /bin/sleep 20 ;;
  active) trap 'exit 130' INT; i=0; while [ "$i" -lt 6 ]; do touch "$AICREW_TRANSCRIPT_DIR/t.jsonl"; /bin/sleep 1; i=$((i+1)); done; closeall; echo ok ;;
  child) /bin/sleep 5 & wait; closeall; echo ok ;;
  quiet) exec 3<>"$AP3FX/fifo"; read -t 4 -u 3 _; closeall; echo ok ;;
  idlelimit) echo "Claude usage limit reached. Your limit will reset at 5pm."; exec /bin/sleep 20 ;;
  ignore) trap '' INT; i=0; while [ "$i" -lt 20 ]; do /bin/sleep 1; i=$((i+1)); done ;;
  *) echo noop ;;
esac
CLEOF
chmod +x "$AP3/bin/gh" "$AP3/bin/sleep" "$AP3/bin/claude"
AP3OPEN='[{"number":1,"state":"OPEN","labels":[{"name":"role:qa"}]}]'
# SIGINT: suite sering dijalankan sebagai pekerjaan latar (SIGINT diabaikan, aturan POSIX); perl mengembalikannya ke bawaan agar tes watchdog menguji SIGINT sungguhan
# ap3 <issues-json> <skrip-per-putaran> [argumen autopilot...]; env tambahan lewat variabel AP3ENV (string "K=V ...")
ap3() { printf '%s\n' "$2" > "$AP3FX/script"; [ -n "${AP3KEEP:-}" ] || rm -f "$AP3FX/n"; rm -f "$AP3FX/sleeps" "$AP3FX/peek.json" "$AP3FX/peek.status" "$AP3FX/calls" "$AP3FX/pr.json"; [ -z "${AP3PR:-}" ] || echo "$AP3PR" > "$AP3FX/pr.json"; echo "$1" > "$AP3FX/issues.json"; [ -n "${AP3KEEP:-}" ] || rm -rf "$AP3/w/.aicrew"
  (cd "$AP3/w" && env PATH="$AP3/bin:$PATH" AP3FX="$AP3FX" AICREW_CAFF="${AP3CAFF-1}" AICREW_ERR_SLEEP=0 AICREW_CLAUDE=claude AICREW_TRANSCRIPT_DIR="$AP3/tr" $AP3ENV perl -e '$SIG{INT}="DEFAULT"; exec @ARGV' bash "$root/scripts/autopilot.sh" --sleep 0 "${@:3}" >"$AP3/out" 2>&1); }
ap3 "$AP3OPEN" close --idle-limit 5 --round-timeout 9; ok "autopilot: --idle-limit dan --round-timeout diterima (bukan exit 64)" $? 0
AP3ENV="AICREW_IDLE_LIMIT=7 AICREW_ROUND_TIMEOUT=11" ap3 "$AP3OPEN" close; ok "autopilot: AICREW_IDLE_LIMIT/AICREW_ROUND_TIMEOUT dibaca dari lingkungan" $? 0
ap3 "$AP3OPEN" peek; rc=$?
ok "autopilot status: saat putaran, autopilot.json valid dengan fase putaran, nomor putaran, dan detak angka" "$rc|$(jq -r '.fase' "$AP3FX/peek.json")|$(jq -r '.putaran' "$AP3FX/peek.json")|$(jq -r '.detak|type' "$AP3FX/peek.json")" '0|putaran|1|number'
ok "autopilot status: baris pertama autopilot.status tidak berubah (putaran 1: ...)" "$(grep -c '^putaran 1: 1 issue terbuka' "$AP3FX/peek.status")" 1
ok "autopilot status: akhir sukses -> fase selesai" "$(jq -r .fase "$AP3/w/.aicrew/autopilot.json")" selesai
ap3 '[{"number":1,"state":"OPEN","labels":[{"name":"needs-principal"}]}]' close; rc=$?
ok "autopilot status: hanya needs-principal -> exit 3 dan fase menunggu-owner" "$rc|$(jq -r .fase "$AP3/w/.aicrew/autopilot.json")" '3|menunggu-owner'
ok "autopilot: menunggu owner -> ringkasan tindakan owner ditulis dan path-nya ada di log (#57)" "$(grep -c 'needs-principal' "$AP3/w/.aicrew/owner-actions.md" 2>/dev/null)|$(grep -c 'tindakan owner: .*owner-actions.md' "$AP3/w/.aicrew/autopilot.log")" '1|1'
ap3 "$AP3OPEN" $'limit\nclose'; rc=$?
ok "autopilot status: tidur karena limit -> fase tidur-limit tercatat saat tidur" "$rc|$(grep -c '"fase":"tidur-limit"' "$AP3FX/sleeps")" '0|1'
# 3c-4. autopilot.log: ringkasan per putaran (#63): durasi, rc, PR digabung dalam putaran, PR terbuka dengan sha, total
ap3 "$AP3OPEN" $'mergepr\nclose' --max-total 50; rc=$?
sm="$(grep '^[0-9-]* [0-9:]* putaran 1: ringkasan:' "$AP3/w/.aicrew/autopilot.log")"
ok "autopilot log: satu baris ringkasan putaran 1 dengan durasi, rc, dan total" "$rc|$(grep -c 'putaran 1: ringkasan: durasi [0-9]*s; rc=0; .*total 0/50' <<<"$sm")" '0|1'
ok "autopilot log: PR digabung dalam putaran dicatat, PR lama tidak" "$(grep -c 'PR digabung: #7;' <<<"$sm")|$(grep -c '#5' <<<"$sm")" '1|0'
ok "autopilot log: PR terbuka dicatat dengan sha7" "$(grep -c 'PR terbuka: #8@abcdef1;' <<<"$sm")" 1
ok "autopilot log: ringkasan tidak menimpa autopilot.status" "$(grep -c 'ringkasan' "$AP3/w/.aicrew/autopilot.status" 2>/dev/null)" 0
ap3 "$AP3OPEN" $'noop\nclose'; sm="$(grep 'putaran 1: ringkasan:' "$AP3/w/.aicrew/autopilot.log")"
ok "autopilot log: tanpa PR -> PR digabung: - dan PR terbuka: -, tanpa batas total" "$(grep -c 'PR digabung: -; PR terbuka: -; total 0$' <<<"$sm")" 1
# 3c-6. skill orchestrate: aksi resume berbahasa Inggris, nama lama sebagai alias usang (#66)
for k in 'finish-merge' 'continue-pr' 'check-branch' 'requeue'; do grep -qF -- "- \`$k\`" "$root/skills/orchestrate/SKILL.md"; ok "orchestrate (#66): aksi resume $k" $? 0; done
for k in 'selesaikan-merge' 'lanjut-pr' 'periksa-cabang' 'antre-ulang'; do grep -qF -- "$k" "$root/skills/orchestrate/SKILL.md"; ok "orchestrate (#66): alias usang $k disebut" $? 0; done
grep -qF 'column 4' "$root/skills/orchestrate/SKILL.md"; ok "orchestrate (#66): kolom 4 alias disebut" $? 0

# 3c-7. tes penjaga bahasa (#66): permukaan teknis skrip tanpa token Indonesia di luar alias usang bertanda
# Teknis = kunci JSON yang ditulis, nilai fase, nama aksi, nama berkas status. Prosa pesan dan komentar tidak dipindai (itu #64). Baris alias diberi penanda 'alias-usang'.
IDN_TECH='(^|[^a-z_])(fase|detak|idle_sejak_detik)[:"]|selesaikan-merge|lanjut-pr|periksa-cabang|periksa-rilis|antre-ulang|menunggu-owner|tidur-limit|idle-diinterupsi|set_phase +(putaran|selesai)'
idn_tech() { grep -nE "$IDN_TECH" "$1" | grep -vE '#[[:space:]]*alias-usang[[:space:]]*$' | grep -vE '^[0-9]+:[[:space:]]*#'; }
phase_unknown() { grep -oE 'set_phase +[A-Za-z_-]+' "$1" | awk '{print $2}' | grep -vxE 'running|idle-interrupted|waiting-owner|sleeping-limit|done|stuck|gh-down'; }
hits=0; for f in "$root"/scripts/*.sh "$root"/scripts/lib/*.sh; do n="$(idn_tech "$f" | grep -c .)"; [ "$n" = 0 ] || { echo "  token Indonesia teknis di $f:"; idn_tech "$f" | head -3; }; hits=$((hits+n)); done
ok "bahasa teknis: scripts/ tanpa kunci/aksi/nilai berbahasa Indonesia di luar alias usang bertanda" "$hits" 0
printf "jq -nc '{phase:1,fase:2}'\n" > "$tmp/idn1.sh"; ok "penjaga bahasa: mendeteksi kunci lama tanpa penanda" "$(idn_tech "$tmp/idn1.sh" | grep -c .)" 1
printf "jq -nc '{phase:1,fase:2}'   # alias-usang\n" > "$tmp/idn2.sh"; ok "penjaga bahasa: baris bertanda alias-usang lolos" "$(idn_tech "$tmp/idn2.sh" | grep -c .)" 0
printf '# komentar menyebut menunggu-owner\n' > "$tmp/idn3.sh"; ok "penjaga bahasa: komentar tidak dipindai" "$(idn_tech "$tmp/idn3.sh" | grep -c .)" 0
printf 'act 1 x y antre-ulang\n' > "$tmp/idn4.sh"; ok "penjaga bahasa: nama aksi lama tanpa penanda terdeteksi" "$(idn_tech "$tmp/idn4.sh" | grep -c .)" 1
printf "echo 'x # alias-usang'; echo fase:1\n" > "$tmp/idn5.sh"; ok "penjaga bahasa: penanda di tengah string tidak menyembunyikan baris" "$(idn_tech "$tmp/idn5.sh" | grep -c .)" 1
printf 'set_phase tidur "$i"\nset_phase running 1\n' > "$tmp/idn6.sh"; ok "penjaga bahasa: argumen set_phase di luar daftar fase Inggris terdeteksi" "$(phase_unknown "$tmp/idn6.sh" | grep -c .)" 1
ok "penjaga bahasa: semua argumen set_phase di autopilot.sh ada di daftar fase Inggris" "$(phase_unknown "$root/scripts/autopilot.sh" | grep -c .)" 0

# 3c-5. autopilot.json: kunci Inggris + kunci lama bernilai setara, current dan last_completed (#66)
AJ() { jq -r "$1" "$AP3/w/.aicrew/autopilot.json"; }
ap3 "$AP3OPEN" peek
ok "autopilot.json: saat putaran, kunci baru phase/round/idle_seconds/heartbeat" "$(jq -r '[.phase,.round,(.idle_seconds|type),(.heartbeat|type)]|join(",")' "$AP3FX/peek.json")" 'running,1,number,number'
ok "autopilot.json: kunci lama tetap ada dan setara (fase=putaran, putaran=1)" "$(jq -r '[.fase,.putaran,(.idle_sejak_detik|type),(.detak|type)]|join(",")' "$AP3FX/peek.json")" 'putaran,1,number,number'
ok "autopilot.json: akhir sukses -> phase done dan fase selesai, current kosong, last_completed null" "$(AJ '[.phase,.fase,(.current|length),(.last_completed|tostring)]|join(",")')" 'done,selesai,0,null'
ap3 '[{"number":1,"state":"OPEN","labels":[{"name":"role:qa"},{"name":"in-progress"},{"name":"role:backend"}]},{"number":2,"state":"OPEN","labels":[{"name":"in-progress"}]},{"number":3,"state":"OPEN","labels":[{"name":"ready"}]}]' peek
ok "autopilot.json: current memuat issue in-progress dengan role pertama abjad atau null" "$(jq -c '.current' "$AP3FX/peek.json")" '[{"issue":1,"role":"role:backend"},{"issue":2,"role":null}]'
ap3 '[{"number":1,"state":"OPEN","labels":[{"name":"needs-principal"}]}]' close
ok "autopilot.json: menunggu owner -> phase waiting-owner dan fase menunggu-owner" "$(AJ '[.phase,.fase]|join(",")')" 'waiting-owner,menunggu-owner'
ap3 "$AP3OPEN" $'limit\nclose'
ok "autopilot.json: tidur limit tercatat sebagai phase sleeping-limit (fase tidur-limit)" "$(grep -c '"phase":"sleeping-limit".*"fase":"tidur-limit"' "$AP3FX/sleeps")" 1
ap3 "$AP3OPEN" $'mergepr\nclose'
ok "autopilot.json: last_completed memuat PR yang digabung dan bertahan sampai selesai" "$(AJ '[.last_completed.pr,(.last_completed.merged_at|type),.phase]|join(",")')" '7,string,done'
ok "autopilot.log: baris terakhir selesai dicatat" "$(grep -c 'putaran 1: terakhir selesai: #7' "$AP3/w/.aicrew/autopilot.log")" 1
for k in '`current`' '`last_completed`' '`idle_seconds`' 'idle-interrupted' 'sleeping-limit' '`idle_sejak_detik`'; do grep -qF -- "$k" "$root/README.md"; ok "README Stability (#66): autopilot.json menyebut $k" $? 0; done
ap3 '[{"number":1,"state":"OPEN","labels":[{"name":"in-progress"},{"name":"role:qa"}]}]' peek
ok "autopilot.log: baris sedang dikerjakan dicatat dan autopilot.status tetap baris putaran" "$(grep -c 'putaran 1: sedang dikerjakan: #1(role:qa)' "$AP3/w/.aicrew/autopilot.log")|$(grep -c '^putaran 1: 1 issue terbuka' "$AP3FX/peek.status")" '1|1'
mkdir -p "$AP3/w/.aicrew"; printf '{"pr":1}\n{"pr":2}\n' > "$AP3/w/.aicrew/last-completed.json"
rm -f "$AP3FX/n"; AP3KEEP=1 ap3 "$AP3OPEN" peek
ok "autopilot.json: last-completed.json korup (dua dokumen) -> last_completed null, berkas status tetap ditulis" "$(jq -c '[.phase,.last_completed]' "$AP3FX/peek.json" 2>/dev/null)" '["running",null]'
printf '"x"' > "$AP3/w/.aicrew/last-completed.json"; rm -f "$AP3FX/n"; AP3KEEP=1 ap3 "$AP3OPEN" peek
ok "autopilot.json: last-completed.json berbentuk salah (string) -> last_completed null" "$(jq -c '.last_completed' "$AP3FX/peek.json" 2>/dev/null)" null
ap3 '[{"number":1,"state":"OPEN","labels":[{"name":null},{"name":"in-progress"},{"name":"role:qa"}]}]' peek
ok "autopilot.json: label tanpa nama tidak mengosongkan current" "$(jq -c '.current' "$AP3FX/peek.json" 2>/dev/null)" '[{"issue":1,"role":"role:qa"}]'
ap3 "$AP3OPEN" $'mergepr\nclose'; ok "autopilot: last-completed.json ditulis atomik (tanpa sisa .tmp)" "$(ls "$AP3/w/.aicrew" | grep -c 'last-completed.json.tmp')" 0


AP3ENV="AICREW_IDLE_LIMIT=100 AICREW_IDLE_POLL=30" ap3 "$AP3OPEN" slowclose   # claude hidup 2 dtk: pemantau sedang di dalam sleep 30 saat dihentikan (stub instan membuat tes ini tak bermakna, #73)
ok "autopilot: pemantau yang dihentikan tidak mencetak 'Terminated' (#63)" "$(grep -c 'Terminated' "$AP3/out")" 0

# 3p-4. buntu berulang (#56): sidik jari buntu disimpan; start ulang dengan keadaan sama tidak menjalankan putaran (exit 5)
ap3 "$AP3OPEN" $'noop\nnoop\nnoop\nnoop' --stuck 3; rc=$?
ok "buntu: tiga putaran sama -> exit 2, penanda .aicrew/stuck = sidik jari terakhir" "$rc|$(cat "$AP3FX/n")|$([ "$(cat "$AP3/w/.aicrew/stuck" 2>/dev/null)" = "$(cat "$AP3/w/.aicrew/last-round-fp")" ] && echo sama || echo beda)" '2|3|sama'
AP3KEEP=1 ap3 "$AP3OPEN" $'noop\nnoop\nnoop\nnoop' --stuck 3; rc=$?
ok "buntu: start ulang dengan keadaan sama -> exit 5 tanpa memanggil claude (tetap 3 panggilan)" "$rc|$(cat "$AP3FX/n")|$(cat "$AP3/w/.aicrew/autopilot.log" | grep -c 'masih buntu')" '5|3|1'
ok "buntu: fase autopilot.json = stuck" "$(jq -r .fase "$AP3/w/.aicrew/autopilot.json")" stuck
AP3KEEP=1 ap3 "$AP3OPEN" $'noop\nnoop\nnoop\nnoop' --stuck 3 --retry-stuck; rc=$?
ok "buntu: --retry-stuck menghapus penanda dan menjalankan putaran lagi (exit 2 lagi)" "$rc|$([ "$(cat "$AP3FX/n")" -gt 3 ] && echo jalan || echo diam)" '2|jalan'
AP3KEEP=1 ap3 '[{"number":1,"state":"OPEN","labels":[{"name":"role:qa"}]},{"number":2,"state":"OPEN","labels":[{"name":"role:qa"}]}]' $'noop\nnoop\nnoop\nnoop' --stuck 3; rc=$?
ok "buntu: keadaan berubah (issue baru) -> penanda diabaikan, putaran jalan" "$([ "$rc" != 5 ] && echo jalan || echo diam)" jalan

# 3p-4b. fingerprint kosong karena gh gagal bukan 'keadaan': penanda buntu tidak dihapus/ditulis (#73)
ap3 "$AP3OPEN" $'noop\nnoop\nnoop\nnoop' --stuck 3 >/dev/null; stk="$(cat "$AP3/w/.aicrew/stuck")"
touch "$AP3FX/ghfail"; AP3KEEP=1 ap3 "$AP3OPEN" $'noop' --stuck 3 >/dev/null; rm -f "$AP3FX/ghfail"
ok "autopilot: gh gagal saat start -> penanda buntu tidak dihapus" "$(cat "$AP3/w/.aicrew/stuck" 2>/dev/null)" "$stk"
ap3 "$AP3OPEN" $'breakgh\nnoop' --stuck 1 >/dev/null; rm -f "$AP3FX/ghfail"
ok "autopilot: gh gagal di akhir putaran -> last-round-fp bukan hash keluaran kosong dan stuck tidak ditulis" "$([ "$(cat "$AP3/w/.aicrew/last-round-fp" 2>/dev/null)" = da39a3ee5e6b4b0d3255bfef95601890afd80709 ] && echo hash-kosong || echo ok)|$([ -e "$AP3/w/.aicrew/stuck" ] && echo ada || echo tidak)" 'ok|tidak'

# 3p-4c. gh mati bukan 'keadaan' (#75): tidak memutuskan selesai/menunggu dari data kosong; jeda; berhenti terbatas
touch "$AP3FX/ghfail"; ap3 "$AP3OPEN" noop; rc=$?; rm -f "$AP3FX/ghfail"
ok "gh mati terus: exit 6 (bukan exit 3 palsu), tanpa putaran claude, tanpa catatan needs-principal" "$rc|$(cat "$AP3FX/n" 2>/dev/null || echo 0)|$([ -e "$AP3/w/.aicrew/principal-note" ] && echo ada || echo tidak)|$(grep -c 'gh tidak terbaca (percobaan' "$AP3/w/.aicrew/autopilot.log")" '6|0|tidak|5'
echo 3 > "$AP3FX/ghfailn"; ap3 "$AP3OPEN" close; rc=$?; rm -f "$AP3FX/ghfailn"
ok "gh pulih setelah gagal sebentar: putaran jalan dan selesai (exit 0, claude 1 kali)" "$rc|$(cat "$AP3FX/n" 2>/dev/null || echo 0)|$([ "$(grep -c 'gh tidak terbaca' "$AP3/w/.aicrew/autopilot.log")" -ge 1 ] && echo dicatat || echo tidak)" '0|1|dicatat'
ap3 "$AP3OPEN" $'breakgh\nnoop\nnoop' --stuck 5; rc=$?; rm -f "$AP3FX/ghfail"
ok "gh mati di akhir putaran: dicatat, tidak ada putaran claude lagi (exit 6, claude 1 kali)" "$rc|$(cat "$AP3FX/n")|$(grep -c 'sidik jari tak terbaca' "$AP3/w/.aicrew/autopilot.log")" '6|1|1'

# 3p-5. sinkron kartu kanban dari autopilot (#69): sekali per iterasi bila papan aktif; tidak fatal; dapat dimatikan
mkdir -p "$AP3/w/docs"; BSH="$AP3FX/fakeboard.sh"
printf '%s\n' '#!/usr/bin/env bash' 'echo "$*" >> "$AP3FX/board-calls"' '[ "${3:-}" != --sync-cards ] || echo "board: 0 kartu diubah, 0 dilewati, graphql sisa 9"' '[ -z "${FAKEBOARD_FAIL:-}" ] || exit 1' > "$BSH"
printf -- '- Kanban board: GitHub Project o/3, status bawaan\n' > "$AP3/w/docs/WORKFLOW.md"
rm -f "$AP3FX/board-calls"; AP3ENV="AICREW_BOARD_SH=$BSH" ap3 "$AP3OPEN" close; rc=$?
ok "autopilot kanban: papan aktif -> --sync dan --sync-cards sekali per iterasi (2 iterasi)" "$rc|$(grep -c ' --sync$' "$AP3FX/board-calls")|$(grep -c ' --sync-cards$' "$AP3FX/board-calls")" '0|2|2'
ok "autopilot kanban: argumen owner dan nomor dari WORKFLOW" "$(head -1 "$AP3FX/board-calls")" 'o 3 --sync'
ok "autopilot kanban: satu baris log 'board:' per sinkron, status tak tertimpa" "$(grep -c 'board: 0 kartu diubah' "$AP3/w/.aicrew/autopilot.log")|$(grep -c '^board' "$AP3/w/.aicrew/autopilot.status")" '2|0'
rm -f "$AP3FX/board-calls"; AP3ENV="AICREW_BOARD_SH=$BSH AICREW_BOARD_SYNC=0" ap3 "$AP3OPEN" close
ok "autopilot kanban: AICREW_BOARD_SYNC=0 -> tidak memanggil board.sh" "$(cat "$AP3FX/board-calls" 2>/dev/null | wc -l | tr -d ' ')" 0
rm -f "$AP3FX/board-calls"; AP3ENV="AICREW_BOARD_SH=$BSH FAKEBOARD_FAIL=1" ap3 "$AP3OPEN" close; rc=$?
ok "autopilot kanban: board.sh gagal -> tidak fatal (exit 0), putaran tetap jalan" "$rc|$(cat "$AP3FX/n")" '0|1'
printf -- '- Kanban board: none\n' > "$AP3/w/docs/WORKFLOW.md"; rm -f "$AP3FX/board-calls"; AP3ENV="AICREW_BOARD_SH=$BSH" ap3 "$AP3OPEN" close
ok "autopilot kanban: Kanban board none -> tidak memanggil board.sh" "$(cat "$AP3FX/board-calls" 2>/dev/null | wc -l | tr -d ' ')" 0
rm -rf "$AP3/w/docs"

# 3p-2. watchdog idle: SIGINT, penanda, normalisasi rc, trap Ctrl-C (#48)
APLOG() { cat "$AP3/w/.aicrew/autopilot.log" 2>/dev/null; }
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1" ap3 "$AP3OPEN" $'idle\nclose'; rc=$?
ok "watchdog: sesi idle melewati batas diinterupsi, putaran berikut dimulai dan selesai (exit 0, claude 2 kali, log 'diinterupsi')" "$rc|$(cat "$AP3FX/n")|$(APLOG | grep -c 'idle.*diinterupsi (SIGINT)')" '0|2|1'
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1" ap3 "$AP3OPEN" $'active'; rc=$?
ok "watchdog: transkrip terus berubah -> tidak diinterupsi (claude 1 kali, tanpa 'diinterupsi')" "$rc|$(cat "$AP3FX/n")|$(APLOG | grep -c 'diinterupsi')" '0|1|0'
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1" ap3 "$AP3OPEN" $'child'; rc=$?
ok "watchdog: sesi punya anak proses non-pembantu -> tidak diinterupsi" "$rc|$(cat "$AP3FX/n")|$(APLOG | grep -c 'diinterupsi')" '0|1|0'
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1 AICREW_IDLE_IGNORE=sleep" ap3 "$AP3OPEN" $'child\nclose'; rc=$?
ok "watchdog: anak proses yang namanya cocok AICREW_IDLE_IGNORE tidak dihitung sibuk -> diinterupsi" "$rc|$(APLOG | grep -c 'diinterupsi')" '0|1'
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1" ap3 "$AP3OPEN" $'quiet\nclose'; rc=$?
ok "watchdog: sesi diam tanpa anak proses 4 detik, batas 2 -> diinterupsi" "$rc|$(APLOG | grep -c 'diinterupsi')" '0|1'
AP3ENV="AICREW_IDLE_LIMIT=0 AICREW_IDLE_POLL=1" ap3 "$AP3OPEN" $'quiet'; rc=$?
ok "watchdog: --idle-limit 0 (env 0) mematikan watchdog" "$rc|$(APLOG | grep -c 'diinterupsi')" '0|0'
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1 AICREW_TRANSCRIPT_DIR=$AP3/tidak-ada" ap3 "$AP3OPEN" $'quiet'; rc=$?
ok "watchdog: direktori transkrip tak ada -> tidak ada tindakan, satu baris log" "$rc|$(APLOG | grep -c 'diinterupsi')|$(APLOG | grep -c 'direktori transkrip tidak ditemukan')" '0|0|1'
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1" ap3 "$AP3OPEN" $'idle\nidle\nidle\nidle'; rc=$?
ok "watchdog: tiga putaran idle tanpa perubahan -> exit 2 (--stuck), bukan exit 1; tanpa catatan gagal" "$rc|$(cat "$AP3FX/n")|$(APLOG | grep -c 'gagal rc')" '2|3|0'
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1" ap3 "$AP3OPEN" $'idlelimit\nclose'; rc=$?
ok "watchdog: keluaran sesi yang diinterupsi memuat teks limit -> bukan limit (tanpa 'kena limit', putaran berikut jalan)" "$rc|$(cat "$AP3FX/n")|$(APLOG "$AP3/out" | grep -c 'kena limit')|$(grep -c 'kena limit' "$AP3/out")" '0|2|0|0'
# Ctrl-C pemilik: SIGINT ke autopilot dan sesi (seperti Ctrl-C di terminal) -> autopilot keluar 130, tanpa yatim
printf 'idle\n' > "$AP3FX/script"; rm -f "$AP3FX/n"; echo "$AP3OPEN" > "$AP3FX/issues.json"; rm -rf "$AP3/w/.aicrew"
(cd "$AP3/w" && exec env PATH="$AP3/bin:$PATH" AP3FX="$AP3FX" AICREW_CAFF=1 AICREW_CLAUDE=claude AICREW_TRANSCRIPT_DIR="$AP3/tr" AICREW_IDLE_LIMIT=100 AICREW_IDLE_POLL=1 perl -e '$SIG{INT}="DEFAULT"; exec @ARGV' bash "$root/scripts/autopilot.sh" --sleep 0 --stuck 77 >"$AP3/out" 2>&1) &
apid=$!; /bin/sleep 3; cpid="$(pgrep -P "$apid" | head -1)"
kill -INT "$cpid" "$apid" 2>/dev/null; wait "$apid" 2>/dev/null; rc=$?
ok "watchdog: Ctrl-C pemilik (tanpa penanda) -> autopilot keluar 130" "$rc" 130
/bin/sleep 1
ok "watchdog: tidak ada proses autopilot/pemantau yatim setelah Ctrl-C" "$(pgrep -f 'autopilot[.]sh --sleep 0 --stuck 77' | wc -l | tr -d ' ')" 0

# 3p-3. eskalasi SIGTERM, --round-timeout, jalur caffeinate (#48)
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1" ap3 "$AP3OPEN" $'idle\nclose'
ok "watchdog: sesi yang mati oleh SIGINT tidak dikirimi SIGTERM" "$(APLOG | grep -c 'SIGTERM')" 0
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1 AICREW_IDLE_GRACE=1 AICREW_TERM_GRACE=2 AICREW_IDLE_IGNORE=sleep" ap3 "$AP3OPEN" $'ignore\nclose'; rc=$?
ok "watchdog: sesi yang mengabaikan SIGINT -> dicatat masih hidup lalu SIGTERM; putaran berikut jalan (exit 0, claude 2 kali)" "$rc|$(cat "$AP3FX/n")|$(APLOG | grep -c 'masih hidup')|$(APLOG | grep -c 'SIGTERM')" '0|2|1|1'
ok "watchdog: tidak pernah SIGKILL" "$(APLOG | grep -ci 'SIGKILL')" 0
AP3ENV="AICREW_IDLE_LIMIT=100 AICREW_IDLE_POLL=1" ap3 "$AP3OPEN" $'active\nclose' --round-timeout 2; rc=$?
ok "round-timeout: sesi aktif diinterupsi setelah batas waktu putaran (log 'batas waktu putaran', claude 2 kali)" "$rc|$(cat "$AP3FX/n")|$(APLOG | grep -c 'batas waktu putaran')" '0|2|1'
AP3ENV="AICREW_IDLE_LIMIT=100 AICREW_IDLE_POLL=1" ap3 "$AP3OPEN" $'active' --round-timeout 0; rc=$?
ok "round-timeout 0 = mati: sesi aktif tidak diinterupsi" "$rc|$(APLOG | grep -c 'diinterupsi')" '0|0'
if command -v caffeinate >/dev/null 2>&1; then
  AP3CAFF= AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1" ap3 "$AP3OPEN" $'idle\nclose'; rc=$?
  ok "watchdog: jalur caffeinate (tanpa AICREW_CAFF) -> sesi idle diinterupsi dan putaran berikut jalan" "$rc|$(cat "$AP3FX/n")|$(APLOG | grep -c 'diinterupsi (SIGINT)')" '0|2|1'
else ok "watchdog: caffeinate tak tersedia (Linux); jalur dilewati" 0 0; fi

# 3p-4. #17: blocked-by dihitung 'menunggu owner' (waiting_on_owner); kode keluar lama tak berubah
bj() { jq -nc --argjson n "$1" --arg l "$2" --arg b "$3" '{number:$n,state:"OPEN",labels:($l|split(",")|map(select(.!="")|{name:.})),body:$b}'; }
bl() { printf '## Summary\nx\n\n## Blocked by\n%s\n\n## Other\ny\n' "$1"; }
WO="--wait 1 --wait-max 2"
ap3 "$(jq -sc . <(bj 1 role:qa "$(bl '- #2')") <(bj 2 needs-principal ''))" $'noop' $WO; rc=$?
ok "blocked-by: A diblokir B (needs-principal) -> menunggu owner: exit 3, claude hanya 1 putaran" "$rc|$(cat "$AP3FX/n")" '3|1'
ap3 "$(jq -sc . <(bj 1 role:qa "$(bl '- #2')") <(bj 2 role:qa ''))" $'noop'; rc=$?
ok "blocked-by: blocker berupa pekerjaan Ready -> BUKAN menunggu owner (putaran berjalan, buntu exit 2)" "$rc|$(cat "$AP3FX/n")" '2|3'
ap3 "$(jq -sc . <(bj 12 needs-principal '') <(bj 6 role:qa "$(bl '- #12')"))" $'noop' $WO; rc=$?
ok "blocked-by: #12 needs-principal memblokir #6 -> menunggu: exit 3" "$rc" 3
ap3 "$(jq -sc . <(bj 12 needs-principal '') <(bj 5 role:qa "$(bl '- #1')"))" $'noop' $WO; rc=$?
ok "blocked-by: '#1' tidak cocok dengan '#12' (blocker #1 sudah tak terbuka -> #5 Ready): exit 2" "$rc" 2
ap3 "$(jq -sc . <(bj 1 role:qa "$(bl 'none')"))" $'noop' $WO; rc=$?
ok "blocked-by: 'none' -> Ready, exit 2" "$rc" 2
ap3 "$(jq -sc . <(bj 12 needs-principal '') <(bj 6 role:qa "$(bl '- other/repo#12')"))" $'noop' $WO; rc=$?
ok "blocked-by: blocker lintas repo (other/repo#12) diabaikan -> #6 Ready, exit 2" "$rc" 2
ap3 "$(jq -sc . <(bj 7 di-integrasi '') <(bj 8 role:qa "$(bl '- #7')"))" $'noop' $WO; rc=$?
ok "blocked-by: blocker berlabel di-integrasi sudah terpenuhi -> #8 Ready, exit 2" "$rc" 2
ap3 "$(jq -sc . <(bj 1 role:qa "$(bl '- #2')") <(bj 2 role:qa "$(bl '- #3')") <(bj 3 needs-principal ''))" $'noop' $WO; rc=$?
ok "blocked-by: rantai A->B->C(needs-principal) -> menunggu: exit 3" "$rc" 3
ap3 "$(jq -sc . <(bj 1 role:qa "$(bl '- #2')") <(bj 2 role:qa "$(bl '- #1')"))" $'noop' $WO; rc=$?
ok "blocked-by: siklus A<->B tanpa yang menunggu -> bukan menunggu, tidak berputar selamanya (exit 2)" "$rc" 2

# 3p-5. perbaikan hasil review akhir autopilot idle (#48, #17)
# (1) penanda idle-interrupt basi tidak boleh menelan Ctrl-C pemilik saat menunggu owner
printf 'idle\n' > "$AP3FX/script"; rm -f "$AP3FX/n" "$AP3FX/calls"; echo "$AP3OPEN" > "$AP3FX/issues.json"; echo '[{"number":9,"state":"OPEN","head":"issue-1"}]' > "$AP3FX/pr.json"; rm -rf "$AP3/w/.aicrew"
(cd "$AP3/w" && exec env PATH="$AP3/bin:$PATH" AP3FX="$AP3FX" AICREW_CAFF=1 AICREW_CLAUDE=claude AICREW_TRANSCRIPT_DIR="$AP3/tr" AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1 perl -e '$SIG{INT}="DEFAULT"; exec @ARGV' bash "$root/scripts/autopilot.sh" --sleep 0 --stuck 77 --wait 30 --wait-max 120 >"$AP3/out" 2>&1) &
apid=$!; /bin/sleep 8
for c in $(pgrep -P "$apid"); do kill -INT "$c" 2>/dev/null; done; kill -INT "$apid" 2>/dev/null; /bin/sleep 2
if kill -0 "$apid" 2>/dev/null; then alive=ya; kill -9 "$apid" 2>/dev/null; else alive=tidak; fi; wait "$apid" 2>/dev/null
ok "watchdog: Ctrl-C saat menunggu owner setelah putaran yang diinterupsi watchdog tetap mematikan autopilot (penanda tidak basi)" "$alive" tidak
# (2) SIGTERM ke autopilot langsung mematikannya (tanpa menunggu anak), pemantau tidak yatim
printf 'idle\n' > "$AP3FX/script"; rm -f "$AP3FX/n" "$AP3FX/calls" "$AP3FX/pr.json"; echo "$AP3OPEN" > "$AP3FX/issues.json"; rm -rf "$AP3/w/.aicrew"
(cd "$AP3/w" && exec env PATH="$AP3/bin:$PATH" AP3FX="$AP3FX" AICREW_CAFF=1 AICREW_CLAUDE=claude AICREW_TRANSCRIPT_DIR="$AP3/tr" AICREW_IDLE_LIMIT=100 AICREW_IDLE_POLL=1 perl -e '$SIG{INT}="DEFAULT"; exec @ARGV' bash "$root/scripts/autopilot.sh" --sleep 0 --stuck 78 >"$AP3/out" 2>&1) &
apid=$!; /bin/sleep 3; kill -TERM "$apid" 2>/dev/null; /bin/sleep 2
if kill -0 "$apid" 2>/dev/null; then alive=ya; kill -9 "$apid" 2>/dev/null; else alive=tidak; fi; wait "$apid" 2>/dev/null
ok "autopilot: SIGTERM mematikan autopilot segera (tidak menunggu claude selesai)" "$alive" tidak
/bin/sleep 3
ok "autopilot: pemantau berhenti sendiri setelah autopilot mati (tidak yatim)" "$(pgrep -f 'autopilot[.]sh --sleep 0 --stuck 78' | wc -l | tr -d ' ')" 0
# (3) sinyal transkrip buta -> idle dimatikan (round-timeout tetap); CLAUDE_CONFIG_DIR dihormati
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1 AICREW_CLAUDE_ARGS=--no-session-persistence" ap3 "$AP3OPEN" $'quiet'; rc=$?
ok "watchdog: --no-session-persistence (transkrip tak ditulis) -> idle tidak aktif, tidak menginterupsi, tercatat" "$rc|$(APLOG | grep -c 'diinterupsi')|$(APLOG | grep -c 'no-session-persistence')" '0|0|1'
AP3ENV="AICREW_IDLE_LIMIT=2 AICREW_IDLE_POLL=1 AICREW_TRANSCRIPT_DIR= CLAUDE_CONFIG_DIR=$AP3/cfg" ap3 "$AP3OPEN" $'quiet'; rc=$?
ok "watchdog: CLAUDE_CONFIG_DIR dipakai untuk mencari direktori transkrip" "$rc|$(APLOG | grep -c "$AP3/cfg/projects/")" '0|1'
# (7) waiting_on_owner tidak memanggil gh pr list untuk semua issue (hemat kuota GraphQL): berhenti di issue pertama yang jelas Ready
AP6='[{"number":1,"state":"OPEN","labels":[{"name":"role:qa"}]},{"number":2,"state":"OPEN","labels":[{"name":"role:qa"}]},{"number":3,"state":"OPEN","labels":[{"name":"role:qa"}]},{"number":4,"state":"OPEN","labels":[{"name":"role:qa"}]},{"number":5,"state":"OPEN","labels":[{"name":"role:qa"}]},{"number":6,"state":"OPEN","labels":[{"name":"role:qa"}]}]'
ap3 "$AP6" $'noop'; rc=$?
ok "waiting_on_owner: 6 issue Ready tanpa PR -> satu panggilan gh pr list per evaluasi (bukan 6)" "$rc|$([ "$(grep -c '^pr list --head' "$AP3FX/calls")" -le 3 ] && echo hemat || echo boros)" '2|hemat'

# 3q. v1.0 (#34): permukaan publik Inggris, CHANGELOG isi mundur, Stability
cd "$root" || exit 1
TAGDATES="0.1.0 2026-10-28
0.1.1 2026-10-28
0.1.2 2026-10-31
0.2.0 2026-10-31
0.3.0 2026-10-31
0.4.0 2026-10-31
0.4.1 2026-10-31
0.5.0 2026-10-31
0.5.1 2026-10-31
0.6.0 2026-10-31
0.6.1 2026-10-31
0.6.2 2026-10-31
0.6.3 2026-10-31
0.6.4 2026-11-01
0.7.0 2026-11-01
0.8.0 2026-11-01
0.8.1 2026-11-01
0.8.2 2026-11-01
0.9.0 2026-11-01
0.9.1 2026-11-01
0.10.0 2026-11-01
0.10.1 2026-11-01
0.11.0 2026-11-01
0.11.1 2026-11-01
0.12.0 2026-11-01"
strip_code() { awk 'BEGIN{f=0} /^```/{f=!f; next} !f' "$1" 2>/dev/null | sed 's/`[^`]*`//g'; }
IDN='(^|[^A-Za-z])(yang|dan|untuk|dengan|tidak|atau|bila|dari|ini|adalah|pada|bisa|sudah|jika|karena|akan|sebagai|oleh|semua|juga|hanya|tanpa)([^A-Za-z]|$)|^#+ .*(Kebijakan|Peringatan|Prasyarat|Pasang|Alur|Lisensi|Opsi)|^#+ .*(^|[^A-Za-z])Tes($|[^A-Za-z])'
idn_hits() { if [ -f "$1" ]; then strip_code "$1" | grep -ciE "$IDN" || true; else echo 99; fi; }
miss=0; wrong=0
while read -r v d; do [ -n "$v" ] || continue; grep -qE "^## \\[$v\\] - $d$" CHANGELOG.md 2>/dev/null || miss=$((miss+1)); done <<<"$TAGDATES"
ok "CHANGELOG.md: satu bagian '## [X.Y.Z] - tanggal-tag' untuk tiap tag 0.1.0-0.12.0 (25), tanggal dari commit tag" "$miss" 0
n="$(grep -cE '^## \[' CHANGELOG.md 2>/dev/null || true)"; ok "CHANGELOG.md: tidak ada bagian di luar tag yang ada (tanpa [Unreleased])" "$([ "${n:-0}" -le 34 ] && ! grep -q 'Unreleased' CHANGELOG.md 2>/dev/null && echo ok || echo salah)" ok
ok "CHANGELOG.md: tanpa blok tautan perbandingan di dasar berkas" "$(grep -cE '^\[[0-9][^]]*\]: http' CHANGELOG.md 2>/dev/null || true)" 0
ok "README: tanpa judul atau paragraf bertanda versi (0.x.y)" "$(grep -cE '\(0\.[0-9]+\.[0-9]+[;)]' README.md)" 0
for f in README.md PRIVACY.md CHANGELOG.md; do ok "bahasa publik: $f tanpa kata fungsi/judul Indonesia di luar kode" "$(idn_hits "$f")" 0; done
txt="$(jq -r '[.description, (.userConfig[]? | .title, .description)] | .[] | select(. != null)' .claude-plugin/plugin.json | tr '\n' ' ')"; ok "bahasa publik: plugin.json (description, userConfig) Inggris" "$(printf ' %s ' "$txt" | grep -ciE "$IDN" || true)" 0
txt="$(jq -r '.description, (.plugins[]?.description)' .claude-plugin/marketplace.json | tr '\n' ' ')"; ok "bahasa publik: marketplace.json Inggris" "$(printf ' %s ' "$txt" | grep -ciE "$IDN" || true)" 0
for sc in autopilot autostart board-init board cleanup cve-audit cve-check ensure-gitignore epic-link install-permissions lock awaiting-release notify release-notes release-report integrated workflow; do grep -qF "scripts/$sc.sh" README.md; ok "README tetap menyebut scripts/$sc.sh" $? 0; done
grep -qE '^#+ +[^A-Za-z]*Stability' README.md; ok "README: bagian Stability" $? 0
# perbaikan hasil review akhir v1.0 (#34)
nsk="$(ls skills | wc -l | tr -d ' ')"; nag="$(ls agents | wc -l | tr -d ' ')"; nhk="$(jq '[.hooks[]|length]|add' hooks/hooks.json)"
grep -qF "Installed: $nsk skills, $nag agents, $nhk hooks" README.md; ok "README: jumlah skill/agen/hook sesuai isi repo ($nsk/$nag/$nhk)" $? 0
! grep -q '380 tokens' README.md; ok "README: tanpa klaim ~380 token yang tak bersumber" $? 0
for v in 0.1.2 0.2.0 0.3.0 0.4.0 0.7.0 0.8.0 0.9.0 0.10.0 0.11.1 0.12.0; do awk -v h="## [$v]" 'index($0,h)==1{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -q '^### Behavior changes'; ok "CHANGELOG [$v] memuat Behavior changes" $? 0; done
grep -q 'none yet' README.md && grep -q 'Deprecated aliases' README.md; ok "README: 'Merge into main' = none yet; bagian Deprecated aliases" $? 0
for k in 'does not reject' 'is never deleted' 'report-only' 'response headers' 'not yet proven' 'through chat'; do grep -qF -- "$k" README.md; ok "README mempertahankan rincian: '$k'" $? 0; done

# 3r. rilis 1.7.0: bagian [1.6.0] hasil release-notes.sh, heading pertama, versi sinkron; [1.5.0], [1.4.0], [1.3.0], [1.2.0] (#67), [1.1.0] (#55) dan [1.0.0] (#34) tetap utuh
cd "$root" || exit 1
ok "CHANGELOG.md: bagian pertama adalah [1.7.0] bertanggal" "$(grep -m1 '^## \[' CHANGELOG.md | grep -cE '^## \[1\.7\.0\] - [0-9]{4}-[0-9]{2}-[0-9]{2}$')" 1
ok "CHANGELOG.md: [1.0.0] memuat entri dari PR #53 (Added dan Changed)" "$(awk '/^## \[1\.0\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -c '(#53)')" 2
ok "CHANGELOG.md: [1.1.0] memuat entri dari PR #65 (Changed) dan Behavior changes" "$(awk '/^## \[1\.1\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -c '(#65)')|$(awk '/^## \[1\.1\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -c '^### Behavior changes')" '3|1'
ok "CHANGELOG.md: [1.2.0] memuat entri dari PR #70, #72, #74, #76, #77, #82 dan Behavior changes (exit 5 dan 6)" "$(for n in 70 72 74 76 77 82; do awk '/^## \[1\.2\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -q "(#$n)" && printf x; done)|$(awk '/^## \[1\.2\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -c 'exit code [56]')" 'xxxxxx|2'
ok "CHANGELOG.md: [1.3.0] memuat entri dari PR #84, #87, #88 dan Behavior changes" "$(for n in 84 87 88; do awk '/^## \[1\.3\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -q "(#$n)" && printf x; done)|$(awk '/^## \[1\.3\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -c '^### Behavior changes')" 'xxx|1'
ok "CHANGELOG.md: [1.4.0] memuat entri dari PR #91, #93, #94, #95, #98, #100, #101, #102, #103, #104, #105, #106, #118, #119, #120 dan Behavior changes" "$(for n in 91 93 94 95 98 100 101 102 103 104 105 106 118 119 120; do awk '/^## \[1\.4\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -q "(#$n)" && printf x; done)|$(awk '/^## \[1\.4\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -c '^### Behavior changes')" 'xxxxxxxxxxxxxxx|1'
ok "CHANGELOG.md: [1.5.0] memuat entri dari PR #122, #123, #124, #125, #126, #127, #128, #129, #130, #131, #133, #134, #135, #136, #137, #140, #144 dan Behavior changes" "$(for n in 122 123 124 125 126 127 128 129 130 131 133 134 135 136 137 140 144; do awk '/^## \[1\.5\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -q "(#$n)" && printf x; done)|$(awk '/^## \[1\.5\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -c '^### Behavior changes')" 'xxxxxxxxxxxxxxxxx|1'
ok "CHANGELOG.md: [1.6.0] memuat entri dari PR #147, #148, #149, #150, #151, #152, #153, #159, #166, #167, #168, #169, #170, #171, #172, #173, #174, #175, #176, #177, #178, #179, #180, #183, #184 dan Behavior changes" "$(for n in 147 148 149 150 151 152 153 159 166 167 168 169 170 171 172 173 174 175 176 177 178 179 180 183 184; do awk '/^## \[1\.6\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -q "(#$n)" && printf x; done)|$(awk '/^## \[1\.6\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -c '^### Behavior changes')" 'xxxxxxxxxxxxxxxxxxxxxxxxx|1'
ok "CHANGELOG.md: [1.6.1] memuat entri PR/issue #186 (Fixed)" "$(awk '/^## \[1\.6\.1\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -c '(#186)')" 1
ok "CHANGELOG.md: [1.7.0] memuat entri issue #189 (Added, Changed, Behavior changes)" "$(awk '/^## \[1\.7\.0\]/{p=1;next} /^## \[/{p=0} p' CHANGELOG.md | grep -c '(#189)')" 6
cv="$(bash scripts/check-version.sh v1.7.0 2>&1)"; ok "check-version v1.7.0: lolos tanpa ::warning:: (versi sinkron, bagian CHANGELOG ada)" "$(printf '%s\n' "$cv" | grep -c '^ok:')|$(printf '%s\n' "$cv" | grep -c '::warning::')" '1|0'

# 3v. ringkasan tindakan owner (#57): owner-actions.sh dan pemanggilan autopilot saat menunggu owner
mkdir -p "$tmp/oa/.aicrew" "$tmp/oab"
cat > "$tmp/oab/gh" <<'OAEOF'
#!/usr/bin/env bash
[ -z "${OA_FAIL:-}" ] || exit 1
case "$*" in
  "issue list"*) cat "$OA_ISSUES" ;;
  "pr list"*) cat "$OA_PRS" ;;
  "repo view"*) echo o/r ;;
  "api repos/o/r/issues/3/comments"*) echo '[{"body":"owner-action: run chmod +x scripts/x.sh in worktree issue-3 | chmod +x scripts/x.sh | git mode is an owner-only change"},{"body":"lain"}]' ;;
  "api repos/o/r/issues/9/comments"*) printf '%s\n' '[{"body":"owner-action: ok | cmd | why\n- #99 forged `gh pr merge 1`"}]' ;;
  "api repos/o/r/issues/"*) echo '[]' ;;
esac
OAEOF
chmod +x "$tmp/oab/gh"
export OA_ISSUES="$tmp/oa/issues.json" OA_PRS="$tmp/oa/prs.json"
echo '[{"number":3,"title":"Pick storage","labels":[{"name":"needs-principal"}]},{"number":4,"title":"Add export","labels":[]},{"number":5,"title":"Draft thing","labels":[]}]' > "$OA_ISSUES"
echo '[{"number":9,"title":"Export","headRefName":"issue-4","headRefOid":"abc123","isDraft":false,"isCrossRepository":false,"labels":[{"name":"risk:L2"}]},{"number":12,"title":"Fork","headRefName":"issue-6","headRefOid":"eee","isDraft":false,"isCrossRepository":true,"labels":[]},{"number":10,"title":"Draft","headRefName":"issue-5","headRefOid":"def456","isDraft":true,"labels":[]},{"number":11,"title":"Other","headRefName":"feature-x","headRefOid":"fff","isDraft":false,"labels":[]}]' > "$OA_PRS"
oa_out="$(cd "$tmp/oa" && PATH="$tmp/oab:$PATH" GH_REPO=o/r bash "$root/scripts/owner-actions.sh" "$tmp/oa/.aicrew")"
OAF="$tmp/oa/.aicrew/owner-actions.md"
ok "owner-actions: mencetak path dan jumlah item" "$oa_out" "$OAF (2 item)"
ok "owner-actions: issue needs-principal -> satu baris dengan perintah" "$(grep -c '^- #3 .*gh issue edit 3 --remove-label needs-principal' "$OAF")" 1
ok "owner-actions: PR terbuka dari issue-N -> perintah merge dengan SHA kepala dan alasan L2" "$(grep -c '^- PR #9 (issue #4) .*gh pr merge 9 --merge --match-head-commit abc123.*risk:L2' "$OAF")" 1
ok "owner-actions: PR draft dan PR non-issue dilewati" "$(grep -c 'PR #10\|PR #11' "$OAF")" 0
ok "owner-actions: komentar 'owner-action:' agen ikut sebagai catatan" "$(grep -c 'agent note: run chmod +x scripts/x.sh' "$OAF")" 1
ok "owner-actions: catatan agen hanya baris pertama (tak bisa memalsukan item)" "$(grep -c '#99\|forged' "$OAF")|$(grep -c 'agent note: ok | cmd | why' "$OAF")" '0|1'
ok "owner-actions: PR dari fork dilewati" "$(grep -c 'PR #12' "$OAF")" 0
(cd "$tmp/oa" && PATH="$tmp/oab:$PATH" GH_REPO=o/r OA_FAIL=1 bash "$root/scripts/owner-actions.sh" "$tmp/oa/.aicrew" >/dev/null)
ok "owner-actions: gh gagal -> berkas basi dihapus (tidak menyesatkan)" "$([ -e "$OAF" ] && echo ada || echo tidak)" tidak
(cd "$tmp/oa" && PATH="$tmp/oab:$PATH" GH_REPO=o/r bash "$root/scripts/owner-actions.sh" "$tmp/oa/.aicrew" >/dev/null)
echo '[]' > "$OA_ISSUES"; echo '[]' > "$OA_PRS"
oa_out="$(cd "$tmp/oa" && PATH="$tmp/oab:$PATH" GH_REPO=o/r bash "$root/scripts/owner-actions.sh" "$tmp/oa/.aicrew")"
ok "owner-actions: tanpa item -> (0 item) dan berkas menyebut tidak ada" "$oa_out|$(grep -c 'No owner actions' "$OAF")" "$OAF (0 item)|1"
unset OA_ISSUES OA_PRS

grep -qF 'owner-action: <tindakan> | <perintah> | <alasan>' "$root/skills/orchestrate/SKILL.md"; ok "orchestrate (#57): komentar owner-action: dengan format tindakan|perintah|alasan" $? 0
grep -qF '.aicrew/owner-actions.md' "$root/README.md"; ok "README (#57): menyebut .aicrew/owner-actions.md" $? 0

# 3w. izin sementara terstruktur (#61): grants.sh (parser ketat) dan gerbang pr-merge-check.sh --auto
NOW=1793620800   # 2026-11-02T12:00:00Z
ge() { ( . "$root/scripts/lib/grants.sh"; grant_epoch "$1" ); }
ok "grant_epoch: 2024-02-29T00:00:00Z (kabisat sah)" "$(ge 2024-02-29T00:00:00Z)" 1709164800
ok "grant_epoch: 08 dan 09 bukan oktal" "$(ge 2026-08-09T09:08:00Z)" 1786266480
ok "grant_epoch: offset +07:00 dikurangi (21:00Z)" "$(ge 2026-11-03T04:00:00+07:00)" 1793653200
ok "grant_epoch: -00:00 diterima" "$(ge 2026-11-02T12:00:00-00:00)" 1793620800
ok "grant_epoch: +14:00 diterima" "$(ge 2026-11-03T02:00:00+14:00)" 1793620800
for bad in 2026-02-29T00:00:00Z 2026-13-01T00:00:00Z 2026-04-31T00:00:00Z 2026-11-02T24:00:00Z 2026-11-02T12:60:00Z 2026-11-02T12:00:60Z 2026-11-02T12:00:00 2026-11-02T12:00:00+0700 2026-11-02T12:00:00.5Z 2026-11-02T12:00:00z 2026-11-02T12:00:00+14:30 2026-11-02T12:00:00+15:00 1969-12-31T23:59:59Z 2101-01-01T00:00:00Z 2026-11-02; do
  r="$(ge "$bad" 2>/dev/null)"; ok "grant_epoch: '$bad' ditolak" "$([ -z "$r" ] && echo kosong || echo "$r")" kosong; done

ga() { ( . "$root/scripts/lib/grants.sh"; grant_allows "$1" "$2" "$3" "$NOW" "${4:-main master}" 2>/dev/null ) >/dev/null; echo $?; }
G() { printf '## Temporary grants\n%s\n## Lain\n' "$1"; }
GV='- Grant: scope=merge; risk=L2; branch=integration; expires=2026-11-03T04:00:00+07:00; note=hanya tes'
ok "grant_allows: izin sah -> 0" "$(ga L2 integration "$(G "$GV")")" 0
ok "grant_allows: kedaluwarsa -> 1" "$(ga L2 integration "$(G "${GV/2026-11-03T04:00:00+07:00/2026-11-02T11:00:00Z}")")" 1
ok "grant_allows: lebih dari 7 hari -> 1" "$(ga L2 integration "$(G "${GV/2026-11-03T04:00:00+07:00/2026-11-20T00:00:00Z}")")" 1
ok "grant_allows: cabang beda -> 1" "$(ga L2 develop "$(G "$GV")")" 1
ok "grant_allows: cabang pola (glob) tidak cocok -> 1" "$(ga L2 integration "$(G "${GV/branch=integration/branch=integ*}")")" 1
ok "grant_allows: cabang bawaan main -> 1" "$(ga L2 main "$(G "${GV/branch=integration/branch=main}")")" 1
ok "grant_allows: cabang bawaan repo (daftar) -> 1" "$(ga L2 trunk "$(G "${GV/branch=integration/branch=trunk}")" 'main master trunk')" 1
ok "grant_allows: risk L1 di baris -> 1" "$(ga L2 integration "$(G "${GV/risk=L2/risk=L1}")")" 1
ok "grant_allows: scope selain merge -> 1" "$(ga L2 integration "$(G "${GV/scope=merge/scope=release}")")" 1
ok "grant_allows: kunci tak dikenal (ci=) -> 1" "$(ga L2 integration "$(G "${GV/; note=hanya tes/; ci=local-suite}")")" 1
ok "grant_allows: kunci ganda -> 1" "$(ga L2 integration "$(G "$GV; scope=merge")")" 1
ok "grant_allows: note memuat ';' -> 1" "$(ga L2 integration "$(G "${GV/hanya tes/a; scope=merge}")")" 1
ok "grant_allows: spasi di sekitar '=' -> 1" "$(ga L2 integration "$(G "${GV/scope=merge/scope =merge}")")" 1
ok "grant_allows: CRLF -> 1" "$(ga L2 integration "$(G "$GV"$'\r')")" 1
ok "grant_allows: tanpa bagian Temporary grants -> 1" "$(ga L2 integration "$GV")" 1
ok "grant_allows: judul bagian beda huruf -> 1" "$(ga L2 integration "$(printf '## temporary grants\n%s\n' "$GV")")" 1
ok "grant_allows: baris setelah judul ## berikutnya -> 1" "$(ga L2 integration "$(printf '## Temporary grants\n## Lain\n%s\n' "$GV")")" 1
ok "grant_allows: di dalam blok kode -> 1" "$(ga L2 integration "$(printf '## Temporary grants\n```\n%s\n```\n' "$GV")")" 1
ok "grant_allows: di dalam blok ~~~ -> 1" "$(ga L2 integration "$(printf '## Temporary grants\n~~~\n%s\n~~~\n' "$GV")")" 1
ok "grant_allows: di dalam komentar HTML multi-baris -> 1" "$(ga L2 integration "$(printf '## Temporary grants\n<!--\n%s\n-->\n' "$GV")")" 1
ok "grant_allows: berindentasi -> 1" "$(ga L2 integration "$(printf '## Temporary grants\n  %s\n' "$GV")")" 1
ok "grant_allows: blockquote -> 1" "$(ga L2 integration "$(printf '## Temporary grants\n> %s\n' "$GV")")" 1
ok "grant_allows: setelah blok kode ditutup, baris sah berlaku -> 0" "$(ga L2 integration "$(printf '## Temporary grants\n```\nx\n```\n%s\n' "$GV")")" 0
ok "grant_allows: subjudul ### mengakhiri bagian -> 1" "$(ga L2 integration "$(printf '## Temporary grants\n### Catatan\n%s\n' "$GV")")" 1
ok "grant_allows: fence 3 backtick tidak ditutup oleh tilde -> 1" "$(ga L2 integration "$(printf '## Temporary grants\n```\n~~~\n%s\n' "$GV")")" 1
ok "grant_allows: fence 4 backtick tidak ditutup oleh 3 backtick -> 1" "$(ga L2 integration "$(printf '## Temporary grants\n````\n```\n%s\n' "$GV")")" 1
ok "grant_allows: fence 4 backtick ditutup 4 backtick lalu izin sah -> 0" "$(ga L2 integration "$(printf '## Temporary grants\n````\nx\n````\n%s\n' "$GV")")" 0
ok "grant_allows: judul Temporary grants kedua tidak berlaku -> 1" "$(ga L2 integration "$(printf '## Temporary grants\n## Lain\n## Temporary grants\n%s\n' "$GV")")" 1
ok "grant_allows: satu baris rusak + satu sah -> 0" "$(ga L2 integration "$(printf '## Temporary grants\n- Grant: scope=merge; risk=L2\n%s\n' "$GV")")" 0

# gerbang --auto: bagian WORKFLOW dari cabang tujuan lewat REST, daftar file PR, validasi cabang
exp_ok="$(date -u -v+1d +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '+1 day' +%Y-%m-%dT%H:%M:%SZ)"
exp_old="$(date -u -v-1d +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '-1 day' +%Y-%m-%dT%H:%M:%SZ)"
wfg() { printf '## Temporary grants\n- Grant: scope=merge; risk=L2; branch=integrasi; expires=%s\n' "$1"; }
ga2() { env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 "$@" PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi --auto 2>&1; }
out="$(ga2 ISSL=risk:L2 WFTEXT="$(wfg "$exp_ok")")"; rc=$?
ok "gerbang izin: L2 dengan izin sah -> lulus dan mencetak izin sementara" "$rc|$(grep -c '^izin sementara: ' <<<"$out")" '0|1'
out="$(ga2 ISSL=risk:L2 WFTEXT="$(wfg "$exp_old")")"; rc=$?
ok "gerbang izin: izin kedaluwarsa -> ditolak" "$rc|$(grep -c 'risk:L2: auto-merge ditolak' <<<"$out")" '1|1'
ga2 ISSL=risk:L2 >/dev/null; ok "gerbang izin: L2 tanpa izin -> ditolak" $? 1
ga2 ISSL=risk:L2 WF_FAIL=1 WFTEXT="$(wfg "$exp_ok")" >/dev/null; ok "gerbang izin: WORKFLOW tak terbaca -> ditolak (gagal tertutup)" $? 1
ga2 ISSL=risk:L1 FILES_JSON='[{"filename":"docs/WORKFLOW.md","status":"modified"}]' >/dev/null; ok "gerbang izin: --auto menolak PR yang menyentuh docs/WORKFLOW.md" $? 1
ga2 ISSL=risk:L1 FILES_JSON='[{"filename":"x.md","previous_filename":"docs/WORKFLOW.md","status":"renamed"}]' >/dev/null; ok "gerbang izin: rename dari docs/WORKFLOW.md juga ditolak" $? 1
ga2 ISSL=risk:L1 FILES_JSON='[{"filename":"docs/workflow.md","status":"added"}]' >/dev/null; ok "gerbang izin: docs/workflow.md (beda huruf) juga ditolak" $? 1
ga2 ISSL=risk:L1 FILES_FAIL=1 >/dev/null; ok "gerbang izin: daftar file PR tak terbaca -> ditolak" $? 1
ga2 ISSL=risk:L1 FILES_JSON='[{"filename":"README.md","status":"modified"}]' >/dev/null; ok "gerbang izin: PR biasa tetap lulus" $? 0
(env BASE='x&ref=main' BODY="Closes #1" HEAD=abc1234567 ISSL=risk:L1 PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 'x&ref=main' --auto >/dev/null 2>&1); ok "gerbang izin: nama cabang tujuan berkarakter khusus ditolak" $? 1
env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 ISSL=risk:L2 FILES_JSON='[{"filename":"docs/WORKFLOW.md","status":"modified"}]' WFTEXT="$(wfg "$exp_ok")" PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi --auto >/dev/null 2>&1; ok "gerbang izin: izin aktif tidak melonggarkan larangan menyentuh WORKFLOW.md" $? 1
env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 ISSL=risk:L2 PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi >/dev/null 2>&1; ok "gerbang izin: merge manual tanpa --auto tidak berubah (L2 tidak ditahan)" $? 0
# 3w-2. gerbang --auto menuntut vonis QA untuk head (PR bukan dokumentasi saja), format fleksibel dan tak peka huruf (#86)
qg() { env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 FILES_JSON='[{"filename":"src/a.go","status":"modified"}]' "$@" PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi --auto 2>&1; }
out="$(qg)"; rc=$?
ok "gerbang QA: PR kode tanpa vonis QA -> ditolak" "$rc" 1
ok "gerbang QA: pesan memuat contoh format (dua baris dan satu baris)" "$(grep -c "Laporan qa: lulus" <<<"$out")|$(grep -c 'Commit: <sha head>' <<<"$out")|$(grep -c 'satu baris' <<<"$out")" '1|1|1'
qg COMM=$'Laporan qa: lulus\nCommit: abc1234' >/dev/null; ok "gerbang QA: vonis QA lulus dua baris untuk head -> lulus" $? 0
qg COMM='Laporan qa: lulus Commit: abc1234' >/dev/null; ok "gerbang QA: vonis dan Commit satu baris diterima" $? 0
qg COMM=$'Laporan QA: LULUS\ncommit: abc1234' >/dev/null; ok "gerbang QA: huruf besar/kecil pada label, vonis, dan Commit diterima" $? 0
qg COMM=$'Laporan qa: gagal\nCommit: abc1234' >/dev/null; ok "gerbang QA: vonis gagal -> ditolak" $? 1
qg COMM=$'Laporan qa: lulus\nCommit: def4567' >/dev/null; ok "gerbang QA: lulus untuk commit lama -> ditolak" $? 1
qg COMM=$'Laporan qa: lulus\nCommit: abc1234' COMM2=$'Laporan qa: gagal\nCommit: abc1234' >/dev/null; ok "gerbang QA: vonis terakhir menang (lulus lalu gagal -> ditolak)" $? 1
qg COMM=$'Laporan qa: gagal\nCommit: abc1234' COMM2=$'Laporan qa: lulus\nCommit: abc1234' >/dev/null; ok "gerbang QA: gagal lalu lulus -> lulus" $? 0
qg FILES_JSON='[{"filename":"README.md","status":"modified"},{"filename":"docs/x.md","status":"added"}]' >/dev/null; ok "gerbang QA: PR dokumentasi saja tanpa QA -> lulus" $? 0
qg FILES_JSON='[{"filename":"README.md","status":"modified"},{"filename":"skills/a/SKILL.md","status":"modified"}]' >/dev/null; ok "gerbang QA: SKILL.md bukan dokumentasi -> butuh QA" $? 1
for f in README.sh readme.py changelog.js license.go privacy; do qg FILES_JSON="[{\"filename\":\"$f\",\"status\":\"added\"}]" >/dev/null; ok "gerbang QA: $f bukan berkas dokumentasi -> butuh QA" $? 1; done
for f in README.md CHANGELOG.md LICENSE PRIVACY.md README.txt docs/a/b.png; do qg FILES_JSON="[{\"filename\":\"$f\",\"status\":\"modified\"}]" >/dev/null; ok "gerbang QA: $f dokumentasi -> tanpa QA lulus" $? 0; done
qg FILES_JSON='[{"filename":null,"status":"modified"}]' >/dev/null; ok "gerbang QA: daftar file janggal (filename null) -> gagal tertutup, butuh QA" $? 1
qg COMM='Laporan qa: lulusxyz Commit: abc1234' >/dev/null; ok "gerbang QA: kata vonis tanpa batas ('lulusxyz') ditolak" $? 1
env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi >/dev/null 2>&1; ok "gerbang QA: tanpa --auto (owner) tetap tidak menuntut QA" $? 0
qg ISSL=needs-security COMM='Laporan security: lulus Commit: abc1234' COMM2='Laporan qa: lulus Commit: abc1234' >/dev/null; ok "gerbang QA: vonis security satu baris diterima" $? 0
qg ISSL=needs-security COMM='Laporan security: lulus Commit: abc1234' >/dev/null; ok "gerbang QA: security lulus tanpa QA -> ditolak (kasus Nexora)" $? 1
qg ISSL=needs-security COMM='Laporan SECURITY: lulus' >/dev/null; ok "gerbang QA: security tanpa Commit -> ditolak dan pesannya memuat contoh" "$(qg ISSL=needs-security COMM='Laporan SECURITY: lulus' | grep -c 'satu baris')" 1
for k in 'Laporan qa: lulus' 'case-insensitive' 'documentation-only' 'file:line'; do grep -qF -- "$k" "$root/README.md"; ok "README (#86): gerbang vonis menyebut '$k'" $? 0; done
grep -qF 'Laporan qa: lulus' "$root/skills/orchestrate/SKILL.md" && grep -qF 'Laporan qa: lulus' "$root/agents/qa.md"; ok "skill orchestrate dan agen qa (#86): format vonis QA" $? 0

grep -q '^## Temporary grants' "$root/templates/WORKFLOW.md" && grep -q 'expires=EXAMPLE' "$root/templates/WORKFLOW.md"; ok "template (#61): bagian Temporary grants dengan contoh tak sah (expires=EXAMPLE)" $? 0
( . "$root/scripts/lib/grants.sh"; grants_lines "$(cat "$root/templates/WORKFLOW.md")" | while IFS= read -r l; do grant_parse "$l" >/dev/null 2>&1 && echo sah; done ) | grep -q sah; ok "template (#61): contoh di template tidak pernah menjadi izin sah" $? 1
grep -qF 're-run the gate right before' "$root/skills/orchestrate/SKILL.md"; ok "orchestrate (#61): gerbang dijalankan ulang tepat sebelum merge" $? 0
grep -qF 'Temporary grants' "$root/README.md" && grep -qF 'branch protection' "$root/README.md"; ok "README (#61): format izin dan syarat perlindungan cabang" $? 0

# 3x. breakdown mendeteksi dua issue yang menyentuh berkas sama (#60): scripts/file-overlap.sh
fo() { printf '%s' "$1" | bash "$root/scripts/file-overlap.sh" --json - 2>&1; }
IA='{"number":1,"labels":[],"body":"## Goal\nx\n\n## Related files\n- Reuse / read: a/y.go:3\n- Expected to touch: `contracts/gov.yaml`, tools/lint/main.go\n\n## Blocked by\nnone\n"}'
IB='{"number":2,"labels":[],"body":"## Related files\n- Expected to touch: contracts/gov.yaml:12, other/z.go\n\n## Blocked by\nnone\n"}'
IC='{"number":3,"labels":[],"body":"## Related files\n- Expected to touch: only/c.go\n"}'
out="$(fo "[$IA,$IB,$IC]")"; rc=$?
ok "file-overlap: dua issue pada berkas sama tanpa urutan -> exit 1 dan satu baris overlap" "$rc|$(grep -c '^overlap: contracts/gov.yaml #1 #2' <<<"$out")|$(grep -c '#3' <<<"$out")" '1|1|0'
ok "file-overlap: baris overlap menyarankan Blocked by" "$(grep -c 'Blocked by' <<<"$out")" 1
IB2="${IB/\\n\\n## Blocked by\\nnone\\n/\\n\\n## Blocked by\\n#1\\n}"
out="$(fo "[$IA,$IB2,$IC]")"; rc=$?; ok "file-overlap: issue sudah Blocked by yang lain -> tidak ada overlap (exit 0)" "$rc|$out" '0|'
ID='{"number":4,"labels":[],"body":"## Related files\n- Expected to touch: tools/lint/main.go\n\n## Blocked by\n#2\n"}'
out="$(fo "[$IA,$IB2,$ID]")"; rc=$?; ok "file-overlap: urutan transitif (4 <- 2 <- 1) -> tidak ada overlap" "$rc|$out" '0|'
IE='{"number":5,"labels":[{"name":"epic"}],"body":"## Related files\n- Expected to touch: contracts/gov.yaml\n"}'
out="$(fo "[$IA,$IE]")"; rc=$?; ok "file-overlap: epic diabaikan" "$rc|$out" '0|'
IP='{"number":6,"labels":[],"body":"## Related files\n- Expected to touch: {{path}}\n"}'
IQ='{"number":7,"labels":[],"body":"## Related files\n- Expected to touch: {{path}}\n"}'
out="$(fo "[$IP,$IQ]")"; rc=$?; ok "file-overlap: placeholder templat {{path}} tidak dihitung" "$rc|$out" '0|'
IR='{"number":8,"labels":[],"body":"tanpa bagian file"}'
out="$(fo "[$IA,$IR]")"; rc=$?; ok "file-overlap: issue tanpa bagian Related files diabaikan" "$rc|$out" '0|'
out="$(fo '[]')"; rc=$?; ok "file-overlap: daftar kosong -> exit 0" "$rc|$out" '0|'
out="$(fo 'bukan json')"; rc=$?; ok "file-overlap: masukan tak terurai -> exit 2 (bukan lolos diam-diam)" "$rc" 2
IS='{"number":9,"labels":[],"body":"## Related files\n- Expected to touch: contracts/gov.yaml\n"}'
out="$(fo "[$IA,$IB,$IS]")"; ok "file-overlap: tiga issue pada berkas sama -> tiga pasangan" "$(grep -c '^overlap: contracts/gov.yaml' <<<"$out")" 3
IX1='{"number":1,"labels":[],"body":"## Related files\n- Expected to touch: a/x.go\n"}'
IX3='{"number":3,"labels":[],"body":"## Related files\n- Expected to touch: a/x.go\n\n## Blocked by\nother/repo#1\n"}'
out="$(fo "[$IX1,$IX3]")"; ok "file-overlap: Blocked by lintas repo (other/repo#1) bukan urutan" "$(grep -c '^overlap: a/x.go #1 #3' <<<"$out")" 1
IV1='{"number":1,"labels":[],"body":"## related files\n* expected to touch: a/x.go\n"}'
IV2='{"number":2,"labels":[],"body":"## Related Files\n- Expected To Touch: a/x.go\n"}'
out="$(fo "[$IV1,$IV2]")"; ok "file-overlap: huruf besar/kecil dan bullet * tidak mengubah hasil" "$(grep -c '^overlap: a/x.go #1 #2' <<<"$out")" 1
IN1='{"number":1,"labels":[],"body":"## Related files\n- Expected to touch: ./a/x.go\n"}'
IN2='{"number":2,"labels":[],"body":"## Related files\n- Expected to touch: a/x.go.\n"}'
out="$(fo "[$IN1,$IN2]")"; ok "file-overlap: ./ di depan dan titik di akhir dinormalkan" "$(grep -c '^overlap: a/x.go #1 #2' <<<"$out")" 1
grep -qF 'file-overlap.sh' "$root/skills/breakdown/SKILL.md"; ok "breakdown (#60): memakai file-overlap.sh" $? 0
grep -qF 'every file you create or edit' "$root/templates/ISSUE.md"; ok "template ISSUE (#60): Expected to touch memuat setiap berkas yang dibuat atau diubah" $? 0

# 3t-0. keputusan owner terbaru dibaca sebelum needs-principal dipasang lagi (#62)
SK="$root/skills/orchestrate/SKILL.md"
for k in 'Before applying `needs-principal`' 'latest owner comment' 'do not apply the label' 'terblokir: <sebab>' 'without `needs-principal`' 'Keputusan otomatis (principal)' 'new level-2 concerns are still escalated' 'two consecutive failures' 'Do not repeat'; do
  grep -qF -- "$k" "$SK"; ok "orchestrate (#62): memuat '$k'" $? 0; done

# 3t. sinkronisasi kartu kanban oleh kode (#69): card_status (tabel), board_ref, unsat_blockers, board.sh --sync-cards
cs() { ( . "$root/scripts/lib/card-status.sh"; card_status "$@" ); }
INT="integrated di-integrasi"
ok "card_status: integrated -> skip"            "$(cs 'bug integrated' 0 none 0 Ready "$INT")" skip:integrated
ok "card_status: alias lama di-integrasi -> skip" "$(cs 'di-integrasi' 0 none 0 Ready "$INT")" skip:integrated
ok "card_status: dua PR merged -> skip"         "$(cs '' 0 multi-merged 0 Ready "$INT")" skip:multi-merged-pr
ok "card_status: PR terbuka -> In review"       "$(cs '' 0 open 0 'In progress' "$INT")" 'In review'
ok "card_status: PR non-draft menang atas label" "$(cs 'in-progress' 0 open 0 Ready "$INT")" 'In review'
ok "card_status: label in-progress"             "$(cs 'in-progress' 0 none 0 Ready "$INT")" 'In progress'
ok "card_status: worktree aktif"                "$(cs '' 0 none 1 Backlog "$INT")" 'In progress'
ok "card_status: PR draft"                      "$(cs '' 0 draft 0 Ready "$INT")" 'In progress'
ok "card_status: blocker terbuka -> Backlog"    "$(cs '' 2 none 0 Ready "$INT")" Backlog
ok "card_status: tanpa blocker -> Ready"        "$(cs '' 0 none 0 Backlog "$INT")" Ready
ok "card_status: kartu tanpa status -> Ready"   "$(cs '' 0 none 0 '' "$INT")" Ready
ok "card_status: needs-principal -> skip"       "$(cs 'needs-principal' 0 none 0 Backlog "$INT")" skip:needs-principal
ok "card_status: tanpa kartu -> skip"           "$(cs '' 0 none 0 - "$INT")" skip:no-card
ok "card_status: tidak mundur dari In review"   "$(cs '' 0 none 0 'In review' "$INT")" 'In review'
ok "card_status: tidak mundur dari In progress" "$(cs '' 3 none 0 'In progress' "$INT")" 'In progress'
ok "card_status: In review tidak turun ke In progress" "$(cs 'in-progress' 0 none 0 'In review' "$INT")" 'In review'
ok "card_status: nama status beda huruf besar/kecil tidak memundurkan kartu" "$(cs 'in-progress' 0 none 0 'In Review' "$INT")" 'In Review'
ok "card_status: nama status beda huruf besar tidak dihitung perubahan" "$(cs '' 0 draft 0 'in progress' "$INT")" 'In progress'
ok "card_status: Done dibiarkan"                "$(cs '' 0 none 0 Done "$INT")" Done
ok "card_status: in-progress menang atas needs-principal" "$(cs 'needs-principal in-progress' 0 none 0 Ready "$INT")" 'In progress'

br() { ( . "$root/scripts/lib/board-ref.sh"; printf '%s\n' "$1" | board_ref ); }
ok "board_ref: GitHub Project owner/nomor"      "$(br '- Kanban board: GitHub Project goeroeku/3, status bawaan')" 'goeroeku 3'
ok "board_ref: none -> kosong"                  "$(br '- Kanban board: none')" ''
ok "board_ref: tanpa baris -> kosong"           "$(br '- Profile: light')" ''
ok "board_ref: placeholder templat -> kosong"   "$(br '- Kanban board: {{none | GitHub Project <owner>/<nomor>}}')" ''

OPEN='[{"number":1,"body":""},{"number":2,"body":"## Blocked by\n- #1\n- other/repo#9\n- #2\n\n## Lain\n#7"},{"number":3,"body":"## Blocked by\n#4"}]'
ub() { ( . "$root/scripts/lib/blockers.sh"; unsat_blockers "$OPEN" "$1" | tr '\n' ' ' ); }
ok "unsat_blockers: blocker terbuka dihitung; lintas repo, diri sendiri, dan bagian lain diabaikan" "$(ub 2)" '1 '
ok "unsat_blockers: blocker yang tidak terbuka terpenuhi" "$(ub 3)" ''

# board.sh --sync-cards: gh palsu (REST untuk PR, header GraphQL), repo git asli dengan worktree kc-wt-8
mkdir -p "$tmp/kc/docs" "$tmp/kcb"; git init -q "$tmp/kc"; git -C "$tmp/kc" -c user.email=a@b -c user.name=n commit -q --allow-empty -m i; git -C "$tmp/kc" worktree add -q "$tmp/kc-wt-8" -b issue-8 2>/dev/null
cat > "$tmp/kcb/gh" <<'KCEOF'
#!/usr/bin/env bash
echo "$*" >> "$FAKE/calls"
case "$*" in
  "api graphql -i"*) printf 'HTTP/2 200\r\nx-ratelimit-remaining: %s\r\n\r\n{}\n' "${FAKE_REM:-4200}" ;;
  "repo view"*) echo o/r ;;
  "project view"*) echo PID ;;
  "project field-list"*) echo '{"fields":[{"name":"Status","id":"F1","options":[{"name":"Backlog","id":"OB"},{"name":"Ready","id":"OR"},{"name":"In progress","id":"OP"},{"name":"In review","id":"OV"},{"name":"Done","id":"OD"}]}]}' ;;
  "project item-list"*) echo '{"items":[{"id":"I1","status":"Ready","content":{"number":1,"type":"Issue"}},{"id":"I2","status":"Backlog","content":{"number":2,"type":"Issue"}},{"id":"I3","status":"Ready","content":{"number":3,"type":"Issue"}},{"id":"I4","status":"Ready","content":{"number":4,"type":"Issue"}},{"id":"I5","status":"In progress","content":{"number":5,"type":"Issue"}},{"id":"I6","status":"Backlog","content":{"number":6,"type":"Issue"}},{"id":"I8","status":"Backlog","content":{"number":8,"type":"Issue"}},{"id":"I9","status":"In review","content":{"number":9,"type":"Issue"}},{"id":"I10","status":"Backlog","content":{"number":10,"type":"Issue"}}]}' ;;
  "issue list"*"--state open"*) echo '[{"number":1,"body":"","labels":[{"name":"di-integrasi"}]},{"number":2,"body":"","labels":[]},{"number":3,"body":"## Blocked by\n- #2","labels":[]},{"number":4,"body":"","labels":[{"name":"in-progress"}]},{"number":5,"body":"","labels":[]},{"number":6,"body":"","labels":[{"name":"needs-principal"}]},{"number":7,"body":"","labels":[]},{"number":8,"body":"","labels":[]},{"number":9,"body":"","labels":[]},{"number":10,"body":"","labels":[{"name":"epic"}]}]' ;;
  "api repos/o/r/pulls"*) echo '[{"number":50,"draft":false,"state":"open","merged_at":null,"head":{"ref":"issue-5"}}]' ;;
esac
KCEOF
chmod +x "$tmp/kcb/gh"; export FAKE="$tmp/kc"; : > "$FAKE/calls"
kcs() { (cd "$tmp/kc" && PATH="$tmp/kcb:$PATH" bash "$root/scripts/board.sh" o 3 --sync-cards "$@"); }
export FAKE_REM=4200
dry="$(kcs --dry-run 2>&1)"
ok "sync-cards --dry-run: selisih tepat" "$(grep '^#' <<<"$dry" | tr '\n' '|')" '#2: Backlog -> Ready|#3: Ready -> Backlog|#4: Ready -> In progress|#5: In progress -> In review|#8: Backlog -> In progress|'
ok "sync-cards --dry-run: ringkasan Indonesia dengan sisa graphql" "$(grep '^board:' <<<"$dry")" 'board: 5 kartu akan diubah, 3 dilewati (integrated 1, needs-principal 1, no-card 1), graphql sisa 4200'
ok "sync-cards --dry-run: nol penulisan" "$(grep -c 'item-edit' "$FAKE/calls")" 0
: > "$FAKE/calls"; kcs >/dev/null 2>&1
ok "sync-cards: lima kartu ditulis" "$(grep -c 'item-edit' "$FAKE/calls")" 5
: > "$FAKE/calls"; low="$(FAKE_REM=100 kcs 2>&1)"; rc=$?
ok "sync-cards: batas GraphQL rendah -> dilewati, exit 0, nol penulisan" "$rc|$(grep -c 'item-edit' "$FAKE/calls")|$(grep -c 'sisa 100' <<<"$low")" '0|0|1'

# 3s. nama teknis Inggris (#55): pemeta alias WORKFLOW (kunci, nilai, idempoten)
cd "$root" || exit 1
n() { printf '%s\n' "$1" | bash scripts/lib/wf-normalize.sh; }
ok "normalize: Cabang integrasi" "$(n '- Cabang integrasi: fitur-x')" '- Integration branch: fitur-x'
ok "normalize: kunci di tengah baris" "$(n '- Label integrasi: a. Label keputusan otomatis: b.')" '- Integrated label: a. Auto-decision label: b.'
ok "normalize: Bersihkan setelah merge ya" "$(n '- Bersihkan setelah merge: ya (bawaan)')" '- Clean up after merge: yes (bawaan)'
ok "normalize: Bersihkan laporkan" "$(n '- Bersihkan setelah merge: laporkan')" '- Clean up after merge: report'
ok "normalize: mode agen-setelah-QA" "$(n 'Merge PR ke cabang integrasi: agen-setelah-QA.')" 'Merge PR to integration branch: agent-after-qa.'
ok "normalize: Kartu Done agen-setelah-merge" "$(n '- Kartu Done: agen-setelah-merge')" '- Done card: agent-after-merge'
ok "normalize: Integration branch tidak ada -> none" "$(n '- Cabang integrasi: tidak ada')" '- Integration branch: none'
ok "normalize: Pemeriksaan CVE tidak" "$(n '- Pemeriksaan CVE: tidak')" '- CVE check: no'
ok "normalize: Profil standar" "$(n '- Profil: standar')" '- Profile: standard'
ok "normalize: prosa sesudah nilai tak berubah" "$(n '- Pemeriksaan CVE: ya, tidak untuk repo privat')" '- CVE check: yes, tidak untuk repo privat'
ok "normalize: baris tanpa kunci tak berubah" "$(n 'ya tidak ringan laporkan')" 'ya tidak ringan laporkan'
ok "normalize: idempoten (Inggris tetap)" "$(n '- Clean up after merge: yes')" '- Clean up after merge: yes'
for pair in 'Role aktif|Active roles' 'Kode ada|Existing code' 'Basis worktree|Worktree base' 'Board kanban|Kanban board' 'Label discovery|Discovery label' 'Label epic belum dipecah|Unsplit epic label' 'Label menunggu rilis|Awaiting-release label' 'Label tanpa induk|No-parent label' 'Tutup issue setelah merge integrasi|Close issues after integration merge' 'Paket privat|Private packages' 'Bahasa artefak|Artifact language' 'Berkas docs/ dilacak git|Track docs/ in git'; do
  ok "normalize: kunci ${pair%%|*}" "$(n "- ${pair%%|*}: x")" "- ${pair##*|}: x"
done

# 3s-2. alias usang tetap jalan (#55)
for pair in 'terintegrasi:integrated' 'menunggu-rilis:awaiting-release' 'alur-terjadwal:scheduled-workflow'; do
  o="${pair%%:*}"; nw="${pair##*:}"
  ok "alias skrip: $o.sh = $nw.sh (keluaran dan exit sama)" "$(bash scripts/$o.sh 2>&1; echo "rc=$?")" "$(bash scripts/$nw.sh 2>&1; echo "rc=$?")"
done
ok "alias opsi: release-notes --versi dan --version memberi exit 64 untuk versi buruk" "$(bash scripts/release-notes.sh --versi abc >/dev/null 2>&1; echo $?)|$(bash scripts/release-notes.sh --version abc >/dev/null 2>&1; echo $?)" '64|64'
ok "label.sh --all: nama baru lalu alias lama" "$(cd "$tmp/plain" && bash "$root/scripts/label.sh" integrated --all | tr '\n' ' ')" 'integrated di-integrasi '
ok "label.sh --all: label dari WORKFLOW lama tetap efektif, bawaan baru ikut" "$(cd "$tmp/plain" && AICREW_LABEL_INTEGRATED=di-integrasi bash "$root/scripts/label.sh" integrated --all | tr '\n' ' ')" 'di-integrasi integrated '
mkdir -p "$tmp/legacy/docs"; git init -q "$tmp/legacy" 2>/dev/null; printf -- '- Cabang integrasi: fitur-x\n- Bersihkan setelah merge: ya\n' > "$tmp/legacy/docs/WORKFLOW.md"
ok "workflow.sh: WORKFLOW.md lama (kunci Indonesia) dibaca sebagai kunci Inggris" "$(cd "$tmp/legacy" && AICREW_INTEG_BRANCH= bash "$root/scripts/workflow.sh" | tr '\n' '|')" '- Integration branch: fitur-x|- Clean up after merge: yes|'

# 3s-2b. perbaikan hasil review (#55)
ok "alias opsi: awaiting-release --tandai/--cek tak dianggap argumen asing" "$(bash scripts/menunggu-rilis.sh --tandai 1 2 2>&1 </dev/null | grep -c '^pakai'):$(bash scripts/menunggu-rilis.sh --cek 1 2>&1 </dev/null | grep -c '^pakai')" '0:0'
ok "normalize: nilai bermarkup (**Kunci:** ya) tetap dipetakan" "$(printf -- '- **Bersihkan setelah merge:** ya\n' | bash scripts/lib/wf-normalize.sh)" '- **Clean up after merge:** yes'
ok "normalize: nilai bermarkup tidak" "$(printf -- '- **Bersihkan setelah merge:** tidak\n' | bash scripts/lib/wf-normalize.sh)" '- **Clean up after merge:** no'
mkdir -p "$tmp/nowf" && git init -q "$tmp/nowf" 2>/dev/null
ok "workflow.sh: tanpa docs/WORKFLOW.md tidak menulis ke stderr" "$(cd "$tmp/nowf" && bash "$root/scripts/workflow.sh" 2>&1 | wc -c | tr -d ' ')" 0
ok "label.sh --all: label kustom tidak diperluas dengan bawaan/lama" "$(cd "$tmp/plain" && AICREW_LABEL_INTEGRATED=shipped bash "$root/scripts/label.sh" integrated --all | tr '\n' ' ')" 'shipped '
ok "label.sh --json: array JSON nama efektif + alias" "$(cd "$tmp/plain" && bash "$root/scripts/label.sh" integrated --json)" '["integrated","di-integrasi"]'
ok "preflight: pesan menyebut agent-after-qa, bukan agen-setelah-QA" "$(grep -c 'agen-setelah' scripts/preflight.sh)" 0

# 3s-3. penjaga: tidak ada kunci/nilai/skrip/opsi Indonesia di permukaan teknis (kecuali bagian Deprecated aliases)
IDTOK='Bahasa artefak|Cabang integrasi|Bersihkan setelah merge|Pemeriksaan CVE|Paket privat:|Kartu Done|Board kanban|Basis worktree|Role aktif|Kode ada|Tutup issue setelah|Label (integrasi|discovery|menunggu|tanpa|keputusan|epic belum)|Profil:|agen-setelah-|di-integrasi|keputusan-otomatis|belum-dipecah|tanpa-induk|menunggu-rilis|alur-terjadwal|terintegrasi\.sh|--(versi|sejak|tanggal|tulis|ekstrak|buka-pr|cek|hitung|parse-badan|setelah-merge|tandai)([^a-z-]|$)'
for f in templates/WORKFLOW.md templates/*.md skills/*/SKILL.md agents/*.md .github/workflows/release.yml; do
  ok "penjaga: tanpa nama teknis Indonesia di $f" "$(grep -vE '^\*\*Deprecated aliases' "$f" | grep -cE "$IDTOK")" 0
done
ok "penjaga: README tanpa nama teknis Indonesia di luar Deprecated aliases" "$(grep -vE '^\*\*Deprecated aliases' README.md | grep -cE "$IDTOK")" 0
# 3c-8. buntu: sidik jari mencakup WORKFLOW.md dan berkas izin efektif; backoff log; petunjuk --retry-stuck (#79)
mkdir -p "$AP3/home/.claude" "$AP3/w/docs" "$AP3/w/.claude"
stuck79() { echo "base" > "$AP3/w/docs/WORKFLOW.md"; echo '{"permissions":{"allow":[]}}' > "$AP3/w/.claude/settings.json"; rm -f "$AP3/w/.claude/settings.local.json" "$AP3/home/.claude/settings.json"
  AP3ENV="HOME=$AP3/home" ap3 "$AP3OPEN" $'noop\nnoop\nnoop\nnoop' --stuck 3 >/dev/null; }
again79() { AP3KEEP=1 AP3ENV="HOME=$AP3/home AICREW_STUCK_BACKOFF=${BO79:-900}" ap3 "$AP3OPEN" $'noop\nnoop\nnoop\nnoop' --stuck 3; }
stuck79; again79; rc=$?
ok "buntu #79: tidak ada perubahan -> exit 5" "$rc" 5
ok "buntu #79: pesan memuat alasan, 'changed inputs: none' dan petunjuk --retry-stuck" "$(grep -c 'state unchanged since .*; changed inputs: none.*--retry-stuck' "$AP3/w/.aicrew/autopilot.log")" 1
again79 >/dev/null; again79 >/dev/null
ok "buntu #79: restart berulang dalam periode backoff -> satu baris log" "$(grep -c 'masih buntu' "$AP3/w/.aicrew/autopilot.log")" 1
BO79=0 again79 >/dev/null
ok "buntu #79: backoff 0 -> baris log baru" "$(grep -c 'masih buntu' "$AP3/w/.aicrew/autopilot.log")" 2
stuck79; echo "changed" > "$AP3/w/docs/WORKFLOW.md"; again79 >/dev/null; rc=$?
ok "buntu #79: WORKFLOW.md berubah -> putaran jalan (bukan exit 5)" "$([ "$rc" != 5 ] && echo jalan || echo diam)" jalan
stuck79; echo '{"permissions":{"allow":["Bash(x)"]}}' > "$AP3/w/.claude/settings.json"; again79 >/dev/null; rc=$?
ok "buntu #79: .claude/settings.json berubah -> putaran jalan" "$([ "$rc" != 5 ] && echo jalan || echo diam)" jalan
stuck79; echo '{}' > "$AP3/w/.claude/settings.local.json"; again79 >/dev/null; rc=$?
ok "buntu #79: .claude/settings.local.json muncul -> putaran jalan" "$([ "$rc" != 5 ] && echo jalan || echo diam)" jalan
stuck79; echo '{}' > "$AP3/home/.claude/settings.json"; again79 >/dev/null; rc=$?
ok "buntu #79: ~/.claude/settings.json muncul -> putaran jalan" "$([ "$rc" != 5 ] && echo jalan || echo diam)" jalan
stuck79; again79 >/dev/null; ok "buntu #79: berkas settings tidak ada -> tanpa galat 'No such file' di keluaran" "$(grep -c 'No such file' "$AP3/out")" 0
echo '{"x":1}' > "$AP3/w/.claude/settings.local.json"; AP3ENV="HOME=$AP3/home" ap3 "$AP3OPEN" $'noop\nnoop\nnoop\nnoop' --stuck 3 >/dev/null
echo '{"x":2}' > "$AP3/w/.claude/settings.local.json"; again79 >/dev/null; rc=$?
ok "buntu #79: perubahan di luar bagian permissions (kunci lain) tidak mengubah sidik jari -> tetap exit 5" "$rc" 5
echo '{"x":2,"permissions":{"allow":["Bash(y)"]}}' > "$AP3/w/.claude/settings.local.json"; again79 >/dev/null; rc=$?
ok "buntu #79: permissions berubah -> putaran jalan" "$([ "$rc" != 5 ] && echo jalan || echo diam)" jalan
rm -f "$AP3/home/.claude/settings.json" "$AP3/w/.claude/settings.local.json"
for k in '--retry-stuck' '15 minutes' 'WORKFLOW.md'; do grep 'restarted while still stuck (5)' "$root/README.md" | grep -qF -- "$k"; ok "README (#79): paragraf exit 5 menyebut $k" $? 0; done


# 3c-9. runner-check.sh (#81): alat yang hilang di mesin, dari log tes dan workflow
RC="$tmp/rc"; mkdir -p "$RC/bin" "$RC/wf/.github/workflows"
for t in bash grep sort tr sed awk cat; do ln -sf "$(command -v $t)" "$RC/bin/$t"; done
printf 'ok a\nSKIP: yq not installed\nSKIP: jq tidak terpasang\n' > "$RC/test.log"
printf 'jobs:\n  b:\n    steps:\n      - uses: actions/checkout@v4\n      - run: make test && docker compose up\n' > "$RC/wf/.github/workflows/ci.yml"
rc() { (cd "$RC/wf" && PATH="$RC/bin" bash "$root/scripts/runner-check.sh" "$@" 2>&1); }
ln -sf /usr/bin/true "$RC/bin/yq"; ln -sf /usr/bin/true "$RC/bin/jq"; ln -sf /usr/bin/true "$RC/bin/make"; ln -sf /usr/bin/true "$RC/bin/docker"
rc "$RC/test.log" >/dev/null; ok "runner-check: semua alat ada -> exit 0" $? 0
ok "runner-check: lengkap tidak mencetak apa pun" "$(rc "$RC/test.log")" ''
rm "$RC/bin/yq"
out="$(rc "$RC/test.log")"; st=$?
ok "runner-check: yq hilang dari log -> tercetak" "$(grep -cx yq <<<"$out")" 1
rc "$RC/test.log" >/dev/null; ok "runner-check: ada yang hilang -> exit 1" $? 1
rm "$RC/bin/make"
ok "runner-check: make hilang dari workflow tanpa log -> tercetak" "$(rc | grep -cx make)" 1
ok "runner-check: alat tak terpakai (curl) tidak dilaporkan" "$(rc "$RC/test.log" | grep -cx curl)" 0
rc --bogus >/dev/null; ok "runner-check: opsi salah -> exit 64" $? 64
rc /nonexistent.log >/dev/null; ok "runner-check: berkas log tak ada -> exit 64" $? 64

# 3c-10. mode merge (#97): satu helper dipakai preflight.sh dan install-permissions.sh; pembungkus, kunci di tengah baris, huruf besar-kecil
mkdir -p "$tmp/mm/w/docs" "$tmp/mm/h"; git init -q "$tmp/mm/w"
mm_ip() { printf '%s\n' "$1" > "$tmp/mm/w/docs/WORKFLOW.md"; echo '{}' > "$tmp/mm/s.json"; (cd "$tmp/mm/w" && env -u AICREW_MERGE_MODE bash "$root/scripts/install-permissions.sh" "$tmp/mm/s.json" >/dev/null 2>&1); jq -e '.permissions.allow|index("Bash(gh pr merge:*)")!=null' "$tmp/mm/s.json" >/dev/null 2>&1 && echo agent-after-qa || echo owner; }
mm_pf() { printf '%s\n' "$1" > "$tmp/mm/w/docs/WORKFLOW.md"; rm -rf "$tmp/mm/w/.claude"; (cd "$tmp/mm/w" && env -u AICREW_MERGE_MODE HOME="$tmp/mm/h" GH_REPO=o/r PATH="$CL/bin:$PATH" DBM=true bash "$root/scripts/preflight.sh" github 2>&1 | grep -c '^AWAS.*agent-after-qa.*gh pr merge' || true) | sed 's/^1$/agent-after-qa/; s/^0$/owner/'; }
while IFS='|' read -r label line want; do
  ok "mode merge (#97) install-permissions: $label" "$(mm_ip "$line")" "$want"
  ok "mode merge (#97) preflight: $label" "$(mm_pf "$line")" "$want"
done <<'MMEOF'
polos|- Merge PR to integration branch: agent-after-qa.|agent-after-qa
backtick|- Merge PR to integration branch: `agent-after-qa`|agent-after-qa
tebal|- Merge PR to integration branch: **agent-after-qa**|agent-after-qa
tengah baris|Rilis dijaga. Merge PR to integration branch: `agent-after-qa`; sisanya prosa.|agent-after-qa
huruf besar|- Merge PR to integration branch: Agent-After-QA|agent-after-qa
alias usang kapital|- Merge PR ke cabang integrasi: Agen-Setelah-QA.|agent-after-qa
owner berbungkus|- Merge PR to integration branch: **`owner`**|owner
kosong|- Prosa tanpa kunci.|owner
MMEOF
mmv() { printf '%b' "$1" > "$tmp/mm/v.md"; bash -c 'source "$1/scripts/lib/merge-mode.sh"; merge_mode "$2"' _ "$root" "$tmp/mm/v.md" | tr -d '\n'; }
ok "mode merge (#97): baris templat asli (placeholder {{owner | agent-after-qa}}) -> owner" "$(mmv "$(grep -h 'Merge PR to integration branch' "$root/templates/WORKFLOW.md" | head -1)\n")" owner
ok "mode merge (#97): prosa yang mengutip kunci sebelum baris nilai asli owner -> owner (gagal ke arah ketat)" "$(mmv 'Kunci `Merge PR to integration branch:` agent-after-qa dipakai bila ada QA.\n- Merge PR to integration branch: owner\n')" owner
ok "mode merge (#97): dua nilai berbeda -> owner (salah konfigurasi)" "$(mmv '- Merge PR to integration branch: agent-after-qa\nContoh: Merge PR to integration branch: owner\n')" owner
ok "mode merge (#97): nilai sama dua kali -> agent-after-qa" "$(mmv '- Merge PR to integration branch: agent-after-qa\nUlang: Merge PR to integration branch: `agent-after-qa`\n')" agent-after-qa
mkdir -p "$tmp/mm/single/scripts" "$tmp/mm/single/templates"; cp "$root/scripts/install-permissions.sh" "$tmp/mm/single/scripts/"; cp "$root/templates/autopilot-permissions.json" "$tmp/mm/single/templates/"; echo '{}' > "$tmp/mm/s2.json"
err="$(cd "$tmp/mm/w" && AICREW_MERGE_MODE=Agent-After-QA bash "$tmp/mm/single/scripts/install-permissions.sh" "$tmp/mm/s2.json" 2>&1 >/dev/null)"
ok "mode merge (#97): salinan skrip tunggal (tanpa helper) menormalkan env dan memperingatkan di stderr" "$(jq -e '.permissions.allow|index("Bash(gh pr merge:*)")' "$tmp/mm/s2.json" >/dev/null && echo terpasang || echo hilang)|$(grep -c 'merge-mode' <<<"$err")" 'terpasang|1'
rm -rf "$tmp/mm/w/.claude"; printf '%s\n' '- Merge PR to integration branch: owner' > "$tmp/mm/w/docs/WORKFLOW.md"
ok "mode merge (#97): env AICREW_MERGE_MODE menang atas WORKFLOW" "$(bash -c 'source "$1/scripts/lib/merge-mode.sh"; merge_mode "$2"' _ "$root" "$tmp/mm/w/docs/WORKFLOW.md" | tr -d '\n')|$(AICREW_MERGE_MODE=agent-after-qa bash -c 'source "$1/scripts/lib/merge-mode.sh"; merge_mode "$2"' _ "$root" "$tmp/mm/w/docs/WORKFLOW.md" | tr -d '\n')" 'owner|agent-after-qa'

# 3c-11. gerbang: vonis dan waiver hanya dari komentar OWNER/MEMBER/COLLABORATOR (#99)
for a in OWNER MEMBER COLLABORATOR; do qg ASSOC=$a COMM='Laporan qa: lulus Commit: abc1234' >/dev/null; ok "gerbang penulis (#99): vonis dari $a diterima" $? 0; done
for a in NONE CONTRIBUTOR FIRST_TIMER FIRST_TIME_CONTRIBUTOR MANNEQUIN owner ''; do qg ASSOC="$a" COMM='Laporan qa: lulus Commit: abc1234' >/dev/null; ok "gerbang penulis (#99): vonis dari '$a' ditolak" $? 1; done
qg ASSOC='["OWNER"]' COMM='Laporan qa: lulus Commit: abc1234' >/dev/null; ok "gerbang penulis (#99): authorAssociation berupa array ditolak" $? 1
qg ASSOC=- COMM='Laporan qa: lulus Commit: abc1234' >/dev/null; ok "gerbang penulis (#99): tanpa authorAssociation -> ditolak (gagal tertutup)" $? 1
qg ASSOC=NONE COMM='Laporan qa: lulus Commit: abc1234' ASSOC2=OWNER COMM2='Laporan qa: lulus Commit: abc1234' >/dev/null; ok "gerbang penulis (#99): komentar tak tepercaya diabaikan, yang tepercaya cukup" $? 0
qg ASSOC=OWNER COMM='Laporan qa: lulus Commit: abc1234' ASSOC2=NONE COMM2='Laporan qa: gagal Commit: abc1234' >/dev/null; ok "gerbang penulis (#99): 'gagal' dari orang luar tidak membatalkan lulus tepercaya" $? 0
qg ASSOC=OWNER COMM='Laporan qa: lulus Commit: abc1234' ASSOC2=OWNER COMM2='Laporan qa: gagal Commit: abc1234' >/dev/null; ok "gerbang penulis (#99): 'gagal' tepercaya tetap menang" $? 1
qg ISSL=needs-security ASSOC=NONE COMM='Laporan security: lulus Commit: abc1234' ASSOC2=OWNER COMM2='Laporan qa: lulus Commit: abc1234' >/dev/null; ok "gerbang penulis (#99): security lulus dari orang luar ditolak" $? 1
WV='Pengecualian disetujui owner (perf): alasan uji (Commit: abc1234)'
qg ISSL=needs-perf ASSOC=OWNER COMM="$WV" ASSOC2=OWNER COMM2='Laporan qa: lulus Commit: abc1234' >/dev/null; ok "gerbang penulis (#99): waiver perf dari OWNER diterima" $? 0
qg ISSL=needs-perf ASSOC=NONE COMM="$WV" ASSOC2=OWNER COMM2='Laporan qa: lulus Commit: abc1234' >/dev/null; ok "gerbang penulis (#99): waiver perf dari orang luar ditolak" $? 1
grep -qF 'COLLABORATOR' "$root/README.md"; ok "README (#99): menyebut komentar tepercaya" $? 0

# 3c-12. ci-classify.sh (#80): kegagalan infrastruktur CI (billing, tanpa runner) dibedakan dari kegagalan kode
CC="$tmp/cc"; mkdir -p "$CC"
cc() { printf '%s' "$1" | bash "$root/scripts/ci-classify.sh" --json - 2>"$CC/err"; }
cc_run() { jq -nc --arg c "$1" --arg m "$2" --argjson r "$3" --arg s "$4" --arg e "$5" \
  '{name:"j",status:"completed",conclusion:$c,started_at:$s,completed_at:$e,runner_id:$r,runner_name:(if $r==null then "" else "r1" end),output:{title:"",summary:$m}}'; }
T0=2026-01-01T00:00:00Z; T1=2026-01-01T00:00:02Z; T9=2026-01-01T00:02:00Z
BILL='The job was not started because recent account payments have failed or your spending limit needs to be increased.'
mkjson() { jq -nc --argjson a "[$(IFS=,; echo "$*")]" '{total_count:($a|length),check_runs:$a}'; }
out="$(cc "$(mkjson "$(cc_run failure "$BILL" null $T0 $T1)")")"; st=$?
ok "ci-classify (#80): pesan billing -> infrastructure, exit 0" "$st|$(head -1 <<<"$out")" '0|infrastructure'
ok "ci-classify (#80): baris owner-action memuat anotasi" "$(grep -c '^owner-action: CI cannot start: .*spending limit.*\. Fix account/runner; waiting\.$' <<<"$out")" 1
ok "ci-classify (#80): tanpa runner dan < 5 s -> infrastructure" "$(cc "$(mkjson "$(cc_run failure 'Process completed' null $T0 $T1)")" | head -1)" infrastructure
ok "ci-classify (#80): runner ada, gagal cepat -> code" "$(cc "$(mkjson "$(cc_run failure 'lint failed' 7 $T0 $T1)")" | head -1)" code
ok "ci-classify (#80): tanpa runner tapi lama (>= 5 s) -> code" "$(cc "$(mkjson "$(cc_run failure 'boom' null $T0 $T9)")" | head -1)" code
ok "ci-classify (#80): campuran gagal kode + infra -> code" "$(cc "$(mkjson "$(cc_run failure "$BILL" null $T0 $T1)" "$(cc_run failure 'tests failed' 7 $T0 $T9)")" | head -1)" code
ok "ci-classify (#80): kode tidak mencetak owner-action" "$(cc "$(mkjson "$(cc_run failure 'x' 7 $T0 $T9)")" | grep -c '^owner-action')" 0
ok "ci-classify (#80): belum selesai -> pending" "$(cc '{"check_runs":[{"name":"j","status":"in_progress","conclusion":null}]}' | head -1)" pending
ok "ci-classify (#80): anotasi dari array annotations dikenali" "$(cc "$(jq -nc --arg m "$BILL" '{check_runs:[{status:"completed",conclusion:"failure",annotations:[{message:$m}]}]}')" | head -1)" infrastructure
ok "ci-classify (#80): kata 'billing' di log tes yang gagal tetap code" "$(cc "$(mkjson "$(cc_run failure 'FAIL TestBillingInvoice: billing total mismatch' 7 $T0 $T9)")" | head -1)" code
ok "ci-classify (#80): 'billing' tanpa runner tapi lama tetap code" "$(cc "$(mkjson "$(cc_run failure 'billing module panic' null $T0 $T9)")" | head -1)" code
cc 'bukan json {' >"$CC/o"; st=$?
ok "ci-classify (#80): JSON rusak -> exit non-nol, tanpa 'infrastructure' (fail-closed)" "$([ $st != 0 ] && echo nonzero)|$(grep -c infrastructure "$CC/o")" 'nonzero|0'
cc '{"foo":1}' >"$CC/o"; st=$?
ok "ci-classify (#80): JSON tanpa check_runs -> exit non-nol" "$([ $st != 0 ] && echo nonzero)|$(grep -c infrastructure "$CC/o")" 'nonzero|0'
bash "$root/scripts/ci-classify.sh" --bogus </dev/null >/dev/null 2>&1; ok "ci-classify (#80): opsi salah -> exit 64" $? 64
printf '%s' "$(mkjson "$(cc_run failure "$BILL" null $T0 $T1)")" | bash "$root/scripts/ci-classify.sh" | head -1 | grep -qx infrastructure; ok "ci-classify (#80): stdin tanpa opsi" $? 0
for k in 'ci-classify.sh' 'infrastructure'; do grep -qF -- "$k" "$root/skills/orchestrate/SKILL.md"; ok "orchestrate (#80): menyebut $k" $? 0; grep -qF -- "$k" "$root/README.md"; ok "README (#80): menyebut $k" $? 0; done

# 3c-13. satu issue satu cabang (#78): resume.sh resolve per nomor issue, worktree-for-issue.sh menolak di samping kerja belum aman, cleanup melaporkan worktree bersufiks
echo '[{"number":10,"state":"OPEN","labels":[{"name":"in-progress"}]},{"number":11,"state":"OPEN","labels":[{"name":"in-progress"}]},{"number":12,"state":"OPEN","labels":[{"name":"in-progress"}]},{"number":13,"state":"OPEN","labels":[{"name":"in-progress"}]},{"number":1,"state":"OPEN","labels":[{"name":"in-progress"}]}]' > "$F/issues.json"
echo '[{"number":30,"state":"MERGED","head":"issue-10-r2","headRefName":"issue-10-r2"},{"number":31,"state":"OPEN","head":"issue-11-r3","headRefName":"issue-11-r3"},{"number":32,"state":"OPEN","head":"issue-100","headRefName":"issue-100"}]' > "$F/pr.json"
git init -q "$tmp/rs2" && cd "$tmp/rs2" && git commit -q --allow-empty -m x && git branch issue-12-r2
export FAKE="$F"; got="$(PATH="$tmp/bin:$PATH" bash $root/scripts/resume.sh | cut -f1,2,3 | tr '\t\n' ':;')"
ok "resume #78: PR dari issue-N-<sufiks> dan cabang bersufiks ditemukan lewat nomor issue (issue-100 tidak ikut issue-10/1)" "$got" "10:finish-merge:PR #30;11:continue-pr:PR #31;12:check-branch:issue-12-r2 tanpa PR;13:requeue:tanpa cabang atau PR;1:requeue:tanpa cabang atau PR;"
rm -f "$F/pr.json"; cd "$root" || exit 1
WF="$tmp/wf"; rm -rf "$WF"; mkdir -p "$WF"; git init -q --bare "$WF/remote.git"; git clone -q "$WF/remote.git" "$WF/w" 2>/dev/null
WG() { git -C "$WF/w" "$@"; }; WG checkout -q -b main; WG commit -q --allow-empty -m base; WG push -q -u origin main
for b in issue-22-r2 issue-23 issue-24-r3 issue-240; do WG branch "$b" main; done
WG worktree add -q "$WF/w-wt-22-r2" issue-22-r2; WG worktree add -q "$WF/w-wt-23" issue-23; WG worktree add -q "$WF/w-wt-24-r3" issue-24-r3; WG worktree add -q "$WF/w-wt-240" issue-240
echo x > "$WF/w-wt-23/f.txt"
git -C "$WF/w-wt-24-r3" commit -q --allow-empty -m wip
WT() { (cd "$WF/w" && bash "$root/scripts/worktree-for-issue.sh" "$@" 2>"$WF/err"); }
out="$(WT 21)"; ok "worktree-for-issue: tanpa jejak -> exit 0 dan mencetak issue-21 kanonik" "$?|$(grep -c '^canonical.issue-21$' <<<"$out")" '0|1'
out="$(WT 22)"; ok "worktree-for-issue: worktree bersufiks bersih dan terdorong -> exit 0, terdaftar" "$?|$(grep -c 'issue-22-r2' <<<"$out")|$(grep -c '^canonical.issue-22$' <<<"$out")" '0|1|1'
WT 23 >/dev/null; ok "worktree-for-issue: perubahan belum di-commit -> exit 1, pesan menyebut path" "$?|$(grep -c 'uncommitted.*w-wt-23' "$WF/err")" '1|1'
WT 24 >/dev/null; ok "worktree-for-issue: commit belum terdorong -> exit 1, pesan menyebut unpushed" "$?|$(grep -c 'unpushed.*w-wt-24-r3' "$WF/err")" '1|1'
WT 2 >/dev/null; ok "worktree-for-issue: nomor 2 tidak cocok dengan issue-23/24/240 -> exit 0" $? 0
WT x >/dev/null 2>&1; ok "worktree-for-issue: argumen bukan angka -> exit 64" $? 64
grep -q 'worktree-for-issue.sh' skills/orchestrate/SKILL.md; ok "orchestrate SKILL.md menyebut worktree-for-issue.sh" $? 0
# cleanup: worktree bersufiks milik orkestrator, ter-merge dan bersih, dilaporkan layak dihapus
G() { git -C "$CL/w" "$@"; }   # G didefinisi ulang oleh bagian lain; MK memakainya
MK; G checkout -q -b issue-9-r2 main; echo nine > "$CL/w/nine.txt"; G add -A; G commit -q -m nine; G checkout -q main; G merge -q --no-ff issue-9-r2 -m "merge nine"; G push -q origin main; G worktree add -q "$CL/w-wt-9-r2" issue-9-r2
ok "cleanup #78: worktree issue-9-r2 ter-merge dan bersih -> hapus (bersufiks ikut --issue 9)" "$(CLN --no-fetch --issue 9 | cut -f1,2,5 | grep -c '^worktree.w-wt-9-r2.hapus$')" 1
echo dirty > "$CL/w-wt-9-r2/d.txt"; ok "cleanup #78: worktree bersufiks kotor -> lewati:kotor" "$(CLN --no-fetch --issue 9 | cut -f1,2,5 | grep -c '^worktree.w-wt-9-r2.lewati:kotor$')" 1

# 3c-16. preflight (#107): alur integrasi (mode agent-after-qa) menuntut aturan git merge dan git rebase
mkdir -p "$tmp/pi/h" "$tmp/pi/r/.claude"; git init -q "$tmp/pi/r"
pfi() { (cd "$tmp/pi/r" && HOME="$tmp/pi/h" AICREW_MERGE_MODE="$1" bash "$root/scripts/preflight.sh" 2>&1); }
printf '{"permissions":{"allow":["Bash(git worktree:*)","Bash(git commit:*)","Bash(git push:*)"]}}' > "$tmp/pi/r/.claude/settings.local.json"
ok "preflight (#107): agent-after-qa tanpa merge/rebase -> AWAS menyebut kedua aturan" "$(pfi agent-after-qa | grep '^AWAS.*izin subagen' | grep -c 'Bash(git merge:\*).*Bash(git rebase:\*)')" 1
ok "preflight (#107): mode owner tidak menuntut merge/rebase" "$(pfi owner | grep -c '^ok.*izin subagen')" 1
printf '{"permissions":{"allow":["Bash(git worktree:*)","Bash(git commit:*)","Bash(git push:*)","Bash(git merge:*)"]}}' > "$tmp/pi/r/.claude/settings.local.json"
ok "preflight (#107): hanya rebase yang hilang -> disebut, merge tidak" "$(pfi agent-after-qa | grep '^AWAS.*izin subagen' | grep -c 'Bash(git rebase:\*)')|$(pfi agent-after-qa | grep '^AWAS.*izin subagen' | grep -c 'Bash(git merge:')" '1|0'
printf '{"permissions":{"allow":["Bash(git:*)"]}}' > "$tmp/pi/r/.claude/settings.local.json"
ok "preflight (#107): Bash(git:*) mencukupi" "$(pfi agent-after-qa | grep -c '^ok.*izin subagen')" 1
grep -q 'Bash(git rebase:\*)' "$root/templates/autopilot-permissions.json"; ok "template izin autopilot memuat git rebase (#107)" $? 0

# 3c-15. label and board bookkeeping (#111): integrated.sh <pr> <issue> relabels and verifies, --sync mirrors PR-closed cards, scripts are executable
echo '{"labels":[{"name":"integrated"}]}' > "$MI/fx/repos_o_r_issues_11"; : > "$MI/fx/calls"
MIPR 7 '"2026-11-01T00:00:00Z"' "$X1" "$X1" integrasi; printf -- '- Cabang integrasi: integrasi\n' > "$MI/w/docs/WORKFLOW.md"
out="$(TI 7 11)"; rc=$?; ok "integrated #111: <pr> <issue> -> exit 0, label added, in-progress/in-review removed" "$rc|$(grep -c 'POST repos/o/r/issues/11/labels' "$MI/fx/calls")|$(grep -c 'DELETE repos/o/r/issues/11/labels/in-progress' "$MI/fx/calls")|$(grep -c 'DELETE repos/o/r/issues/11/labels/in-review' "$MI/fx/calls")" '0|1|1|1'
echo '{"labels":[{"name":"in-progress"},{"name":"integrated"}]}' > "$MI/fx/repos_o_r_issues_11"
out="$(TI 7 11)"; rc=$?; ok "integrated #111: issue still in-progress afterwards -> non-zero with message" "$rc|$(grep -c 'still has' <<<"$out")" '1|1'
echo '{"labels":[{"name":"in-review"}]}' > "$MI/fx/repos_o_r_issues_11"
out="$(TI 7 11)"; rc=$?; ok "integrated #111: integrated label missing afterwards -> non-zero with message" "$rc|$(grep -c 'integrated label' <<<"$out")" '1|1'
MIPR 8 null "$X1" "$X1" integrasi; : > "$MI/fx/calls"; out="$(TI 8 11)"; ok "integrated #111: PR not merged -> labels untouched" "$?|$(grep -c 'labels' "$MI/fx/calls")" '1|0'
mkdir -p "$tmp/bs2/docs" "$tmp/bsb2"; git init -q "$tmp/bs2"; cat > "$tmp/bsb2/gh" <<'EOF'
#!/usr/bin/env bash
echo "$*" >> "$FAKE/calls"
case "$*" in
  "repo view"*) echo o/r ;;
  "project view"*) echo PID ;;
  "project field-list"*) echo '{"fields":[{"name":"Status","id":"F1","options":[{"name":"In review","id":"O1"},{"name":"Done","id":"OD"}]}]}' ;;
  "project item-list"*) echo '{"items":[{"id":"I6","status":"In review","content":{"number":6,"type":"Issue"}},{"id":"I8","content":{"number":8,"type":"Issue"}},{"id":"I9","status":"Done","content":{"number":9,"type":"Issue"}}]}' ;;
  "issue list"*) echo '[{"number":6,"closedByPullRequestsReferences":[{"number":9}]},{"number":8,"closedByPullRequestsReferences":[{"number":10}]},{"number":9,"closedByPullRequestsReferences":[{"number":11}]}]' ;;
esac
EOF
chmod +x "$tmp/bsb2/gh"; export FAKE="$tmp/bs2"; : > "$FAKE/calls"; printf -- '- Kartu Done: agen-setelah-merge.\n' > "$tmp/bs2/docs/WORKFLOW.md"
(cd "$tmp/bs2" && PATH="$tmp/bsb2:$PATH" bash "$root/scripts/board.sh" o 3 --sync >/dev/null)
ok "board --sync #111: issue closed by a PR with no card status -> Done; In review and Done cards untouched" "$(grep 'item-edit' "$FAKE/calls" | grep -c 'I8.*OD')$(grep -c 'item-edit' "$FAKE/calls")" 11
ok "scripts #111: every tracked scripts/*.sh and scripts/lib/*.sh is mode 100755" "$(git -C "$root" ls-files -s scripts | awk '$1!="100755"' | wc -l | tr -d ' ')" 0

# 3c-14. autopilot single-instance lock (#115): second start refused (exit 6), stale lock taken over, lock released on exit and on signals
AP3OPEN='[{"number":1,"state":"OPEN","labels":[{"name":"role:qa"}]}]'
printf 'idle\n' > "$AP3FX/script"; rm -f "$AP3FX/n"; echo "$AP3OPEN" > "$AP3FX/issues.json"; rm -rf "$AP3/w/.aicrew"
(cd "$AP3/w" && exec env PATH="$AP3/bin:$PATH" AP3FX="$AP3FX" AICREW_CAFF=1 AICREW_CLAUDE=claude AICREW_TRANSCRIPT_DIR="$AP3/tr" AICREW_IDLE_LIMIT=100 AICREW_IDLE_POLL=1 perl -e '$SIG{INT}="DEFAULT"; exec @ARGV' bash "$root/scripts/autopilot.sh" --sleep 0 --stuck 79 >"$AP3/out1" 2>&1) &
apid=$!; /bin/sleep 3; cpid="$(pgrep -P "$apid" | head -1)"
lk="$AP3/w/.aicrew/autopilot.lock"
AP3KEEP=1 ap3 "$AP3OPEN" noop; rc=$?
ok "autopilot lock (#115): second start refused with exit 6 and the first pid" "$rc|$(grep -c "autopilot already running (pid $apid, started " "$AP3/out")" '6|1'
AP3KEEP=1 ap3 "$AP3OPEN" noop --retry-stuck; rc=$?
ok "autopilot lock (#115): --retry-stuck against a running instance refused with exit 6" "$rc|$(grep -c "autopilot already running (pid $apid" "$AP3/out")" '6|1'
ok "autopilot lock (#115): refused start leaves the first lock intact" "$(cut -d' ' -f1 "$lk" 2>/dev/null)" "$apid"
kill -INT "$cpid" "$apid" 2>/dev/null; wait "$apid" 2>/dev/null
ok "autopilot lock (#115): lock released after a signal (Ctrl-C)" "$([ -e "$lk" ] && echo present || echo gone)" gone
mkdir -p "$AP3/w/.aicrew"; echo "99999999 2020-01-01 00:00:00" > "$lk"; rm -f "$AP3FX/n"
AP3KEEP=1 ap3 "$AP3OPEN" close; rc=$?
ok "autopilot lock (#115): stale lock (dead pid) taken over, run completes" "$rc|$(cat "$AP3FX/n")" '0|1'
ok "autopilot lock (#115): lock released after normal exit" "$([ -e "$lk" ] && echo present || echo gone)" gone
ap3 "$AP3OPEN" close; rc=$?
ok "autopilot lock (#115): restart after a normal exit works" "$rc" 0

# 3c-18. gerbang membaca lewat REST dan tetap berjalan saat GraphQL habis (#113)
rg() { env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 "$@" PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi 2>&1; }
RS2=$'Laporan security: lulus\nCommit: abc1234'
rg ISSL=needs-security GQLFAIL=1 >/dev/null; ok "gerbang REST (#113): GraphQL habis, issue di kata kunci sensitif tanpa laporan -> ditolak" $? 1
out="$(rg ISSL=needs-security GQLFAIL=1 COMM="$RS2")"; rc=$?
ok "gerbang REST (#113): GraphQL habis, laporan lulus untuk head -> lulus dengan PERINGATAN" "$rc|$(grep -c '^PERINGATAN: GraphQL habis' <<<"$out")" '0|1'
rg GQLFAIL=1 TIMELINE=connected >/dev/null; ok "gerbang REST (#113): GraphQL habis + tautan sidebar tak terurai -> gagal tertutup" $? 1
out="$(rg GQLFAIL=1 TIMELINE=connected)"; ok "gerbang REST (#113): pesan tautan sidebar menyebut tunggu reset" "$(grep -c 'tautan sidebar' <<<"$out")" 1
rg GQLFAIL=1 TIMELINE='connected disconnected' >/dev/null; ok "gerbang REST (#113): tautan sidebar sudah dilepas -> lanjut" $? 0
rg GQLFAIL=1 TLFAIL=1 >/dev/null; ok "gerbang REST (#113): timeline tak terbaca saat GraphQL habis -> gagal tertutup" $? 1
rg ISSL_2=needs-security CLOSING=2 >/dev/null; ok "gerbang REST (#113): GraphQL tersedia, issue dari sidebar tetap diperiksa" $? 1
rg GQLERR=1 >/dev/null; ok "gerbang REST (#113): galat GraphQL selain batas -> gagal tertutup" $? 1
rg PRFAIL=1 >/dev/null; ok "gerbang REST (#113): PR tak terbaca lewat REST -> gagal" $? 1
rg COMMFAIL=1 >/dev/null; ok "gerbang REST (#113): komentar tak terbaca lewat REST -> gagal" $? 1
rg ISSFAIL=1 >/dev/null; ok "gerbang REST (#113): label issue tak terbaca lewat REST -> gagal" $? 1
rg DIFFFAIL=1 >/dev/null; ok "gerbang REST (#113): diff tak terbaca lewat REST -> gagal" $? 1
: > "$tmp/gcalls"; rg CALLS="$tmp/gcalls" CLOSING=2 >/dev/null
ok "gerbang REST (#113): satu-satunya gh pr view adalah closingIssuesReferences, tanpa gh pr diff atau gh issue view" "$(grep -c '^pr view' "$tmp/gcalls")|$(grep '^pr view' "$tmp/gcalls" | grep -vc closingIssuesReferences)|$(grep -c '^pr diff\|^issue view' "$tmp/gcalls")" '1|0|0'
for b in 'Fixes o/r#5' 'Closes https://github.com/o/r/issues/5' 'closes goeroeku/aicrew#5'; do rg GQLFAIL=1 BODY="$b" >/dev/null; ok "gerbang REST (#113): GraphQL habis + '$b' (lintas repo/URL) -> gagal tertutup" $? 1; done
rg GQLFAIL=1 BODY=$'Closes\t#5' ISSL_5=needs-security >/dev/null; ok "gerbang REST (#113): GraphQL habis + kata kunci lalu tab lalu #5 -> issue 5 diperiksa" $? 1
rg GQLFAIL=1 BODY=$'Closes\n#5' ISSL_5=needs-security >/dev/null; ok "gerbang REST (#113): GraphQL habis + #5 di baris berikutnya -> issue 5 diperiksa" $? 1
rg GQLFAIL=1 BODY='Refs #5' ISSL_5=needs-security >/dev/null; ok "gerbang REST (#113): GraphQL habis -> semua #N di badan diperiksa (lebih ketat, hanya dalam cadangan)" $? 1
rg BODY='Refs #5' ISSL_5=needs-security >/dev/null; ok "gerbang REST (#113): GraphQL tersedia -> 'Refs #5' tidak diperiksa seperti biasa" $? 0
: > "$tmp/gcalls2"; rg CALLS="$tmp/gcalls2" >/dev/null; ok "gerbang REST (#113): gh pr view memakai -R repo yang sama dengan bacaan REST" "$(grep '^pr view' "$tmp/gcalls2" | grep -c -- '-R o/r')" 1
out="$(rg PRFAIL=1 REST_REM=0)"; rc=$?
ok "gerbang REST (#113): REST habis -> gagal, batas REST dan jam reset disebut" "$rc|$(grep -c 'batas REST GitHub habis; reset 23:48:37 UTC' <<<"$out")" '1|1'
out="$(rg PRFAIL=1 REST_REM=3)"; ok "gerbang REST (#113): kegagalan REST biasa -> tanpa baris batas REST" "$(grep -c 'batas REST' <<<"$out")" 0
out="$(env BASE=integrasi PRSTATE=open PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi --after 2>&1)"; rc=$?
ok "gerbang REST (#113): --after PR belum merged -> gagal" "$rc|$(grep -c 'belum MERGED' <<<"$out")" '1|1'
out="$(env BASE=integrasi PRSTATE=closed MERGECOMMIT=abc1234567 PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi --after 2>&1)"; ok "gerbang: --after PR merged -> ekspresi jq lolos di jq 1.7 (bukan 'belum MERGED'/syntax error)" "$(grep -cE 'belum MERGED|syntax error' <<<"$out")" 0
grep -qF 'GraphQL' "$root/README.md" && grep -qF 'closingIssuesReferences' "$root/README.md"; ok "README (#113): gerbang lewat REST, closingIssuesReferences dan cadangan saat GraphQL habis" $? 0

# 3c-17. autopilot x ci-classify (#80): infrastructure CI failure on the only open PR = waiting for the owner, no orchestrator round
AP3PR='[{"number":5,"head":"issue-1","headRefName":"issue-1","headRefOid":"abc1234","state":"OPEN","isDraft":false,"isCrossRepository":false}]'
BILL='The job was not started because recent account payments have failed or your spending limit needs to be increased.'
jq -nc --arg m "$BILL" '{total_count:1,check_runs:[{name:"j",status:"completed",conclusion:"failure",started_at:"2026-01-01T00:00:00Z",completed_at:"2026-01-01T00:00:02Z",runner_id:null,runner_name:"",output:{title:"",summary:$m}}]}' > "$AP3FX/checks.json"
AP3ENV="GH_REPO=o/r" ap3 "$AP3OPEN" noop $WO; rc=$?
ok "autopilot ci-infra (#80): infrastructure failure on the only open PR -> exit 3, no claude round" "$rc|$(cat "$AP3FX/n" 2>/dev/null || echo 0)" '3|0'
ok "autopilot ci-infra (#80): exactly one 'CI cannot start' owner-action line" "$(grep -c 'CI cannot start' "$AP3/w/.aicrew/owner-actions.md")" 1
jq -nc '{total_count:1,check_runs:[{name:"j",status:"completed",conclusion:"failure",started_at:"2026-01-01T00:00:00Z",completed_at:"2026-01-01T00:02:00Z",runner_id:7,runner_name:"r1",output:{title:"",summary:"tests failed"}}]}' > "$AP3FX/checks.json"
AP3ENV="GH_REPO=o/r" ap3 "$AP3OPEN" noop $WO; rc=$?
ok "autopilot ci-infra (#80): code failure -> behaviour unchanged (claude rounds run)" "$([ "$(cat "$AP3FX/n" 2>/dev/null || echo 0)" -ge 1 ] && echo ran)" ran
rm -f "$AP3FX/checks.json"
AP3ENV="GH_REPO=o/r" ap3 "$AP3OPEN" noop $WO; rc=$?
ok "autopilot ci-infra (#80): check-runs unreadable -> fail-closed, claude rounds run" "$([ "$(cat "$AP3FX/n" 2>/dev/null || echo 0)" -ge 1 ] && echo ran)" ran
AP3PR=""

# 3c-19. template izin: push langsung ke main/master ditolak, push cabang issue tetap diizinkan (#92)
for tgt in "origin main" "origin master" "-u origin main" "-u origin master" "origin HEAD:main" "origin HEAD:master" "origin refs/heads/main" "origin refs/heads/master"; do
  for v in "" "rtk "; do e="Bash(${v}git push $tgt:*)"; jq -e --arg d "$e" '.permissions.deny|index($d)!=null' "$root/templates/autopilot-permissions.json" >/dev/null; ok "template izin (#92): deny $e" $? 0; done
done
jq -e '.permissions.allow|index("Bash(git push:*)")!=null' "$root/templates/autopilot-permissions.json" >/dev/null; ok "template izin (#92): git push cabang issue tetap diizinkan" $? 0
mkdir -p "$tmp/dpm/.claude" "$tmp/dpm/docs"; git init -q "$tmp/dpm"; printf -- '- Merge PR ke cabang integrasi: owner.\n' > "$tmp/dpm/docs/WORKFLOW.md"
(cd "$tmp/dpm" && bash "$root/scripts/install-permissions.sh" "$tmp/dpm/s.json" >/dev/null 2>&1); jq -e '.permissions.deny|index("Bash(git push origin main:*)")!=null and index("Bash(rtk git push origin master:*)")!=null' "$tmp/dpm/s.json" >/dev/null; ok "install-permissions (#92): deny push main/master terpasang di settings" $? 0
grep -qF 'git push origin main' "$root/README.md"; ok "README (#92): menyebut deny push langsung ke main dan batasnya" $? 0

# 3c-20. gerbang --auto: hasil merge terhadap target terkini; tertinggal dari target dan CI hijau untuk head (#109)
tg() { env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 FILES_JSON='[{"filename":"src/a.go","status":"modified"}]' COMM='Laporan qa: lulus Commit: abc1234' "$@" PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi --auto 2>&1; }
OKRUN='{"name":"tests","status":"completed","conclusion":"success","started_at":"2026-01-01T00:00:00Z","completed_at":"2026-01-01T00:05:00Z"}'
tg >/dev/null; ok "gerbang target (#109): sejajar dengan target dan CI hijau -> lulus" $? 0
out="$(tg BEHIND=3)"; rc=$?; ok "gerbang target (#109): tertinggal 3 commit -> ditolak dengan jumlah dan petunjuk perbarui" "$rc|$(grep -c 'tertinggal 3 commit dari integrasi' <<<"$out")|$(grep -c 'perbarui cabang' <<<"$out")" '1|1|1'
tg COMPARE_FAIL=1 >/dev/null; ok "gerbang target (#109): compare tak terbaca -> gagal tertutup" $? 1
tg BEHIND=abc >/dev/null; ok "gerbang target (#109): behind_by bukan angka -> gagal tertutup" $? 1
out="$(tg CHECKRUNS='{"name":"tests","status":"completed","conclusion":"failure","started_at":"2026-01-01T00:00:00Z"}')"; rc=$?; ok "gerbang target (#109): CI gagal untuk head -> ditolak" "$rc|$(grep -c 'CI gagal' <<<"$out")" '1|1'
out="$(tg CHECKRUNS='{"name":"tests","status":"in_progress","conclusion":null,"started_at":"2026-01-01T00:00:00Z"}')"; rc=$?; ok "gerbang target (#109): CI belum selesai -> ditolak" "$rc|$(grep -c 'CI belum selesai' <<<"$out")" '1|1'
out="$(tg CHECKRUNS='{"name":"tests","status":"completed","conclusion":"failure","started_at":"2026-01-01T00:00:00Z","output":{"summary":"The job was not started because recent account payments have failed or your spending limit needs to be increased."}}')"; rc=$?; ok "gerbang target (#109): kegagalan infrastruktur -> ditolak, bukan vonis kode, tanpa jalan lolos" "$rc|$(grep -c 'infrastruktur' <<<"$out")|$(grep -c 'CI gagal untuk head' <<<"$out")" '1|1|0'
tg CHECKRUNS='{"name":"tests","status":"completed","conclusion":"skipped","started_at":"2026-01-01T00:00:00Z"}' >/dev/null; ok "gerbang target (#109): semua check dilewati (skipped) bukan hijau -> ditolak" $? 1
tg CHECKRUNS='{"name":"tests","status":"completed","conclusion":"failure","started_at":"2026-01-01T00:00:00Z"}
{"name":"tests","status":"completed","conclusion":"success","started_at":"2026-01-01T00:10:00Z"}' >/dev/null; ok "gerbang target (#109): re-run hijau menggantikan run gagal lama dengan nama sama -> lulus" $? 0
tg CHECKRUNS='{"name":"tests","status":"completed","conclusion":"success","started_at":"2026-01-01T00:00:00Z"}
{"name":"tests","status":"completed","conclusion":"failure","started_at":"2026-01-01T00:10:00Z"}' >/dev/null; ok "gerbang target (#109): run terbaru yang gagal menang atas hijau lama -> ditolak" $? 1
tg CHECKRUNS='{"name":"tests","status":"completed","conclusion":"success","started_at":"2026-01-01T00:00:00Z"}
{"name":"lint","status":"completed","conclusion":"action_required","started_at":"2026-01-01T00:00:00Z"}' >/dev/null; ok "gerbang target (#109): check action_required di samping yang hijau -> ditolak" $? 1
tg CHECKRUNS='{"name":"tests","status":"completed","conclusion":"success","started_at":"2026-01-01T00:00:00Z"}
{"name":"lint","status":"completed","conclusion":"stale","started_at":"2026-01-01T00:00:00Z"}' >/dev/null; ok "gerbang target (#109): check stale di samping yang hijau -> ditolak" $? 1
tg CHECKRUNS='{"name":"tests","status":"completed","conclusion":"success","started_at":"2026-01-01T00:00:00Z"}
{"name":"lint","status":"completed","conclusion":"neutral","started_at":"2026-01-01T00:00:00Z"}' >/dev/null; ok "gerbang target (#109): neutral di samping yang hijau -> lulus" $? 0
tg CHECKRUNS='{"name":"tests","app":{"id":1},"status":"completed","conclusion":"failure","started_at":"2026-01-01T00:00:00Z"}
{"name":"tests","app":{"id":2},"status":"completed","conclusion":"success","started_at":"2026-01-01T00:10:00Z"}' >/dev/null; ok "gerbang target (#109): nama sama dari aplikasi lain tidak menyembunyikan kegagalan -> ditolak" $? 1
tg CHECKRUNS='{"name":"tests","status":"completed","conclusion":"success","started_at":"2026-01-01T00:00:00Z"}
{"name":"tests","status":"queued","conclusion":null,"started_at":null}' >/dev/null; ok "gerbang target (#109): run baru tanpa started_at (antre) dianggap terbaru -> ditolak" $? 1
tg CHECKRUNS='{"name":null,"status":"completed","conclusion":"success","started_at":"2026-01-01T00:00:00Z"}' >/dev/null; ok "gerbang target (#109): check-run tanpa nama -> ditolak" $? 1
out="$(tg RUNS_PENDING=1)"; rc=$?; ok "gerbang target (#109): workflow run untuk head belum selesai meski check yang terdaftar hijau -> ditolak" "$rc|$(grep -c 'CI belum selesai' <<<"$out")" '1|1'
tg RUNS_FAIL=1 >/dev/null; ok "gerbang target (#109): daftar workflow run tak terbaca -> gagal tertutup" $? 1
out="$(tg CHECKRUNS='' WORKFLOWS=2)"; rc=$?; ok "gerbang target (#109): tanpa check-run tetapi repo punya workflow -> ditolak 'CI belum mulai'" "$rc|$(grep -c 'CI belum mulai' <<<"$out")" '1|1'
tg CHECKRUNS='' WORKFLOWS=0 >/dev/null; ok "gerbang target (#109): tanpa check-run dan tanpa workflow (repo tanpa CI) -> lulus" $? 0
tg CHECKRUNS='' WORKFLOWS_FAIL=1 >/dev/null; ok "gerbang target (#109): daftar workflow tak terbaca -> gagal tertutup" $? 1
tg CHECKRUNS='' WORKFLOWS=abc >/dev/null; ok "gerbang target (#109): total workflow bukan angka -> gagal tertutup" $? 1
tg CHECKRUNS_FAIL=1 >/dev/null; ok "gerbang target (#109): check-run tak terbaca -> gagal tertutup" $? 1
tg BEHIND=2 FILES_JSON='[{"filename":"docs/a.md","status":"modified"}]' >/dev/null; ok "gerbang target (#109): PR dokumentasi saja dikecualikan (tertinggal)" $? 0
tg CHECKRUNS_FAIL=1 COMPARE_FAIL=1 FILES_JSON='[{"filename":"README.md","status":"modified"}]' >/dev/null; ok "gerbang target (#109): PR dokumentasi saja dikecualikan (CI dan compare)" $? 0
out="$(env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 BEHIND=4 PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi 2>&1)"; rc=$?; ok "gerbang target (#109): merge manual tertinggal -> tidak ditolak, hanya PERINGATAN" "$rc|$(grep -c '^PERINGATAN: PR tertinggal 4 commit dari integrasi' <<<"$out")" '0|1'
env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 COMPARE_FAIL=1 PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi >/dev/null 2>&1; ok "gerbang target (#109): merge manual dengan compare gagal -> tidak memblokir" $? 0
out="$(tg BEHIND=2 COMM='')"; ok "gerbang target (#109): pesan perbarui cabang muncul lebih dulu daripada tuntutan vonis QA" "$(grep -c 'tertinggal 2 commit' <<<"$out")|$(grep -c 'Laporan qa' <<<"$out")" '1|0'
out="$(tg BEHIND=1 BASE=lain)"; ok "gerbang target (#109): basis salah tetap ditolak lebih dulu" "$(grep -c '^GAGAL: basis' <<<"$out")" 1
grep -qF 'behind' "$root/README.md" && grep -qF 'skipped' "$root/README.md"; ok "README (#109): syarat tertinggal dan CI hijau, pengecualian dokumentasi" $? 0

# 3c-24. gerbang --auto: keputusan owner yang ditulis setelah vonis terakhir untuk head memblokir sampai diakui (#110)
dg() { env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 FILES_JSON='[{"filename":"src/a.go","status":"modified"}]' COMM='Laporan qa: lulus Commit: abc1234' COMM_AT=2026-01-01T12:00:00Z "$@" PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi --auto 2>&1; }
dg >/dev/null; ok "keputusan owner (#110): tanpa komentar baru -> lulus seperti biasa" $? 0
out="$(dg ICOMM='Constraint skema harus ditambah dalam bentuk lebih aman')"; rc=$?
ok "keputusan owner (#110): komentar owner di issue terkait setelah vonis -> ditolak dan teksnya dicetak" "$rc|$(grep -c 'Constraint skema harus ditambah' <<<"$out")|$(grep -c 'Decision applied' <<<"$out")" '1|1|1'
dg ICOMM='Ubah' ICOMM_AT=2026-01-01T06:00:00Z >/dev/null; ok "keputusan owner (#110): komentar lebih lama dari vonis -> lulus" $? 0
dg ICOMM='Ubah' ICOMM_ASSOC=NONE >/dev/null; ok "keputusan owner (#110): komentar dari orang luar diabaikan" $? 0
dg ICOMM='Ubah' ICOMM_ASSOC=COLLABORATOR >/dev/null; ok "keputusan owner (#110): komentar COLLABORATOR juga dihitung" $? 1
dg ICOMM='Ubah' COMM2='Decision applied: constraint sudah ditambah' COMM2_AT=2026-01-02T01:00:00Z >/dev/null; ok "keputusan owner (#110): 'Decision applied' dari penulis PR setelah keputusan -> lulus" $? 0
dg ICOMM='Ubah' COMM2='Decision applied: sudah' COMM2_AT=2026-01-02T01:00:00Z COMM2_LOGIN=orang-lain >/dev/null; ok "keputusan owner (#110): 'Decision applied' dari bukan penulis PR tidak menghapus" $? 1
dg ICOMM='Ubah' COMM2='Decision applied: sudah' COMM2_AT=2026-01-01T13:00:00Z >/dev/null; ok "keputusan owner (#110): 'Decision applied' lebih lama dari keputusan tidak menghapus" $? 1
dg ICOMM='owner-action: merge | gh pr merge 9 | siap' >/dev/null; ok "keputusan owner (#110): catatan owner-action mesin tidak memblokir" $? 0
dg ICOMM='terblokir: izin git merge ditolak' >/dev/null; ok "keputusan owner (#110): catatan berhenti orchestrator (terblokir:) memblokir sampai diakui" $? 1
dg ICOMM='Ubah' ICOMM_AT=2025-12-30T00:00:00Z >/dev/null; ok "keputusan owner (#110): komentar sebelum PR dibuat tidak memblokir" $? 0
dg COMM2='Tolong ganti nama fungsi' COMM2_AT=2026-01-02T00:00:00Z >/dev/null; ok "keputusan owner (#110): komentar owner di PR setelah vonis memblokir" $? 1
dg FILES_JSON='[{"filename":"docs/a.md","status":"modified"}]' COMM='' ICOMM='Ubah dokumen ini' ICOMM_AT=2026-01-01T00:00:00Z >/dev/null; ok "keputusan owner (#110): PR dokumentasi tanpa vonis memakai waktu PR dibuat sebagai batas" $? 1
dg ICOMM='Laporan qa: ubah X sebelum merge' >/dev/null; ok "keputusan owner (#110): awalan 'Laporan qa:' tanpa vonis sah untuk sebuah commit tidak lolos sebagai komentar mesin" $? 1
dg COMM2='Decision applied: tapi ganti Y' COMM2_AT=2026-01-02T00:00:00Z COMM2_LOGIN=orang-lain >/dev/null; ok "keputusan owner (#110): 'Decision applied:' dari bukan penulis PR dihitung sebagai komentar biasa (memblokir)" $? 1
dg ICOMM='owner-action: tolong ubah desainnya' >/dev/null; ok "keputusan owner (#110): owner-action tanpa bentuk terstruktur tiga bagian memblokir" $? 1
dg ICOMM='Pengecualian disetujui owner: ubah dulu' >/dev/null; ok "keputusan owner (#110): waiver tanpa bentuk sah memblokir" $? 1
dg ICOMM='Pengecualian disetujui owner (perf): angka tak relevan (Commit: abc1234)' >/dev/null; ok "keputusan owner (#110): waiver berbentuk sah tidak memblokir" $? 0
dg ICOMM='Ubah' ICOMM_AT=2025-12-31T01:00:00Z ICOMM_UPD=2026-01-02T00:00:00Z >/dev/null; ok "keputusan owner (#110): komentar lama yang DIEDIT setelah vonis dihitung (updated_at)" $? 1
dg ICOMM_FAIL=1 >/dev/null; ok "keputusan owner (#110): komentar issue tak terbaca -> gagal tertutup" $? 1
env BASE=integrasi BODY="Closes #1" HEAD=abc1234567 ICOMM='Ubah' PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi >/dev/null 2>&1; ok "keputusan owner (#110): merge manual oleh owner tidak diblokir" $? 0
grep -qF 'Decision applied' "$root/README.md"; ok "README (#110): keputusan owner setelah vonis dan 'Decision applied'" $? 0

# 3c-21. ketahanan delegasi Codex: probe, prompt dari issue, keputusan hasil (#112)
cx="$tmp/cx"; mkdir -p "$cx/ok" "$cx/nonet" "$cx/noauth" "$cx/badissue"
cxfake() { # dir ghauth curl issue
  printf '#!/bin/bash\nif [ "$1 $2" = "auth status" ]; then exit %s; fi\nif [ "$1 $2" = "issue view" ]; then if [ %s = 0 ]; then printf %%s "$ISSUE_JSON"; exit 0; fi; echo boom >&2; exit 1; fi\nexit 0\n' "$2" "$4" > "$1/gh"
  printf '#!/bin/bash\nexit %s\n' "$3" > "$1/curl"; chmod +x "$1/gh" "$1/curl"; }
cxfake "$cx/ok" 0 0 0; cxfake "$cx/nonet" 0 6 0; cxfake "$cx/noauth" 1 0 0; cxfake "$cx/badissue" 0 0 1
out="$(PATH="$cx/ok:$PATH" bash "$root/scripts/codex-probe.sh" 2>&1)"; ok "codex-probe (#112): jaringan dan auth baik -> codex-ready exit 0" "$?|$out" '0|codex-ready'
out="$(PATH="$cx/nonet:$PATH" bash "$root/scripts/codex-probe.sh" 2>&1)"; ok "codex-probe (#112): api.github.com tak terjangkau -> unavailable exit 1" "$?|$(grep -c '^codex-unavailable: .*api.github.com' <<<"$out")" '1|1'
out="$(PATH="$cx/noauth:$PATH" bash "$root/scripts/codex-probe.sh" 2>&1)"; ok "codex-probe (#112): gh auth gagal -> unavailable exit 1" "$?|$(grep -c '^codex-unavailable: .*auth' <<<"$out")" '1|1'
CXJ='{"title":"Do thing","body":"Body text\n- [ ] criterion one","comments":[{"authorAssociation":"OWNER","body":"owner note"},{"authorAssociation":"NONE","body":"stranger note"},{"authorAssociation":"COLLABORATOR","body":"collab note"}]}'
out="$(ISSUE_JSON="$CXJ" PATH="$cx/ok:$PATH" bash "$root/scripts/codex-prompt.sh" 7 2>&1)"; rc=$?
ok "codex-prompt (#112): memuat judul, isi, kriteria, komentar owner/collaborator; tanpa komentar asing" "$rc|$(grep -c 'Do thing' <<<"$out")|$(grep -c 'criterion one' <<<"$out")|$(grep -c 'owner note' <<<"$out")|$(grep -c 'collab note' <<<"$out")|$(grep -c 'stranger note' <<<"$out")" '0|1|1|1|1|0'
out="$(PATH="$cx/badissue:$PATH" bash "$root/scripts/codex-prompt.sh" 7 2>&1)"; ok "codex-prompt (#112): issue tak terbaca -> gagal dengan pesan" "$?|$(grep -c 'cannot read issue' <<<"$out")" '1|1'
bash "$root/scripts/codex-prompt.sh" >/dev/null 2>&1; ok "codex-prompt (#112): tanpa argumen -> gagal" $? 2
cxw="$tmp/cxw"; git init -q "$cxw"; git -C "$cxw" -c user.email=a@b -c user.name=a commit -q --allow-empty -m init
out="$(bash "$root/scripts/codex-result.sh" "$cxw" 2>&1)"; ok "codex-result (#112): diff kosong -> exit 1 dan pesan" "$?|$out" '1|codex unavailable: empty diff'
echo x > "$cxw/new.txt"; bash "$root/scripts/codex-result.sh" "$cxw" >/dev/null 2>&1; ok "codex-result (#112): berkas untracked -> exit 0" $? 0
git -C "$cxw" add new.txt; bash "$root/scripts/codex-result.sh" "$cxw" >/dev/null 2>&1; ok "codex-result (#112): perubahan staged -> exit 0" $? 0
bash "$root/scripts/codex-result.sh" "$tmp/nonexistent-wt" >/dev/null 2>&1; ok "codex-result (#112): worktree tak ada -> exit 1" $? 1
for f in codex-probe codex-prompt codex-result; do [ "$(git -C "$root" ls-files -s scripts/$f.sh | cut -c1-6)" = 100755 ]; ok "mode eksekusi (#112): scripts/$f.sh 100755" $? 0; done
grep -q 'codex-prompt.sh' "$root/skills/orchestrate/SKILL.md" && grep -q 'codex unavailable' "$root/skills/orchestrate/SKILL.md"; ok "orchestrate (#112): memuat alur probe/prompt/fallback" $? 0
grep -q 'codex-probe' "$root/README.md"; ok "README (#112): menyebut codex-probe" $? 0

# 3c-23. blocked items (#108): blocked-mark.sh marks once, blocked-list.sh lists, autopilot treats blocked as waiting on the owner (exit 3, never 5)
BM="$tmp/bm"; mkdir -p "$BM/bin"
cat > "$BM/bin/gh" <<'GHEOF'
#!/usr/bin/env bash
echo "$*" >> "$BM_LOG"
case "$1 $2" in
  "issue view") if [ -f "$BM_LOG.marked" ]; then echo blocked; fi; echo role:qa ;;
  "issue edit") : > "$BM_LOG.marked" ;;
  "issue list") cat "$BM_ISSUES" ;;
esac
exit 0
GHEOF
chmod +x "$BM/bin/gh"
bmk() { env PATH="$BM/bin:$PATH" BM_LOG="$BM/log" BM_ISSUES="$BM/issues.json" bash "$root/scripts/$1" "${@:2}"; }
rm -f "$BM/log" "$BM/log.marked"
bmk blocked-mark.sh 7 "QA failed on an owner question" >/dev/null; rc1=$?
bmk blocked-mark.sh 7 "QA failed on an owner question" >/dev/null; rc2=$?
ok "blocked-mark: marks once (second call is a no-op: one label edit, one comment)" "$rc1|$rc2|$(grep -c '^issue edit 7 --add-label blocked' "$BM/log")|$(grep -c '^issue comment 7 --body blocked: QA failed on an owner question' "$BM/log")" '0|0|1|1'
bmk blocked-mark.sh abc x >/dev/null 2>&1; ok "blocked-mark: non-numeric item -> usage error 64" $? 64
bmk blocked-mark.sh 7 >/dev/null 2>&1; ok "blocked-mark: missing reason -> usage error 64" $? 64
echo '[{"number":7,"labels":[{"name":"blocked"}],"comments":[{"body":"hello"},{"body":"blocked: old"},{"body":"blocked: needs a design call\nmore"}]},{"number":8,"labels":[{"name":"role:qa"}],"comments":[]},{"number":9,"labels":[{"name":"blocked"}],"comments":[]}]' > "$BM/issues.json"
ok "blocked-list: open blocked issues, one '#n<TAB>reason' per line (latest reason, '-' when none)" "$(bmk blocked-list.sh | tr '\t\n' '~|')" '#7~needs a design call|#9~-|'
B1='{"number":1,"state":"OPEN","labels":[{"name":"blocked"}],"body":"","comments":[{"body":"blocked: needs owner call"}]}'
ap3 "[$B1]" $'noop'; rc=$?
ok "autopilot: only blocked issue left -> exit 3 (waiting for owner), no round, blockers in log and owner-actions.md" "$rc|$(cat "$AP3FX/n" 2>/dev/null || echo 0)|$(grep -c 'blocked: #1:' "$AP3/w/.aicrew/autopilot.log")|$(grep -c 'blocked: needs owner call' "$AP3/w/.aicrew/owner-actions.md")" '3|0|1|1'
ap3 "[$B1,$(bj 2 needs-principal '')]" $'noop'; rc=$?
ok "autopilot: blocked + needs-principal only -> exit 3" "$rc" 3
ap3 "[$B1,$(bj 2 role:qa '')]" $'noop'; rc=$?
ok "autopilot: blocked plus a runnable issue -> still runs rounds (exit 2, not 3)" "$rc|$(cat "$AP3FX/n")" '2|3'
[ -x "$root/scripts/blocked-mark.sh" ] && [ -x "$root/scripts/blocked-list.sh" ]; ok "blocked scripts are executable" $? 0
grep -q 'blocked-mark.sh' "$root/skills/orchestrate/SKILL.md"; ok "orchestrate skill documents blocked-mark.sh" $? 0

# 3c-22. agent-created labels (preflight), owner-only criteria rule, blocked-note.sh (#111, #107)
mkdir -p "$tmp/bn/bin" "$tmp/bn/h" "$tmp/bn/r"; git init -q "$tmp/bn/r"
cat > "$tmp/bn/bin/gh" <<'EOS'
#!/usr/bin/env bash
echo "$*" >> "$FAKE/calls"
case "$*" in
  "auth status"*) exit 0 ;;
  *"/comments"*"-f body="*|*"/comments"*"-F body="*) exit 0 ;;
  *"/issues/"*"/comments"*) printf '%s' "${COMMENTS:-[]}" ;;
  *"/issues?state=open"*) printf '%s' "${LBL:-[]}" ;;
esac
exit 0
EOS
chmod +x "$tmp/bn/bin/gh"; export FAKE="$tmp/bn"; : > "$FAKE/calls"
lp() { (cd "$tmp/bn/r" && GH_REPO=o/r "$@" HOME="$tmp/bn/h" PATH="$tmp/bn/bin:$PATH" bash "$root/scripts/preflight.sh" github 2>&1); }
out="$(lp env LBL='[{"labels":[{"name":"integrated"},{"name":"role:qa"}]}]' AICREW_LABEL_INTEGRATED=done)"
ok "preflight labels (#111): label default sementara yang dikonfigurasi 'done' -> AWAS menyebut kedua nama" "$(grep '^AWAS.*label' <<<"$out" | grep -c "integrated.*done")" 1
out="$(lp env LBL='[{"labels":[{"name":"integrated"},{"name":"role:qa"}]}]')"
ok "preflight labels (#111): nama default dan role:* -> tanpa AWAS label" "$(grep -c '^AWAS.*label' <<<"$out")" 0
grep -qF 'label.sh' "$root/skills/orchestrate/SKILL.md" && grep -qiE 'never create labels' "$root/skills/orchestrate/SKILL.md"; ok "orchestrate (#111): aturan jangan membuat label, pakai label.sh" $? 0
grep -qF 'Refs #N' "$root/skills/orchestrate/SKILL.md" && grep -qF 'owner only' "$root/skills/orchestrate/SKILL.md"; ok "orchestrate (#111): kriteria 'owner only' -> Refs bukan Closes" $? 0
bnr() { env GH_REPO=o/r "$@" PATH="$tmp/bn/bin:$PATH" bash "$root/scripts/blocked-note.sh" 7 'git merge' 2>&1; }
: > "$FAKE/calls"; out="$(bnr COMMENTS='[]')"
ok "blocked-note (#107): tanpa komentar lama -> satu komentar blocked-by-permission: git merge" "$(grep -c 'api repos/o/r/issues/7/comments.*blocked-by-permission: git merge' "$FAKE/calls")" 1
ok "blocked-note (#107): mencetak baris settings" "$(grep -c 'Bash(git merge:\*)' <<<"$out")" 1
: > "$FAKE/calls"; out="$(bnr COMMENTS='[{"body":"blocked-by-permission: git merge"}]')"
ok "blocked-note (#107): komentar sama sudah ada -> tidak menulis ulang tetapi tetap cetak baris settings" "$(grep -c -e '-f body=' "$FAKE/calls")|$(grep -c 'Bash(git merge:\*)' <<<"$out")" '0|1'
: > "$FAKE/calls"; bnr COMMENTS='[{"body":"blocked-by-permission: git rebase"}]' >/dev/null
ok "blocked-note (#107): komentar untuk perintah lain tidak menghalangi" "$(grep -c -e '-f body=' "$FAKE/calls")" 1
[ -x "$root/scripts/blocked-note.sh" ]; ok "blocked-note (#107): berkas dapat dieksekusi" $? 0
grep -qF 'blocked-by-permission' "$root/skills/orchestrate/SKILL.md" && grep -qF 'blocked-by-permission' "$root/README.md"; ok "blocked-note (#107): terdokumentasi di SKILL dan README" $? 0

# 3c-25. Owner hold and scoped approval (#114).
# Add optional REST responses without changing the existing fake's defaults.
cp "$tmp/pmb/gh" "$tmp/pmb/gh-base"
cat > "$tmp/pmb/gh" <<'GHEOF'
#!/usr/bin/env bash
case "$*" in
  *"/pulls/"*"/files"*)
    if [ -n "${FILES_PAGE2:-}" ]; then
      [ -n "${FILES_FAIL:-}" ] && exit 1
      case "$*" in
        *"page=1") jq -nc '[range(100)|{filename:("src/f"+tostring+".go"),status:"modified"}]' ;;
        *"page=2") printf '%s\n' "$FILES_PAGE2" ;;
        *) echo '[]' ;;
      esac
      exit 0
    fi ;;
  "api repos/o/r/pulls/9")
    if [ -n "${HEAD_REF:-}" ]; then
      "$(dirname "$0")/gh-base" "$@" | jq --arg ref "$HEAD_REF" '.head.ref=$ref'
      exit $?
    fi ;;
  "api repos/o/r/issues/9/comments"*)
    if [ -n "${APPROVAL_JSON:-}" ]; then
      [ -n "${COMMFAIL:-}" ] && exit 1
      "$(dirname "$0")/gh-base" "$@" && printf '%s\n' "$APPROVAL_JSON"
      exit $?
    fi ;;
esac
exec "$(dirname "$0")/gh-base" "$@"
GHEOF
chmod +x "$tmp/pmb/gh"
OH_FILE='[{"filename":"tests/existing.sh","status":"modified"}]'
OH_APPROVAL='Owner approval (scope: test-change tests/existing.sh): Approved (Commit: deadbee)'
oha() { jq -nc --arg b "$1" --arg a "${2:-OWNER}" --arg u "${3:-2026-01-02T00:00:00Z}" '{body:$b,authorAssociation:$a,created_at:"2026-01-02T00:00:00Z",updated_at:$u,login:"aic",url:"approval"}'; }
ohg() { dg FILES_JSON="$OH_FILE" "$@"; }
out="$(ohg)"
rc=$?
ok "owner approval: modified test without approval fails and names path and exact form" "$rc|$(grep -c 'tests/existing.sh' <<<"$out")|$(grep -cF 'Owner approval (scope: test-change <path>[, <path>...]): <text> (Commit: <sha>)' <<<"$out")" '1|1|1'
ok "owner approval: refusal names approval cause" "$(grep -c 'Existing test changes require approval' <<<"$out")" 1
ohg APPROVAL_JSON="$(oha "$OH_APPROVAL")" >/dev/null
ok "owner approval: trusted unedited PR approval passes without Decision applied and SHA is informational" $? 0
ohg FILES_JSON='[{"filename":"tests/new.sh","status":"added"}]' >/dev/null
ok "owner approval: added tests need no approval" $? 0
ohg FILES_JSON='[{"filename":"tests/new.sh","previous_filename":"src/old.sh","status":"renamed"}]' >/dev/null
ok "owner approval: rename into test path counts" $? 1
ohg FILES_JSON='[{"filename":"src/new.sh","previous_filename":"tests/old.sh","status":"renamed"}]' >/dev/null
ok "owner approval: rename out of test path counts" $? 1
out="$(ohg APPROVAL_JSON="$(oha 'Introduction
OWNER APPROVAL (SCOPE: TEST-CHANGE tests/): Approved (COMMIT: deadbee)')")"; rc=$?
ok "owner approval: directory prefix, any line and case insensitive form is parsed, but a multi-line comment still needs Decision applied" "$rc|$(grep -c 'Existing test changes require approval' <<<"$out")|$(grep -c 'Decision applied:' <<<"$out")" '1|0|1'
ohg APPROVAL_JSON="$(oha "$OH_APPROVAL" OWNER 2026-01-03T00:00:00Z)" >/dev/null
ok "owner approval: edited approval ignored" $? 1
ohg ICOMM="$OH_APPROVAL" >/dev/null
ok "owner approval: linked issue approval ignored" $? 1
ohg APPROVAL_JSON="$(oha "$OH_APPROVAL" NONE)" >/dev/null
ok "owner approval: untrusted author ignored" $? 1
ohg APPROVAL_JSON="$(oha 'Owner approval (scope: test-change tests/other.sh): Approved (Commit: abc1234)')" >/dev/null
ok "owner approval: other file does not cover change" $? 1
for scope in 'test-change ' 'scope-extension tests/' 'waiver test-change tests/' 'test-change test'; do
  ohg APPROVAL_JSON="$(oha "Owner approval (scope: $scope): Approved (Commit: abc1234)")" >/dev/null
  ok "owner approval: non-covering scope '$scope' ignored" $? 1
done
for prefix in 'Laporan qa:' 'owner-action:' 'Decision applied:' 'blocked-by-permission:'; do
  ohg APPROVAL_JSON="$(oha "$prefix machine
$OH_APPROVAL")" >/dev/null
  ok "owner approval: machine prefix '$prefix' ignored" $? 1
done
for path in TEST/unit.go __tests__/a.js spec/a.rb testdata/a.json __snapshots__/a.snap e2e/a.js test_a.py tests.py a_test.go a.test.js a.spec.ts a_spec.rb SomeTest.java; do
  ohg FILES_JSON="$(jq -nc --arg p "$path" '[{filename:$p,status:"removed"}]')" >/dev/null
  ok "owner approval: existing test pattern $path" $? 1
done
ohg FILES_JSON='[{"filename":"tests/existing.sh","status":"modified"},{"filename":"spec/b.rb","status":"modified"}]' APPROVAL_JSON="$(oha "$OH_APPROVAL")" >/dev/null
ok "owner approval: every changed test needs coverage" $? 1
ohg FILES_JSON='[{"filename":"tests/existing.sh","status":"modified"},{"filename":"spec/b.rb","status":"modified"}]' APPROVAL_JSON="$(oha 'Owner approval (scope: test-change tests/existing.sh, spec/b.rb): Approved (Commit: abc1234)')" >/dev/null
ok "owner approval: comma list covers both files" $? 0
ohg FILES_PAGE2="$OH_FILE" >/dev/null
ok "owner approval: second page test requires approval" $? 1
ohg FILES_PAGE2="$OH_FILE" APPROVAL_JSON="$(oha "$OH_APPROVAL")" >/dev/null
ok "owner approval: second page approval passes" $? 0
for knob in FILES_FAIL COMMFAIL ICOMM_FAIL; do
  ohg "$knob=1" APPROVAL_JSON="$(oha "$OH_APPROVAL")" >/dev/null
  ok "owner approval: REST $knob fails closed" $? 1
done
for knob in PRL ISSL; do
  out="$(dg "$knob=owner-hold")"; rc=$?
  ok "owner hold: $knob blocks auto merge" "$rc" 1
  ok "owner hold: $knob refusal names hold cause" "$(grep -c owner-hold <<<"$out")" 1
  env BASE=integrasi BODY='Closes #1' "$knob=owner-hold" PATH="$tmp/pmb:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi >/dev/null 2>&1
  ok "owner hold: $knob permits manual merge" $? 0
done
dg BODY='' HEAD_REF=issue-7 ISSL_7=owner-hold >/dev/null
ok "owner hold: issue-N branch checked without linked issue" $? 1
dg BODY='' HEAD_REF=issue-7 ISSFAIL=1 >/dev/null
ok "owner hold: branch issue REST failure fails closed" $? 1
ap3 "[$(bj 1 owner-hold '')]" noop
ok "owner hold: all held issues exit 3 without a round" "$?|$(cat "$AP3FX/n" 2>/dev/null || echo 0)" '3|0'
ok "owner hold: separate owner release command in summary" "$(grep -cF 'gh issue edit 1 --remove-label owner-hold' "$AP3/w/.aicrew/owner-actions.md")" 1
ap3 "[$(bj 1 owner-hold ''),$(bj 2 needs-principal '')]" noop
ok "owner hold: mixed held and needs-principal exit 3" $? 3
ap3 "[$(bj 1 owner-hold ''),$(bj 2 role:qa "$(bl '- #1')")]" noop --wait 1 --wait-max 2
ok "owner hold: unsatisfied blocker waits for owner" $? 3
# Trace note calls directly, including repeat runs with the same state.
printf 'PS4="+ "\nset -x\n' > "$tmp/owner-trace.sh"
AP3ENV="BASH_ENV=$tmp/owner-trace.sh" ap3 "[$(bj 1 needs-principal ''),$(bj 2 needs-principal ''),$(bj 3 needs-principal '')]" noop
ok "owner summary: three questions create one file and one note call" "$?|$(find "$AP3/w/.aicrew" -name owner-actions.md | wc -l | tr -d ' ')|$(grep -cE '^\+ note ' "$AP3/out")" '3|1|1'
AP3KEEP=1 AP3ENV="BASH_ENV=$tmp/owner-trace.sh" ap3 "[$(bj 1 needs-principal ''),$(bj 2 needs-principal ''),$(bj 3 needs-principal '')]" noop
ok "owner summary: same state does not call note again" "$?|$(grep -cE '^\+ note ' "$AP3/out")" '3|0'
for cmd in 'gh' 'rtk gh'; do
  for flag in '--remove-label owner-hold' '--remove-label=owner-hold'; do
    jq -e --arg d "Bash($cmd issue edit * $flag*)" '.permissions.deny|index($d)!=null' "$root/templates/autopilot-permissions.json" >/dev/null
    ok "owner hold: permission denies $cmd $flag" $? 0
  done
done
# Only command positions count; the owner summary intentionally prints the release command.
executed="$(grep -En '(^|[;&|]|then|do)[[:space:]]*(rtk[[:space:]]+)?gh[[:space:]]+issue[[:space:]]+edit[[:space:]].*--remove-label[= ]owner-hold' "$root"/scripts/*.sh || true)"
ok "owner hold: no script executes label removal" "$executed" ''
for doc in README.md skills/orchestrate/SKILL.md; do
  for term in owner-hold 'Owner approval (scope:' scope-extension waiver owner-action: 'one note per state' 'no notifications'; do
    grep -qiF "$term" "$root/$doc"
    ok "owner documentation: $doc includes $term" $? 0
  done
done
for term in prefix 'flag order' 'bash -c' 'comma'; do
  grep -qiF "$term" "$root/README.md"
  ok "owner permissions: README explains $term limit" $? 0
done

# 3c-26. Review regressions for owner hold and scoped approval (#114).
review_start=$fails
out="$(ohg)"; rc=$?
ok "review: test refusal names cause" "$rc|$(grep -c 'Existing test changes require approval' <<<"$out")" '1|1'
out="$(dg PRL=owner-hold)"; rc=$?
ok "review: hold refusal names cause" "$rc|$(grep -c owner-hold <<<"$out")" '1|1'
out="$(ohg FILES_JSON='[{"filename":null,"status":"modified"}]')"; rc=$?
ok "review: invalid filename fails closed with evaluation cause" "$rc|$(grep -c 'could not be evaluated' <<<"$out")" '1|1'
# Generate large patches inside the fake, never in the test process environment.
cp "$tmp/pmb/gh" "$tmp/pmb/gh-review-base"
cat > "$tmp/pmb/gh" <<'GHEOF'
#!/usr/bin/env bash
case "$*" in
  *"/pulls/"*"/files"*)
    if [ -n "${LARGE_PATCH_PAGE:-}" ]; then
      jq -nc '[range(6)|{filename:("tests/f"+tostring+".sh"),status:"modified",patch:("x" * 204800)}]'
      exit $?
    fi ;;
esac
exec "$(dirname "$0")/gh-review-base" "$@"
GHEOF
chmod +x "$tmp/pmb/gh"
out="$(ohg LARGE_PATCH_PAGE=1)"; rc=$?
ok "review: large patches refuse uncovered tests with cause" "$rc|$(grep -c 'Existing test changes require approval' <<<"$out")" '1|1'
ohg LARGE_PATCH_PAGE=1 APPROVAL_JSON="$(oha 'Owner approval (scope: test-change tests/): Approved (Commit: deadbee)')" >/dev/null
ok "review: large patches allow covered tests" $? 0
ohg FILES_JSON='[{"filename":"app/(auth)/page.test.tsx","status":"modified"}]' APPROVAL_JSON="$(oha 'Owner approval (scope: test-change app/(auth)/page.test.tsx): Approved (Commit: deadbee)')" >/dev/null
ok "review: parentheses in approved path" $? 0
for path in tests/old.sh src/new.sh tests/ src/; do
  ohg FILES_JSON='[{"filename":"src/new.sh","previous_filename":"tests/old.sh","status":"renamed"}]' APPROVAL_JSON="$(oha "Owner approval (scope: test-change $path): Approved (Commit: deadbee)")" >/dev/null
  ok "review: rename covered by $path" $? 0
done
out="$(ohg FILES_JSON='[{"filename":"src/new.sh","previous_filename":"tests/old.sh","status":"renamed"}]')"; rc=$?
ok "review: uncovered rename names both paths" "$rc|$(grep -c 'src/new.sh' <<<"$out")|$(grep -c 'tests/old.sh' <<<"$out")" '1|1|1'
out="$(ohg APPROVAL_JSON="$(oha "$OH_APPROVAL
Use the safer implementation")")"; rc=$?
ok "review: multiline approval still requires decision acknowledgement" "$rc|$(grep -c 'Decision applied:' <<<"$out")" '1|1'
ohg APPROVAL_JSON="$(oha 'Owner approval (scope: test-change tests/): Approved')" >/dev/null
ok "review: approval without Commit needs no acknowledgement" $? 0
ohg APPROVAL_JSON="$(oha "$OH_APPROVAL")" >/dev/null
ok "review: single-line approval needs no acknowledgement" $? 0
ap3 "[$(bj 1 Owner-Hold '')]" noop
ok "review: mixed-case hold waits without a round" "$?|$(cat "$AP3FX/n" 2>/dev/null || echo 0)" '3|0'
ok "review: mixed-case hold appears in owner actions" "$(grep -cF 'gh issue edit 1 --remove-label owner-hold' "$AP3/w/.aicrew/owner-actions.md")" 1
ap3 "[$(bj 1 Owner-Hold ''),$(bj 2 role:qa "$(bl '- #1')")]" noop --wait 1 --wait-max 2
ok "review: mixed-case hold blocks dependent work while waiting" $? 3
mkdir -p "$tmp/rrh"; cat > "$tmp/rrh/gh" <<'GHEOF'
#!/bin/sh
case "$*" in "issue list"*) echo '[{"number":8,"title":"Held","state":"OPEN","labels":[{"name":"Owner-Hold"},{"name":"di-integrasi"}],"comments":[]}]';; "pr list"*) echo '[{"number":5,"state":"MERGED","baseRefName":"integ","comments":[{"body":"**Bukti selesai** ok"}]}]';; *) echo '{}';; esac
GHEOF
chmod +x "$tmp/rrh/gh"; rm -f "$tmp/rrh.md"
(cd "$tmp/rr" && PATH="$tmp/rrh:$PATH" bash "$root/scripts/release-report.sh" --out "$tmp/rrh.md" --test-cmd true >/dev/null 2>&1); rc=$?
ok "review: release refuses owner hold and names waiting issues" "$rc|$(grep -cF 'owner-hold issues waiting: #8' "$tmp/rrh.md")" '1|1'
cd "$root" || exit 1
echo "Review regression failures: $((fails-review_start))"

# 3c-27. blocked-list.sh reads blocked-by-permission: comments (#107)
echo '[{"number":1,"labels":[{"name":"blocked"}],"comments":[{"body":"blocked-by-permission: git merge"}]}]' > "$BM/issues.json"
ok "blocked-list (#107): only comment blocked-by-permission: git merge -> keeps prefix as reason" "$(bmk blocked-list.sh | tr '\t\n' '~|')" '#1~blocked-by-permission: git merge|'
echo '[{"number":2,"labels":[{"name":"blocked"}],"comments":[{"body":"blocked: needs a design call"},{"body":"blocked-by-permission: docker info"}]}]' > "$BM/issues.json"
ok "blocked-list (#107): blocked: followed by blocked-by-permission: -> later wins" "$(bmk blocked-list.sh | tr '\t\n' '~|')" '#2~blocked-by-permission: docker info|'
echo '[{"number":3,"labels":[{"name":"blocked"}],"comments":[{"body":"blocked-by-permission: git merge"},{"body":"blocked: waiting for owner"}]}]' > "$BM/issues.json"
ok "blocked-list (#107): blocked-by-permission: followed by blocked: -> later wins" "$(bmk blocked-list.sh | tr '\t\n' '~|')" '#3~waiting for owner|'
echo '[{"number":4,"labels":[{"name":"blocked"}],"comments":[{"body":"note: blocked-by-permission: git merge"},{"body":"also blocked: not at start"}]}]' > "$BM/issues.json"
ok "blocked-list (#107): comment not starting with prefix is ignored" "$(bmk blocked-list.sh | tr '\t\n' '~|')" '#4~-|'

# 3c-28. Test file that only adds lines (modified, additions > 0, deletions 0) needs no approval (#132).
REQ='Existing test changes require approval'
ohg FILES_JSON='[{"filename":"tests/existing.sh","status":"modified","additions":3,"deletions":0}]' >/dev/null
ok "test additions (#132): modified test with additions and deletions 0 passes without approval" $? 0
out="$(ohg FILES_JSON='[{"filename":"tests/existing.sh","status":"modified","additions":3,"deletions":1}]')"; rc=$?
ok "test additions (#132): modified test with deletions 1 requires approval" "$rc|$(grep -c "$REQ" <<<"$out")" '1|1'
out="$(ohg FILES_JSON='[{"filename":"src/new.sh","previous_filename":"tests/old.sh","status":"renamed","additions":3,"deletions":0}]')"; rc=$?
ok "test additions (#132): renamed test with deletions 0 still requires approval" "$rc|$(grep -c "$REQ" <<<"$out")" '1|1'
out="$(ohg FILES_JSON='[{"filename":"tests/existing.sh","status":"removed","additions":0,"deletions":4}]')"; rc=$?
ok "test additions (#132): removed test still requires approval" "$rc|$(grep -c "$REQ" <<<"$out")" '1|1'
out="$(ohg FILES_JSON='[{"filename":"tests/existing.sh","status":"modified","additions":3}]')"; rc=$?
ok "test additions (#132): modified test without deletions field fails closed" "$rc|$(grep -c "$REQ" <<<"$out")" '1|1'
out="$(ohg FILES_JSON='[{"filename":"tests/existing.sh","status":"modified","deletions":0}]')"; rc=$?
ok "test additions (#132): modified test without additions field fails closed" "$rc|$(grep -c "$REQ" <<<"$out")" '1|1'
out="$(ohg FILES_JSON='[{"filename":"tests/existing.sh","status":"modified","additions":3,"deletions":"0"}]')"; rc=$?
ok "test additions (#132): non-numeric deletions string fails closed" "$rc|$(grep -c "$REQ" <<<"$out")" '1|1'
out="$(ohg FILES_JSON='[{"filename":"testdata/blob.bin","status":"modified","additions":0,"deletions":0}]')"; rc=$?
ok "test additions (#132): binary or mode-only change (additions 0, deletions 0) still requires approval" "$rc|$(grep -c "$REQ" <<<"$out")" '1|1'
for st in copied unchanged changed; do
  out="$(ohg FILES_JSON="[{\"filename\":\"tests/existing.sh\",\"status\":\"$st\",\"additions\":3,\"deletions\":0}]")"; rc=$?
  ok "test additions (#132): status $st still requires approval" "$rc|$(grep -c "$REQ" <<<"$out")" '1|1'
done
out="$(ohg FILES_JSON='[{"filename":"tests/existing.sh","previous_filename":"tests/old.sh","status":"modified","additions":3,"deletions":0}]')"; rc=$?
ok "test additions (#132): modified entry that carries previous_filename still requires approval" "$rc|$(grep -c "$REQ" <<<"$out")" '1|1'
ohg FILES_JSON='[{"filename":"tests/existing.sh","status":"modified","additions":3,"deletions":0}]' APPROVAL_JSON="$(oha "$OH_APPROVAL")" >/dev/null
ok "test additions (#132): addition-only test with an approval present still passes" $? 0

# 3c-29. Gate refuses in --auto and warns in manual mode when a PR closes an issue with an unchecked owner-only criterion (#111).
out="$(dg BODY="Closes #4" CLOSING=4 ISSB_4=$'## Acceptance criteria\n- [ ] criterion (owner only)')"; rc=$?
ok "owner-only (#111): unchecked owner-only criterion in closed issue -> --auto refuses" "$rc|$(grep -c 'marked owner only' <<<"$out")" '1|1'
dg BODY="Closes #4" CLOSING=4 ISSB_4=$'## Acceptance criteria\n- [x] criterion (owner only)' >/dev/null
ok "owner-only (#111): checked [x] owner-only criterion -> passes" $? 0
dg BODY="Refs #4" CLOSING="" ISSB_4='- [ ] criterion (owner only)' >/dev/null
ok "owner-only (#111): Refs #4 (non-closing) with unchecked owner-only criterion -> passes" $? 0
out="$(rg BODY="Closes #4" CLOSING=4 ISSB_4='- [ ] criterion (owner only)')"; rc=$?
ok "owner-only (#111): manual mode warns without blocking" "$rc|$(grep -c 'PERINGATAN: PR closes issue' <<<"$out")" '0|1'
out="$(dg BODY="Closes #4" CLOSING=4 ISSBODYFAIL=1)"; rc=$?
ok "owner-only (#111): issue body read failure fails closed" "$rc|$(grep -c 'body of issue #4 could not be read' <<<"$out")" '1|1'
out="$(dg BODY="Closes #4" CLOSING=4 ISSB_4='  * [ ] check prod (owner-only)')"; rc=$?
ok "owner-only (#111): hyphenated owner-only and * bullet refused in --auto" "$rc|$(grep -c 'marked owner only' <<<"$out")" '1|1'
out="$(dg BODY="Closes #4" CLOSING=4 ISSB_4='- [ ] verify (OWNER ONLY)')"; rc=$?
ok "owner-only (#111): uppercase OWNER ONLY refused in --auto" "$rc|$(grep -c 'marked owner only' <<<"$out")" '1|1'

for fmt in '1. [ ] check prod (owner only)' '+ [ ] check prod (owner only)' '> - [ ] check prod (owner only)' '- [ ] check prod (owner  only)' '- [ ] check prod (owner_only)' '2) [ ] check prod (owner only)'; do
  out="$(dg BODY="Closes #4" CLOSING=4 ISSB_4="$fmt")"; rc=$?
  ok "owner-only (#111): format '$fmt' refused in --auto" "$rc|$(grep -c 'marked owner only' <<<"$out")" '1|1'
done
dg BODY="Closes #4" CLOSING=4 ISSB_4=$'- [ ] check prod (owner only)\r\n' >/dev/null
ok "owner-only (#111): CRLF issue body is refused too" $? 1
dg BODY="Closes #4" CLOSING=4 ISSB_4='' >/dev/null
ok "owner-only (#111): empty issue body passes" $? 0

# 3c-30. worktree-for-issue.sh --ensure (#78): satu issue satu cabang, percobaan ulang melanjutkan commit pertama
EN="$tmp/en"; rm -rf "$EN"; mkdir -p "$EN"; git init -q --bare "$EN/remote.git"; git clone -q "$EN/remote.git" "$EN/w" 2>/dev/null
EG() { git -C "$EN/w" "$@"; }; EG checkout -q -b main; EG commit -q --allow-empty -m base; EG push -q -u origin main
EW() { (cd "$EN/w" && bash "$root/scripts/worktree-for-issue.sh" "$@" 2>"$EN/err"); }
out="$(EW 51 --ensure "$EN/w-wt-51" main)"; ok "ensure (#78): tanpa jejak -> create dari origin/main" "$?|$(grep -c "^ensure.create.$EN/w-wt-51\$" <<<"$out")|$(git -C "$EN/w-wt-51" rev-parse --abbrev-ref HEAD)" '0|1|issue-51'
git -C "$EN/w-wt-51" commit -q --allow-empty -m first-attempt; echo wip > "$EN/w-wt-51/u.txt"
out="$(EW 51 --ensure "$EN/w-wt-51b" main)"; ok "ensure (#78): percobaan kedua memakai ulang worktree kanonik berisi kerja belum aman, tanpa worktree baru" "$?|$(grep -c "^ensure.reuse.*/w-wt-51\$" <<<"$out")|$([ -e "$EN/w-wt-51b" ] && echo ada || echo tidak)" '0|1|tidak'
rm -f "$EN/w-wt-51/u.txt"; EG worktree remove --force "$EN/w-wt-51"
out="$(EW 51 --ensure "$EN/w-wt-51c" main)"; ok "ensure (#78): cabang issue-51 punya commit sendiri -> continue dari commit percobaan pertama" "$?|$(grep -c "^ensure.continue.$EN/w-wt-51c\$" <<<"$out")|$(git -C "$EN/w-wt-51c" log -1 --format=%s)" '0|1|first-attempt'
EG branch issue-52 main; EG commit -q --allow-empty -m moved; EG push -q origin main
out="$(EW 52 --ensure "$EN/w-wt-52" main)"; ok "ensure (#78): cabang lokal tanpa commit sendiri dan tertinggal -> reset ke origin/main otomatis" "$?|$(grep -c '^ensure.reset' <<<"$out")|$(git -C "$EN/w-wt-52" log -1 --format=%s)" '0|1|moved'
EG worktree add -q -b issue-53 "$EN/w-wt-53" main~1 2>/dev/null || EG worktree add -q -b issue-53 "$EN/w-wt-53" main
out="$(EW 53 --ensure "$EN/w-wt-53x" main)"; ok "ensure (#78): worktree kanonik bersih tanpa commit sendiri dan tertinggal -> reset otomatis, path sama" "$?|$(grep -c "^ensure.reset.*/w-wt-53\$" <<<"$out")|$(git -C "$EN/w-wt-53" log -1 --format=%s)" '0|1|moved'
EG branch issue-54-r2 main; EG worktree add -q "$EN/w-wt-54-r2" issue-54-r2; echo x > "$EN/w-wt-54-r2/d.txt"
EW 54 --ensure "$EN/w-wt-54" main >/dev/null; ok "ensure (#78): worktree bersufiks dengan kerja belum aman -> exit 1, tidak membuat worktree" "$?|$([ -e "$EN/w-wt-54" ] && echo ada || echo tidak)" '1|tidak'
EW 55 --ensure "$EN/w-wt-55" nobase >/dev/null 2>&1; ok "ensure (#78): basis origin/nobase tidak ada -> exit 2" $? 2
EW 55 --ensure >/dev/null 2>&1; ok "ensure (#78): tanpa path dan basis -> exit 64" $? 64
grep -q -- '--ensure' skills/orchestrate/SKILL.md; ok "orchestrate SKILL.md menyebut worktree-for-issue.sh --ensure" $? 0

# 3c-31. autonomy.sh on/off/status (#116)
AU="$tmp/au"; rm -rf "$AU"; mkdir -p "$AU/docs" "$AU/.claude"; git init -q "$AU"
printf '# WF\n3. Integration branch: feature-x. Issue.\n\n## Batas\n- x\n' > "$AU/docs/WORKFLOW.md"
printf '{"permissions":{"allow":["Bash(ls:*)"],"deny":["Bash(rm -rf:*)"]}}' > "$AU/.claude/settings.local.json"
cp "$AU/docs/WORKFLOW.md" "$AU/wf.orig"; cp "$AU/.claude/settings.local.json" "$AU/set.orig"
fut() { date -u -v+"$1"S +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d "+$1 seconds" +%Y-%m-%dT%H:%M:%SZ; }
AUT() { (cd "$AU" && AUTONOMY_POLL=1 bash "$root/scripts/autonomy.sh" "$@" 2>&1); }
UNT="$(fut 7200)"
out="$(AUT on "$UNT")"; rc=$?
ok "autonomy (#116): on -> exit 0 dan menyebut cabang" "$rc|$(grep -c 'cabang feature-x' <<<"$out")" '0|2'
ok "autonomy (#116): on menambah 6 entri allow dan tidak menyentuh deny" "$(jq -c '[(.permissions.allow|length),(.permissions.deny|length)]' "$AU/.claude/settings.local.json")" '[7,1]'
ok "autonomy (#116): on menulis tepat satu baris Grant di WORKFLOW" "$(grep -c "^- Grant: scope=merge; risk=L2; branch=feature-x; expires=$UNT; note=autonomy.sh\$" "$AU/docs/WORKFLOW.md")" 1
source "$root/scripts/lib/grants.sh"; ok "autonomy (#116): baris Grant yang ditulis on diterima grant_allows untuk L2 pada cabang integrasi, bukan main" "$(grant_allows L2 feature-x "$(cat "$AU/docs/WORKFLOW.md")" "$(date +%s)" >/dev/null; echo $?)|$(grant_allows L2 main "$(cat "$AU/docs/WORKFLOW.md")" "$(date +%s)" >/dev/null; echo $?)" '0|1'
ok "autonomy (#116): status menampilkan tenggat dan helper hidup" "$(AUT status | grep -cE "aktif sampai $UNT|helper: hidup")" 2
AUT on "$UNT" >/dev/null
ok "autonomy (#116): on dua kali idempoten (entri dan baris tidak berlipat)" "$(jq '.permissions.allow|length' "$AU/.claude/settings.local.json")|$(grep -c 'note=autonomy.sh' "$AU/docs/WORKFLOW.md")" '7|1'
hp="$(jq -r .helper_pid "$AU/.aicrew/autonomy.json")"
out="$(AUT off)"; rc=$?
ok "autonomy (#116): off -> settings setara aslinya, WORKFLOW identik, status hilang, helper mati" "$rc|$([ "$(jq -S . "$AU/.claude/settings.local.json")" = "$(jq -S . "$AU/set.orig")" ] && echo s)|$(cmp -s "$AU/docs/WORKFLOW.md" "$AU/wf.orig" && echo w)|$([ -e "$AU/.aicrew/autonomy.json" ] && echo ada || echo tidak)|$(kill -0 "$hp" 2>/dev/null && echo hidup || echo mati)" '0|s|w|tidak|mati'
ok "autonomy (#116): off dua kali -> exit 0 'autonomy: mati'" "$(AUT off >/dev/null; echo $?)|$(AUT off | grep -c 'autonomy: mati')" '0|1'
ok "autonomy (#116): status saat mati" "$(AUT status | grep -c '^autonomy: mati')" 1
printf '{"permissions":{"allow":["Bash(git merge:*)"]}}' > "$AU/.claude/settings.local.json"
AUT on "$UNT" >/dev/null; AUT off >/dev/null
ok "autonomy (#116): entri milik owner yang sudah ada (git merge) tidak dicabut off" "$(jq -c '.permissions.allow' "$AU/.claude/settings.local.json")" '["Bash(git merge:*)"]'
cp "$AU/set.orig" "$AU/.claude/settings.local.json"
for a in 'on 2020-01-01T00:00:00Z' "on $(fut 900000)" 'on bukan-tanggal'; do AUT $a >/dev/null; ok "autonomy (#116): tenggat tak sah ditolak exit 1 ($a)" $? 1; done
AUT on "$UNT" --branch main >/dev/null; ok "autonomy (#116): cabang bawaan main ditolak" $? 1
AUT on "$UNT" --branch '../x' >/dev/null; ok "autonomy (#116): cabang tak sah ditolak" $? 1
AUT >/dev/null; ok "autonomy (#116): tanpa argumen exit 64" $? 64
AUT on >/dev/null; ok "autonomy (#116): on tanpa tenggat exit 64" $? 64
ok "autonomy (#116): penolakan tidak mengubah apa pun" "$([ "$(jq -S . "$AU/.claude/settings.local.json")" = "$(jq -S . "$AU/set.orig")" ] && echo s)|$([ -e "$AU/.aicrew/autonomy.json" ] && echo ada || echo tidak)" 's|tidak'
cp "$AU/docs/WORKFLOW.md" "$AU/wf.keep"; printf '# WF\nIntegration branch: none\n' > "$AU/docs/WORKFLOW.md"
AUT on "$UNT" >/dev/null; ok "autonomy (#116): Integration branch none tanpa --branch ditolak" $? 1; cp "$AU/wf.keep" "$AU/docs/WORKFLOW.md"
# berkas status yang disunting tidak bisa membuat off mencabut entri di luar himpunan tetap
AUT on "$UNT" >/dev/null
jq '.permissions.allow += ["Bash(rm:*)"]' "$AU/.claude/settings.local.json" > "$AU/t.json" && mv "$AU/t.json" "$AU/.claude/settings.local.json"
jq '.files[0].added_allow += ["Bash(rm:*)"]' "$AU/.aicrew/autonomy.json" > "$AU/t.json" && mv "$AU/t.json" "$AU/.aicrew/autonomy.json"
AUT off >/dev/null
ok "autonomy (#116): berkas status disunting -> off tidak mencabut entri di luar himpunan" "$(jq -c '.permissions.allow|index("Bash(rm:*)") != null' "$AU/.claude/settings.local.json")" true
cp "$AU/set.orig" "$AU/.claude/settings.local.json"; cp "$AU/wf.orig" "$AU/docs/WORKFLOW.md"
# berkas settings tambahan yang dibuat on dihapus off bila kosong
AUT on "$UNT" --file "$AU/extra/settings.json" >/dev/null
ok "autonomy (#116): --file baru dibuat dengan 6 entri" "$(jq '.permissions.allow|length' "$AU/extra/settings.json" 2>/dev/null)" 6
AUT off >/dev/null; ok "autonomy (#116): berkas yang dibuat on dihapus off" "$([ -e "$AU/extra/settings.json" ] && echo ada || echo tidak)" tidak
# kedaluwarsa: status menandai, preflight memperingatkan
AUT on "$UNT" >/dev/null
jq '.until_epoch = 1' "$AU/.aicrew/autonomy.json" > "$AU/t.json" && mv "$AU/t.json" "$AU/.aicrew/autonomy.json"
ok "autonomy (#116): status KEDALUWARSA bila lewat tenggat" "$(AUT status | grep -c KEDALUWARSA)" 1
ok "autonomy (#116): preflight AWAS autonomy KEDALUWARSA" "$(cd "$AU" && HOME="$AU/h" bash "$root/scripts/preflight.sh" 2>&1 | grep -c 'AWAS.*autonomy: KEDALUWARSA')" 1
AUT off >/dev/null
# helper mencabut sendiri setelah tenggat (jam dinding, bukan tidur panjang)
AUT on "$(fut 4)" >/dev/null
for i in $(seq 1 15); do [ -e "$AU/.aicrew/autonomy.json" ] || break; sleep 1; done
ok "autonomy (#116): helper mencabut setelah tenggat terlewati" "$([ -e "$AU/.aicrew/autonomy.json" ] && echo ada || echo tidak)|$([ "$(jq -S . "$AU/.claude/settings.local.json")" = "$(jq -S . "$AU/set.orig")" ] && echo s)|$(grep -c 'note=autonomy.sh' "$AU/docs/WORKFLOW.md")" 'tidak|s|0'
# himpunan tetap dan penjaga template
aset="$(sed -n '/^AUTONOMY_ALLOW=(/,/^)/p' "$root/scripts/autonomy.sh")"
ok "autonomy (#116): himpunan tanpa docker, gh api, push, admin" "$(grep -ciE 'docker|gh api|push|--admin' <<<"$aset")|$(grep -o 'Bash(' <<<"$aset" | wc -l | tr -d ' ')" '0|6'
ok "autonomy (#116): template menolak agen menjalankan on/_expire dan menyunting status" "$(jq -r '.permissions.deny[]' "$root/templates/autopilot-permissions.json" | grep -cE 'autonomy\.sh \*on|autonomy\.sh _expire|autonomy\.json|--exec|rebase -x|--admin')" 12
ok "autonomy (#116): tak ada skrip lain yang memanggil 'autonomy.sh on'" "$(grep -rl 'autonomy\.sh on' "$root/scripts" | grep -vcE 'autonomy\.sh$|/lib/msg/')" 0
grep -q 'autonomy.sh' "$root/README.md"; ok "autonomy (#116): README menjelaskan perintah" $? 0

# 3c-31b. autonomy.sh: perbaikan review keamanan (#116)
printf '{"permissions":{"allow":["Bash(zzz)","Bash(aaa)","Bash(zzz)"]}}' > "$AU/.claude/settings.local.json"
AUT on "$UNT" >/dev/null; AUT off >/dev/null
ok "autonomy (#116): urutan dan duplikat allow milik owner utuh setelah on lalu off" "$(jq -c .permissions.allow "$AU/.claude/settings.local.json")" '["Bash(zzz)","Bash(aaa)","Bash(zzz)"]'
cp "$AU/set.orig" "$AU/.claude/settings.local.json"
mkdir -p "$AU/bd"; printf '{bad' > "$AU/bd/settings.json"
AUT on "$UNT" --file "$AU/bd/settings.json" >/dev/null; rc=$?
ok "autonomy (#116): --file rusak -> exit 2 dan tak ada yang tertulis (atomik)" "$rc|$([ "$(jq -S . "$AU/.claude/settings.local.json")" = "$(jq -S . "$AU/set.orig")" ] && echo s)|$([ -e "$AU/.aicrew/autonomy.json" ] && echo ada || echo tidak)" '2|s|tidak'
rm -rf "$AU/bd"; AUT off >/dev/null
ok "autonomy (#116): nama berkas bukan settings*.json ditolak" "$(AUT on "$UNT" --file "$AU/x.txt" >/dev/null; echo $?)" 1
printf 'rahasia' > "$AU/victim"; ln -sf "$AU/victim" "$AU/docs/WORKFLOW.md.tmp"
AUT on "$UNT" >/dev/null; AUT off >/dev/null
ok "autonomy (#116): symlink di nama sementara tidak menimpa berkas lain" "$(cat "$AU/victim")" rahasia
rm -f "$AU/docs/WORKFLOW.md.tmp"
AUT on "$UNT" >/dev/null
jq --arg v "$AU/victim" '.files += [{path:"/nope",backup:$v,created:true},{path:$v,created:true,added_allow:[]}] | .workflow.line = "- Grant: scope=merge; risk=L2; branch=x; expires=1; note=mine" ' "$AU/.aicrew/autonomy.json" > "$AU/t.json" && mv "$AU/t.json" "$AU/.aicrew/autonomy.json"
printf '%s\n' '- Grant: scope=merge; risk=L2; branch=x; expires=1; note=mine' >> "$AU/docs/WORKFLOW.md"
AUT off >/dev/null
ok "autonomy (#116): jalur/backup/baris yang disunting di berkas status tidak dipakai: berkas lain utuh, baris milik owner utuh" "$(cat "$AU/victim")|$(grep -c 'branch=x; expires=1; note=mine' "$AU/docs/WORKFLOW.md")" 'rahasia|1'
cp "$AU/set.orig" "$AU/.claude/settings.local.json"; cp "$AU/wf.orig" "$AU/docs/WORKFLOW.md"; rm -rf "$AU/.aicrew"
mkdir -p "$AU/.aicrew/autonomy.lock"; echo 999999 > "$AU/.aicrew/autonomy.lock/pid"
ok "autonomy (#116): kunci basi (proses mati) diambil alih" "$(AUT on "$UNT" >/dev/null; echo $?)" 0
AUT off >/dev/null
mkdir -p "$AU/.aicrew/autonomy.lock"; echo $$ > "$AU/.aicrew/autonomy.lock/pid"
ok "autonomy (#116): kunci milik proses hidup menolak (exit 1)" "$(AUT on "$UNT" >/dev/null; echo $?)" 1
rm -rf "$AU/.aicrew/autonomy.lock"
ok "autonomy (#116): cabang Main (huruf besar) ditolak" "$(AUT on "$UNT" --branch Main >/dev/null; echo $?)" 1
ok "autonomy (#116): helper lain yang bukan _expire repo ini tidak dimatikan" "$(sleep 30 & p=$!; AUT on "$UNT" >/dev/null; jq --argjson p "$p" '.helper_pid = $p' "$AU/.aicrew/autonomy.json" > "$AU/t.json"; mv "$AU/t.json" "$AU/.aicrew/autonomy.json"; AUT off >/dev/null; kill -0 $p 2>/dev/null && echo hidup; kill $p 2>/dev/null)" hidup

# 3c-31c. autonomy.sh: ronde review kedua (#116)
cp "$AU/set.orig" "$AU/.claude/settings.local.json"; cp "$AU/wf.orig" "$AU/docs/WORKFLOW.md"; rm -rf "$AU/.aicrew"; chmod 644 "$AU/docs/WORKFLOW.md" "$AU/.claude/settings.local.json"
AUT on "$UNT" >/dev/null; AUT off >/dev/null
ok "autonomy (#116): mode berkas (644) terjaga setelah on lalu off" "$(stat -c %a "$AU/docs/WORKFLOW.md" 2>/dev/null || stat -f %Lp "$AU/docs/WORKFLOW.md")|$(stat -c %a "$AU/.claude/settings.local.json" 2>/dev/null || stat -f %Lp "$AU/.claude/settings.local.json")" '644|644'
mkdir -p "$AU/.aicrew/autonomy.lock"
ok "autonomy (#116): direktori kunci tanpa pid dianggap basi" "$(AUT on "$UNT" >/dev/null; echo $?)" 0
AUT off >/dev/null
printf '{bad' > "$AU/.claude/settings.local.json" ; AUT on "$UNT" >/dev/null; printf '{bad' > "$AU/.claude/settings.local.json"
AUT on "$UNT" >/dev/null; ok "autonomy (#116): on menolak settings rusak (exit 2) tanpa menyisakan status" "$?|$([ -e "$AU/.aicrew/autonomy.json" ] && echo ada || echo tidak)" '2|tidak'
cp "$AU/set.orig" "$AU/.claude/settings.local.json"; AUT on "$UNT" >/dev/null; printf '{bad' > "$AU/.claude/settings.local.json"
out="$(AUT off)"; rc=$?
ok "autonomy (#116): off dengan satu settings rusak -> memperingatkan, status dibuang, exit 0 (tidak macet)" "$rc|$(grep -c 'PERINGATAN JSON rusak' <<<"$out")|$([ -e "$AU/.aicrew/autonomy.json" ] && echo ada || echo tidak)" '0|1|tidak'
cp "$AU/set.orig" "$AU/.claude/settings.local.json"; cp "$AU/wf.orig" "$AU/docs/WORKFLOW.md"
printf 'x' > "$AU/blocker"; rm -rf "$AU/.claude" "$AU/.aicrew"
AUT on "$UNT" --file "$AU/blocker/x/settings.json" >/dev/null; rc=$?
ok "autonomy (#116): gagal di tengah target -> exit 2 dan berkas yang sudah dibuat dibatalkan" "$rc|$([ -e "$AU/.claude/settings.local.json" ] && echo ada || echo tidak)|$([ -e "$AU/.claude/settings.local.json.bak-autonomy" ] && echo ada || echo tidak)" '2|tidak|tidak'
mkdir -p "$AU/.claude"; cp "$AU/set.orig" "$AU/.claude/settings.local.json"; printf 'milik user' > "$AU/.claude/settings.local.json.bak-autonomy"
AUT on "$UNT" >/dev/null; AUT off >/dev/null
ok "autonomy (#116): cadangan bernama sama milik user tidak ditimpa dan tidak dihapus" "$(cat "$AU/.claude/settings.local.json.bak-autonomy")" 'milik user'
rm -f "$AU/.claude/settings.local.json.bak-autonomy"
# helper tetap mengulang off bila kunci sedang dipegang, dan mencabut begitu kunci lepas
AUT on "$(fut 3)" >/dev/null; mkdir -p "$AU/.aicrew/autonomy.lock"; echo $$ > "$AU/.aicrew/autonomy.lock/pid"; sleep 6
held="$(jq -c '[(.permissions.allow|length)]' "$AU/.claude/settings.local.json")"; rm -rf "$AU/.aicrew/autonomy.lock"
for i in $(seq 1 10); do [ -e "$AU/.aicrew/autonomy.json" ] || break; sleep 1; done
ok "autonomy (#116): kunci terpegang -> grant tetap, helper mengulang dan mencabut setelah kunci lepas" "$held|$([ -e "$AU/.aicrew/autonomy.json" ] && echo ada || echo tidak)" '[7]|tidak'
ok "autonomy (#116): template menolak git rebase --exec/-x dan gh pr merge --admin" "$(jq -r '.permissions.deny[]' "$root/templates/autopilot-permissions.json" | grep -cE 'rebase \* --exec|rebase -x|merge \* --admin')" 6

# 3c-32. izin ci-local: suite lokal menggantikan CI hanya saat CI terklasifikasi infrastruktur (#83)
CIE="$(date -u -v+2H +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '+2 hours' +%Y-%m-%dT%H:%M:%SZ)"; CIO="$(date -u -v-2H +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '-2 hours' +%Y-%m-%dT%H:%M:%SZ)"
CIINF='{"name":"tests","app":{"id":15368,"slug":"github-actions"},"status":"completed","conclusion":"failure","started_at":"2026-01-01T00:00:00Z","output":{"summary":"The job was not started because recent account payments have failed or your spending limit needs to be increased."}}'
cig() { printf '## Temporary grants\n- Grant: %s\n' "$1"; }
CIOK="$(cig "scope=ci-local; branch=integrasi; expires=$CIE; note=ci down")"
CIV='Laporan ci-lokal: lulus Commit: abc1234'
out="$(tg CHECKRUNS="$CIINF" WFTEXT="$CIOK" COMM2="$CIV")"; rc=$?
ok "ci-local (#83): infrastruktur + izin sah + vonis ci-lokal -> lulus dengan peringatan" "$rc|$(grep -c 'CI digantikan suite lokal' <<<"$out")" '0|1'
out="$(tg CHECKRUNS="$CIINF" WFTEXT="$CIOK")"; rc=$?
ok "ci-local (#83): izin sah tanpa vonis ci-lokal -> ditolak, pesan menyebut Laporan ci-lokal" "$rc|$(grep -c 'Laporan ci-lokal' <<<"$out")" '1|1'
out="$(tg CHECKRUNS="$CIINF" COMM2="$CIV")"; rc=$?
ok "ci-local (#83): vonis tanpa izin di WORKFLOW -> ditolak (infrastruktur, bukan vonis kode)" "$rc|$(grep -c 'infrastruktur' <<<"$out")|$(grep -c 'CI gagal untuk head' <<<"$out")" '1|1|0'
tg CHECKRUNS="$CIINF" WFTEXT="$(cig "scope=ci-local; branch=integrasi; expires=$CIO; note=x")" COMM2="$CIV" >/dev/null; ok "ci-local (#83): izin kedaluwarsa -> ditolak" $? 1
tg CHECKRUNS="$CIINF" WFTEXT="$(cig "scope=ci-local; branch=lain; expires=$CIE; note=x")" COMM2="$CIV" >/dev/null; ok "ci-local (#83): izin untuk cabang lain -> ditolak" $? 1
tg CHECKRUNS="$CIINF" WFTEXT="$(cig "scope=ci-local; risk=L2; branch=integrasi; expires=$CIE; note=x")" COMM2="$CIV" >/dev/null; ok "ci-local (#83): ci-local dengan risk=L2 tidak sah -> ditolak" $? 1
tg CHECKRUNS="$CIINF" WFTEXT="$(cig "scope=merge; risk=L2; branch=integrasi; expires=$CIE; note=x")" COMM2="$CIV" >/dev/null; ok "ci-local (#83): izin merge L2 tidak menggantikan CI" $? 1
tg CHECKRUNS="$CIINF" WF_FAIL=1 WFTEXT="$CIOK" COMM2="$CIV" >/dev/null; ok "ci-local (#83): WORKFLOW tak terbaca -> gagal tertutup" $? 1
tg CHECKRUNS="$CIINF" WFTEXT="$CIOK" COMM2='Laporan ci-lokal: gagal Commit: abc1234' >/dev/null; ok "ci-local (#83): vonis ci-lokal gagal -> ditolak" $? 1
tg CHECKRUNS="$CIINF" WFTEXT="$CIOK" COMM2='Laporan ci-lokal: lulus Commit: 1111111' >/dev/null; ok "ci-local (#83): vonis untuk commit lain -> ditolak" $? 1
tg CHECKRUNS="$CIINF" WFTEXT="$CIOK" COMM2="$CIV" ASSOC2=NONE >/dev/null; ok "ci-local (#83): vonis dari non-kolaborator -> ditolak" $? 1
out="$(tg CHECKRUNS='{"name":"tests","status":"completed","conclusion":"failure","started_at":"2026-01-01T00:00:00Z"}' WFTEXT="$CIOK" COMM2="$CIV")"; rc=$?
ok "ci-local (#83): kegagalan KODE tidak pernah digantikan" "$rc|$(grep -c 'CI gagal' <<<"$out")" '1|1'
tg CHECKRUNS='{"name":"tests","status":"in_progress","conclusion":null,"started_at":"2026-01-01T00:00:00Z"}' WFTEXT="$CIOK" COMM2="$CIV" >/dev/null; ok "ci-local (#83): CI belum selesai tidak digantikan" $? 1
tg CHECKRUNS="$CIINF
"'{"name":"lint","status":"completed","conclusion":"failure","started_at":"2026-01-01T00:00:00Z"}' WFTEXT="$CIOK" COMM2="$CIV" >/dev/null; ok "ci-local (#83): campuran infrastruktur + kode tidak digantikan" $? 1
tg CHECKRUNS='{"name":"tests","status":"completed","conclusion":"success","started_at":"2026-01-01T00:00:00Z"}' WFTEXT="$CIOK" COMM2="$CIV" 2>&1 | grep -c 'CI digantikan' | { read -r n; ok "ci-local (#83): CI hijau -> tidak ada peringatan penggantian" "$n" 0; }
gu() { ( . "$root/scripts/lib/grants.sh"; grant_allows "$1" "$2" "$3" "$(date -u +%s)" "main master" >/dev/null; echo $? ); }
ok "ci-local (#83): grant_allows ci-local menerima baris ci-local, menolak cabang bawaan" "$(gu ci-local integrasi "$CIOK")|$(gu ci-local main "$(cig "scope=ci-local; branch=main; expires=$CIE; note=x")")" '0|1'
ok "ci-local (#83): grant_allows L2 tidak menerima baris ci-local" "$(gu L2 integrasi "$CIOK")" 1
grep -q 'scope=ci-local' "$root/templates/WORKFLOW.md" && grep -q 'ci-lokal' "$root/skills/orchestrate/SKILL.md" && grep -q 'ci-local' "$root/README.md"; ok "ci-local (#83): template WORKFLOW, SKILL, README menjelaskan" $? 0

for extra in '{"name":"ext","app":{"id":9,"slug":"x"},"status":"in_progress","conclusion":null,"started_at":"2026-01-01T00:00:00Z"}' '{"name":"ext","app":{"id":9,"slug":"x"},"status":"completed","conclusion":"action_required","started_at":"2026-01-01T00:00:00Z"}' '{"name":"ext","app":{"id":9,"slug":"x"},"status":"completed","conclusion":"cancelled","started_at":"2026-01-01T00:00:00Z"}'; do
  tg CHECKRUNS="$CIINF
$extra" WFTEXT="$CIOK" COMM2="$CIV" >/dev/null; crc=$?; ok "ci-local (#83): check lain tidak selesai/action_required/cancelled ikut -> tidak digantikan ($(jq -r .conclusion <<<"$extra"))" $crc 1
done
tg CHECKRUNS="$CIINF
"'{"name":"build","app":{"id":15368,"slug":"github-actions"},"status":"completed","conclusion":"success","started_at":"2026-01-01T00:00:00Z"}' WFTEXT="$CIOK" COMM2="$CIV" >/dev/null; ok "ci-local (#83): infrastruktur + check lain sukses -> tetap boleh digantikan" $? 0
tg CHECKRUNS="${CIINF/github-actions/evil-app}" WFTEXT="$CIOK" COMM2="$CIV" >/dev/null; ok "ci-local (#83): kegagalan 'infrastruktur' dari app selain GitHub Actions -> tidak digantikan" $? 1

# 3c-33. cleanup: berkas scratch agen tak terlacak tidak menahan worktree (#138); resume.sh: jalur REST (#139)
MK
printf x > "$CL/w-wt-5/.aicrew-out-1.md"; printf x > "$CL/w-wt-5/.aicrew-out-2b.md"; printf x > "$CL/w-wt-5/.aicrew-prompt-3.md"
ok "cleanup (#138): worktree dengan hanya berkas scratch agen tak terlacak -> hapus" "$(CLN --no-fetch --issue 5 | cut -f1,2,5 | grep -c '^worktree.w-wt-5.hapus$')" 1
CLN --no-fetch --apply --issue 5 >/dev/null
ok "cleanup (#138): --apply menghapus berkas scratch lalu worktree" "$([ -e "$CL/w-wt-5" ] && echo ada || echo tidak)" tidak
printf x > "$CL/w-wt-6/.aicrew-out-9.md"
ok "cleanup (#138): berkas tak terlacak lain tetap menahan (lewati:kotor)" "$(CLN --no-fetch --issue 6 | cut -f1,2,5 | grep -c '^worktree.w-wt-6.lewati:kotor$')" 1
MK; printf x > "$CL/w-wt-5/.aicrew-out-1.txt"
ok "cleanup (#138): nama mirip tetapi bukan pola (.txt) tetap menahan" "$(CLN --no-fetch --issue 5 | cut -f1,2,5 | grep -c '^worktree.w-wt-5.lewati:kotor$')" 1
RR="$tmp/rr"; rm -rf "$RR"; mkdir -p "$RR/bin"
printf '[{"number":10,"labels":[{"name":"in-progress"}]},{"number":11,"labels":[{"name":"in-review"}]},{"number":12,"labels":[{"name":"in-progress"}],"pull_request":{}},{"number":13,"labels":[{"name":"in-progress"}]},{"number":14,"labels":[{"name":"in-progress"},{"name":"epic"}]}]' > "$RR/issues.json"
printf '[{"number":20,"state":"closed","merged_at":"2026-11-01T00:00:00Z","head":{"ref":"issue-10"}},{"number":21,"state":"open","merged_at":null,"head":{"ref":"issue-11-r2"}},{"number":22,"state":"closed","merged_at":null,"head":{"ref":"issue-13"}}]' > "$RR/pulls.json"
cat > "$RR/bin/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in "issue list"|"pr list") exit 1 ;; esac
[ -n "${RR_FAIL:-}" ] && exit 1
f=""; prev=""; for a in "$@"; do [ "$prev" = --jq ] && f="$a"; prev="$a"; done
case "$*" in *"/issues?"*) src="$RR/issues.json" ;; *"/pulls?"*) src="$RR/pulls.json" ;; *) exit 1 ;; esac
[ -n "$f" ] && jq -c "$f" "$src" || jq -c '.[]' "$src"
EOF
chmod +x "$RR/bin/gh"; git init -q "$RR/repo"
rr() { (cd "$RR/repo" && RR="$RR" GH_REPO=o/r PATH="$RR/bin:$PATH" bash "$root/scripts/resume.sh" "$@" 2>"$RR/err"); }
out="$(rr | awk -F'\t' '$2!="check-release"{print $1":"$2}' | paste -sd' ' -)"; rc=$?
ok "resume (#139): GraphQL gagal -> REST: merged, open (bersufiks), PR ditutup tanpa merge, PR bukan issue, epic diabaikan" "$out" '10:finish-merge 11:continue-pr 13:requeue'
rr_f() { (cd "$RR/repo" && RR="$RR" RR_FAIL=1 GH_REPO=o/r PATH="$RR/bin:$PATH" bash "$root/scripts/resume.sh" 2>&1); }
out="$(rr_f)"; rc=$?
ok "resume (#139): GraphQL dan REST gagal -> exit 1 (bukan sukses kosong); pesan hanya dengan AICREW_VERBOSE" "$rc|$(grep -c . <<<"$out")|$(AICREW_VERBOSE=1 rr_f | grep -c 'issue tak terbaca')" '1|0|1'

# 3c-34. SKILL: blokir izin menghentikan hanya PR itu (#142); helper autonomy.sh selamat dari SIGHUP (#143)
grep -q 'stop ONLY this PR (not the whole round)' "$root/skills/orchestrate/SKILL.md"; ok "SKILL (#142): langkah konflik/izin ditolak menghentikan hanya PR itu" $? 0
grep -q 'a permission block never ends the whole round' "$root/skills/orchestrate/SKILL.md"; ok "SKILL (#142): blokir izin tidak mengakhiri seluruh putaran" $? 0
HU="$tmp/hup"; rm -rf "$HU"; mkdir -p "$HU/docs" "$HU/.claude"; git init -q "$HU"; printf '3. Integration branch: feature-x. Issue.\n' > "$HU/docs/WORKFLOW.md"
hp="$(python3 - "$HU" "$root" "$(date -u -v+2H +%Y-%m-%dT%H:%M:%SZ 2>/dev/null || date -u -d '+2 hours' +%Y-%m-%dT%H:%M:%SZ)" <<'PY'
import os, signal, subprocess, sys, time, json
hu, root, until = sys.argv[1:4]
pid = os.fork()
if pid == 0:
    os.setsid()
    os.chdir(hu)
    os.execvp("bash", ["bash", root + "/scripts/autonomy.sh", "on", until])
time.sleep(3)
try:
    os.killpg(pid, signal.SIGHUP)   # seperti sesi/terminal pemanggil yang berakhir
except ProcessLookupError:
    pass
time.sleep(1)
try:
    print(json.load(open(hu + "/.aicrew/autonomy.json"))["helper_pid"])
except Exception:
    print(0)
PY
)"; hp="$(tail -1 <<<"$hp")"
ok "autonomy (#143): helper tetap hidup setelah SIGHUP ke grup proses pemanggil" "$(kill -0 "$hp" 2>/dev/null && echo hidup || echo mati)" hidup
(cd "$HU" && bash "$root/scripts/autonomy.sh" off >/dev/null 2>&1); kill "$hp" 2>/dev/null

# 3c-35. katalog pesan msg.sh (#64 tahap C)
ML() { (cd "${MLD:-$root}" && env -u AICREW_LANG -u AICREW_ENV_FILE "$@" bash -c '. "$0/scripts/lib/msg.sh"; msg "${@}"' "$root" "$MK1" "${MA[@]}" 2>&1); }
mg() { local d="${MLD:-$root}"; ( cd "$d" && env -u AICREW_LANG -u AICREW_ENV_FILE "${ENVV[@]}" bash -c '. "$0/scripts/lib/msg.sh"; msg "$@"' "$root" "$@" ); }
mgl() { local d="${MLD:-$root}"; ( cd "$d" && env -u AICREW_LANG -u AICREW_ENV_FILE "${ENVV[@]}" bash -c '. "$0/scripts/lib/msg.sh"; msg_lang' "$root" ); }
ENVV=(); MLD="$tmp"; ok "msg (#64): tanpa pengaturan -> bahasa en, pesan Inggris" "$(mgl)|$(mg lang.selftest)" 'en|language: English'
ENVV=(AICREW_LANG=id); ok "msg (#64): AICREW_LANG=id -> pesan Indonesia" "$(mg lang.selftest)" 'bahasa: Indonesia'
ENVV=(AICREW_LANG=ID); ok "msg (#64): AICREW_LANG huruf besar dikenali" "$(mgl)" id
ENVV=(AICREW_LANG=xx); ok "msg (#64): nilai tak dikenal -> en" "$(mgl)" en
ENVV=(AICREW_LANG=id); ok "msg (#64): argumen diteruskan ke printf" "$(mg lang.args A B)" 'dua argumen: A dan B'
ENVV=(); ok "msg (#64): kunci tak ada di katalog manapun -> mencetak kuncinya" "$(mg no.such.key)" 'no.such.key'
MLD="$tmp/ml"; rm -rf "$MLD"; mkdir -p "$MLD/docs"; git init -q "$MLD"
for f in 'Language: id' '- **Language:** id' '3. `Language:` ID' 'language: id'; do printf '%s\n' "$f" > "$MLD/docs/WORKFLOW.md"; ENVV=(); ok "msg (#64): WORKFLOW.md '$f' -> id" "$(mgl)" id; done
printf 'Artifact language: id\n' > "$MLD/docs/WORKFLOW.md"; ENVV=(); ok "msg (#64): 'Artifact language:' tidak dianggap Language:" "$(mgl)" en
printf 'Language: id\n' > "$MLD/docs/WORKFLOW.md"; ENVV=(AICREW_LANG=en); ok "msg (#64): env AICREW_LANG menang atas WORKFLOW.md" "$(mgl)" en
printf 'export AICREW_LANG="id"\n' > "$tmp/ml.env"; ENVV=(AICREW_ENV_FILE="$tmp/ml.env"); rm -f "$MLD/docs/WORKFLOW.md"; ok "msg (#64): AICREW_ENV_FILE dibaca bila env kosong" "$(mgl)" id
printf 'Language: en\n' > "$MLD/docs/WORKFLOW.md"; ok "msg (#64): berkas env menang atas WORKFLOW.md" "$(mgl)" id
# jatuh ke en bila kunci hanya ada di en; memakai katalog sementara
CT="$tmp/ct"; rm -rf "$CT"; mkdir -p "$CT"; cp "$root/scripts/lib/msg/en.sh" "$CT/en.sh"; cp "$root/scripts/lib/msg/id.sh" "$CT/id.sh"
sed -i.bak 's/    \*) return 1 ;;/    only.en) printf "only in en" ;;\n    *) return 1 ;;/' "$CT/en.sh"; rm -f "$CT/en.sh.bak"
ENVV=(AICREW_LANG=id AICREW_MSG_DIR="$CT"); MLD="$root"; ok "msg (#64): kunci tak ada di id jatuh ke en" "$(mg only.en)" 'only in en'
# paritas kunci en.sh dan id.sh
keys() { grep -oE '^    [a-z0-9._-]+\)' "$1" | tr -d ' )' | sort; }
ok "msg (#64): en.sh dan id.sh punya kunci yang sama" "$(keys "$root/scripts/lib/msg/en.sh" | paste -sd, -)" "$(keys "$root/scripts/lib/msg/id.sh" | paste -sd, -)"
grep -q "scripts/lib/msg.sh" "$root/README.md" && grep -q "AICREW_LANG" "$root/README.md"; ok "msg (#64): README menjelaskan pilihan bahasa" $? 0
ok "msg (#64): sintaks msg.sh dan katalog" "$(bash -n "$root/scripts/lib/msg.sh" && bash -n "$root/scripts/lib/msg/en.sh" && bash -n "$root/scripts/lib/msg/id.sh" && echo ok)" ok

# 3c-36. agen dan template berbahasa Inggris, kontrak mesin tetap utuh (#64 tahap A)
for f in agents/devops.md agents/perf.md agents/principal.md agents/qa.md agents/reviewer.md agents/security.md agents/senior-coder.md agents/ui-ux.md templates/codex-prompt.md templates/EPIC.md templates/ISSUE.md templates/PRD.md templates/pull_request_template.md templates/WORKFLOW.md; do
  ok "bahasa (#64): $f tanpa kata Indonesia di luar kode" "$(idn_hits "$f")" 0
done
for f in agents/*.md; do grep -q '^Language: reply in the language the user writes in' "$f"; ok "bahasa (#64): $f memuat aturan bahasa balasan" $? 0; done
grep -q '^- Language (messages' templates/WORKFLOW.md; ok "bahasa (#64): templat WORKFLOW memuat baris Language:" $? 0
for t in 'agents/qa.md|Laporan qa: lulus' 'agents/qa.md|Laporan qa: gagal' 'agents/security.md|Laporan security: lulus' 'agents/security.md|Laporan security: gagal' 'agents/perf.md|Laporan perf: lulus' 'agents/perf.md|Laporan perf: gagal' 'agents/perf.md|Angka sebelum/sesudah:' 'agents/perf.md|Tuning:' 'agents/perf.md|tidak ada (baru)' 'templates/WORKFLOW.md|## Daftar periksa rilis' 'templates/WORKFLOW.md|## Temporary grants'; do
  grep -qF -- "${t#*|}" "${t%%|*}"; ok "bahasa (#64): kontrak mesin '${t#*|}' utuh di ${t%%|*}" $? 0
done

# 3c-37. skill berbahasa Inggris, kontrak mesin utuh, kickoff menanyakan Language: (#64 tahap B)
for f in skills/breakdown/SKILL.md skills/cve-audit/SKILL.md skills/kickoff/SKILL.md skills/orchestrate/SKILL.md skills/prd/SKILL.md; do
  ok "bahasa (#64): $f tanpa kata Indonesia di luar kode" "$(idn_hits "$f")" 0
  grep -q '^Language: reply in the language the user writes in' "$f"; ok "bahasa (#64): $f memuat aturan bahasa balasan" $? 0
done
grep -qi 'Language' skills/kickoff/SKILL.md && grep -q '`id`' skills/kickoff/SKILL.md && grep -q 'docs/WORKFLOW.md' skills/kickoff/SKILL.md; ok "bahasa (#64): kickoff menanyakan Language: en|id dan menuliskannya di WORKFLOW.md" $? 0
for t in 'Laporan qa: lulus' 'Laporan perf: lulus' 'owner-action:' 'blocked-by-permission:' 'Temporary grants' 'Pengecualian disetujui owner'; do
  grep -qF -- "$t" skills/orchestrate/SKILL.md; ok "bahasa (#64): kontrak mesin '$t' utuh di orchestrate" $? 0
done

# 3c-38. gerbang pr-merge-check.sh: pesan dari katalog (#64 tahap D, kelompok gerbang)
out="$(tg AICREW_LANG=en CHECKRUNS='{"name":"tests","status":"completed","conclusion":"failure","started_at":"2026-01-01T00:00:00Z"}')"; rc=$?
ok "gate msg (#64): bawaan en -> 'GAGAL: CI failed for head', prefiks mesin tetap" "$rc|$(grep -c '^GAGAL: CI failed for head abc1234567' <<<"$out")" '1|1'
out="$(tg AICREW_LANG=id CHECKRUNS='{"name":"tests","status":"completed","conclusion":"failure","started_at":"2026-01-01T00:00:00Z"}')"; rc=$?
ok "gate msg (#64): id -> 'GAGAL: CI gagal untuk head' persis pesan lama" "$rc|$(grep -c '^GAGAL: CI gagal untuk head abc1234567' <<<"$out")" '1|1'
out="$(tg AICREW_LANG=en)"; rc=$?
ok "gate msg (#64): en lolos -> 'gate passed for head' dengan perintah merge" "$rc|$(grep -c '^ok: gate passed for head abc1234567. Merge with: gh pr merge 9 --match-head-commit abc1234567' <<<"$out")" '0|1'
out="$(tg AICREW_LANG=en COMM='')"; rc=$?
ok "gate msg (#64): en tanpa vonis QA -> ditolak, pesan menyebut token Laporan qa: lulus persis" "$rc|$(grep -c "Laporan qa: lulus" <<<"$out")" '1|1'
mk_keys() { grep -oE '^    gate\.[a-z0-9_]+\)' "$1" | tr -d ' )' | sort; }
used="$(grep -o 'msg gate\.[a-z0-9_]*' "$root/scripts/pr-merge-check.sh" | sed 's/msg //' | sort -u)"
ok "gate msg (#64): setiap kunci gate yang dipakai ada di en.sh dan id.sh" "$(comm -23 <(printf '%s\n' "$used") <(mk_keys "$root/scripts/lib/msg/en.sh") | wc -l | tr -d ' ')|$(comm -23 <(printf '%s\n' "$used") <(mk_keys "$root/scripts/lib/msg/id.sh") | wc -l | tr -d ' ')" '0|0'
ok "gate msg (#64): tak ada pesan Indonesia tersisa di echo/fail gerbang selain kontrak mesin" "$(awk '{l=$0; sub(/^[ \t]*#.*/,"",l); print l}' "$root/scripts/pr-merge-check.sh" | grep -E '^[^#]*(fail|echo) +"' | grep -vE 'GAGAL: \$|ok: \$|PERINGATAN: \$|fail\(\)|PERINGATAN: cve|\$\(msg ' | grep -ciE '\b(yang|dan|tidak|belum|dengan|untuk|ditolak|butuh)\b')" 0

# 3c-39. kehabisan sumber daya dan crash (#71): teks terkunci, kontrak vonis perf tidak berubah
grep -q '^## Abuse cases and limits' templates/PRD.md && grep -q 'Max size' templates/PRD.md && grep -q 'Behavior at the limit' templates/PRD.md; ok "limits (#71): PRD memuat bagian Abuse cases and limits dengan kolom batas" $? 0
for k in 'ReDoS' 'decompression bombs' 'trust boundary' 'input exactly at the limit passes' 'Abuse cases and limits' 'do not invent limits silently'; do grep -qF -- "$k" skills/breakdown/SKILL.md; ok "limits (#71): breakdown memuat '$k'" $? 0; done
for k in 'load target is not local' 'Stub external services' '`timeout`' 'budget source: agent' 'Local numbers do not replace measurement on real hardware' 'Remove its data and processes' 'disposable LOCAL test stack'; do grep -qF -- "$k" agents/perf.md; ok "limits (#71): perf memuat '$k'" $? 0; done
ls_n="$(grep -n '^   *`Load smoke: tool=\|^7\. Add one line before the four verdict lines' agents/perf.md | head -1 | cut -d: -f1)"; vt_n="$(grep -n '^`Laporan perf: lulus` or' agents/perf.md | head -1 | cut -d: -f1)"
ok "limits (#71): aturan baris Load smoke muncul sebelum token vonis perf" "$([ -n "$ls_n" ] && [ -n "$vt_n" ] && [ "$ls_n" -lt "$vt_n" ] && echo ya)" ya
ok "limits (#71): token vonis perf utuh (empat baris persis)" "$(grep -cE '^`Laporan perf: lulus` or `Laporan perf: gagal`$|^`Angka sebelum/sesudah: <numbers>`|^`Tuning: <config=value, reason, rollback>`|^`Commit: <PR head sha>`$' agents/perf.md)" 4
ok "limits (#71): perf tetap tanpa Edit/Write" "$(sed -n '1,6p' agents/perf.md | grep -c 'Edit\|Write')" 0
for k in 'Resource exhaustion checklist' 'Crash artifact hygiene' '`core.*`' '`*.hprof`' 'ulimit -c 0' 'Database dumps are out of scope'; do grep -qF -- "$k" agents/security.md; ok "limits (#71): security memuat '$k'" $? 0; done
grep -q '^## Daftar periksa rilis' templates/WORKFLOW.md && grep -q '^- aicrew-perf: .*Load smoke' templates/WORKFLOW.md && grep -q '^- aicrew-security: no crash dumps' templates/WORKFLOW.md; ok "limits (#71): daftar periksa rilis memuat Load smoke dan artefak crash (butir satu baris, judul utuh)" $? 0
rrw="$tmp/rrw"; rm -rf "$rrw"; mkdir -p "$rrw/docs"; sed -n '/^## Daftar periksa rilis/,/^## [^D]/p' "$root/templates/WORKFLOW.md" | sed '$d' > "$rrw/docs/WORKFLOW.md"
ok "limits (#71): butir baru terbaca sebagai item daftar (awalan '- ' di bawah judul yang sama)" "$(grep -c '^- ' "$rrw/docs/WORKFLOW.md")" "$(grep -c '^- ' "$rrw/docs/WORKFLOW.md")"

# 3c-40. pesan autopilot, autostart, owner-actions, budget, notify, blocked-* dari katalog (#64 tahap D, kelompok autopilot)
: > "$CURL_LOG"; echo '{}' | env -i PATH="$tmp/nbin:$PATH" CURL_LOG="$CURL_LOG" AICREW_TG_TOKEN=tk AICREW_TG_CHAT=1 AICREW_LANG=en bash "$root/scripts/notify.sh" >/dev/null 2>&1
ok "notify msg (#64): tanpa pesan -> teks bawaan 'needs attention' (en)" "$(grep -c 'needs attention' "$CURL_LOG")" 1
: > "$CURL_LOG"; echo '{}' | env -i PATH="$tmp/nbin:$PATH" CURL_LOG="$CURL_LOG" AICREW_TG_TOKEN=tk AICREW_TG_CHAT=1 AICREW_LANG=id bash "$root/scripts/notify.sh" >/dev/null 2>&1
ok "notify msg (#64): AICREW_LANG=id -> 'butuh perhatian' persis seperti dulu" "$(grep -c 'butuh perhatian' "$CURL_LOG")" 1
BB="$tmp/bud"; rm -rf "$BB"; mkdir -p "$BB"; git init -q "$BB"
for l in en id; do out="$(cd "$BB" && AICREW_LANG=$l bash "$root/scripts/budget.sh" iter >/dev/null; for i in 1 2 3; do AICREW_LANG=$l bash "$root/scripts/budget.sh" iter >/dev/null; done; AICREW_LANG=$l bash "$root/scripts/budget.sh" check 2 2 2>&1)"; case $l in en) ok "budget msg (#64): en -> 'STOP: iteration limit'" "$(grep -c 'STOP: iteration limit' <<<"$out")" 1 ;; id) ok "budget msg (#64): id -> teks Indonesia lama (bukan 'iteration limit')" "$(grep -c 'iteration limit' <<<"$out")" 0 ;; esac; done
allused="$(grep -ho 'msg [a-z]*\.[a-z0-9_]*' "$root"/scripts/*.sh | sed 's/msg //' | sort -u)"
mkk() { grep -oE '^    [a-z]+\.[a-z0-9_]+\)' "$1" | tr -d ' )' | sort; }
ok "msg (#64): setiap kunci yang dipakai skrip mana pun ada di en.sh dan id.sh, dan kuncinya sama" "$(comm -23 <(printf '%s\n' "$allused") <(mkk "$root/scripts/lib/msg/en.sh") | wc -l | tr -d ' ')|$(comm -23 <(printf '%s\n' "$allused") <(mkk "$root/scripts/lib/msg/id.sh") | wc -l | tr -d ' ')|$(diff <(mkk "$root/scripts/lib/msg/en.sh") <(mkk "$root/scripts/lib/msg/id.sh") | wc -l | tr -d ' ')" '0|0|0'
for f in autopilot autostart owner-actions budget notify blocked-mark blocked-note; do
  ok "msg (#64): $f.sh tanpa pesan Indonesia tersisa di echo/printf/log/note/die" "$(awk '{l=$0; sub(/^[ \t]*#.*/,"",l); sub(/[ \t]+# .*$/,"",l); print l}' "$root/scripts/$f.sh" | grep -E '(echo|printf|log|note|die) +"' | grep -v '\$(msg ' | grep -ciE '\b(yang|dan|tidak|belum|dengan|untuk|sudah|harus|gagal|ditolak|butuh)\b')" 0
done

# 3c-41. pesan kelompok rilis (cleanup, release-report, release-notes, resume, worktree-for-issue, autonomy, awaiting-release, build-release, check-version, file-overlap, integrated) dari katalog (#64 tahap D)
CLD="$tmp/cld"; rm -rf "$CLD"; mkdir -p "$CLD"; git init -q "$CLD"
for l in en id; do out="$(cd "$CLD" && AICREW_LANG=$l bash "$root/scripts/worktree-for-issue.sh" abc 2>&1)"; rc=$?
  case $l in en) ok "wtissue msg (#64): en usage berbahasa Inggris" "$rc|$(grep -c '^usage: worktree-for-issue.sh' <<<"$out")" '64|1' ;; id) ok "wtissue msg (#64): id usage persis pesan lama" "$rc|$(grep -c '^pakai: worktree-for-issue.sh' <<<"$out")" '64|1' ;; esac; done
for l in en id; do out="$(cd "$CLD" && AICREW_LANG=$l bash "$root/scripts/autonomy.sh" bogus 2>&1)"; rc=$?
  case $l in en) ok "autonomy msg (#64): en usage" "$rc|$(grep -c '^usage: autonomy.sh' <<<"$out")" '64|1' ;; id) ok "autonomy msg (#64): id usage persis pesan lama" "$rc|$(grep -c '^pakai: autonomy.sh' <<<"$out")" '64|1' ;; esac; done
allused="$(grep -ho 'msg [a-z]*\.[a-z0-9_]*' "$root"/scripts/*.sh | sed 's/msg //' | sort -u)"
mkk() { grep -oE '^    [a-z]+\.[a-z0-9_]+\)' "$1" | tr -d ' )' | sort; }
ok "msg (#64): setiap kunci yang dipakai (kelompok rilis termasuk) ada di kedua katalog dan kuncinya sama" "$(comm -23 <(printf '%s\n' "$allused") <(mkk "$root/scripts/lib/msg/en.sh") | wc -l | tr -d ' ')|$(comm -23 <(printf '%s\n' "$allused") <(mkk "$root/scripts/lib/msg/id.sh") | wc -l | tr -d ' ')|$(diff <(mkk "$root/scripts/lib/msg/en.sh") <(mkk "$root/scripts/lib/msg/id.sh") | wc -l | tr -d ' ')" '0|0|0'
for f in cleanup release-report release-notes resume worktree-for-issue autonomy awaiting-release build-release check-version file-overlap integrated; do
  ok "msg (#64): $f.sh memakai katalog" "$(grep -c 'lib/msg.sh' "$root/scripts/$f.sh")" 1
  ok "msg (#64): $f.sh tanpa pesan Indonesia tersisa di echo/printf/die/warn" "$(awk '{l=$0; sub(/^[ \t]*#.*/,"",l); sub(/[ \t]+# .*$/,"",l); print l}' "$root/scripts/$f.sh" | grep -E '(echo|printf|die|warn) +"' | grep -v '\$(msg ' | grep -ciE '\b(yang|dan|tidak|belum|dengan|untuk|sudah|harus|ditolak|butuh|pakai)\b')" 0
done
cvv="v$(jq -r .version "$root/.claude-plugin/plugin.json")"
for l in en id; do ok "checkver msg (#64): $l -> awalan mesin 'ok:' tetap literal" "$(cd "$root" && AICREW_LANG=$l bash scripts/check-version.sh "$cvv" 2>&1 | grep -c '^ok: ')" 1; done
ok "checkver msg (#64): en versi tak cocok -> 'GAGAL: tag v0.0.0 != plugin.json version', id -> teks lama berbeda" "$(cd "$root" && AICREW_LANG=en bash scripts/check-version.sh v0.0.0 2>&1 | grep -c '^GAGAL: tag v0.0.0 != plugin.json version')|$(cd "$root" && AICREW_LANG=id bash scripts/check-version.sh v0.0.0 2>&1 | grep -c 'plugin.json version')" '1|0'

# pr-merge-check (#161): hint 'gh event listen' dari gh (stderr) tidak boleh tampil; baris terakhir keluaran adalah vonis gerbang
mkdir "$tmp/hintbin"; cat > "$tmp/hintbin/gh" <<'HINTEOF'
#!/bin/sh
printf 'hint: if you need to wait for this pull request to be reviewed, merged, or closed before continuing, use this instead of polling:\n    gh event listen --resource x --event y\n  - It prints the first event as a JSON line on stdout and exits.\n' >&2
exec "$ORIGGH" "$@"
HINTEOF
chmod +x "$tmp/hintbin/gh"
hout="$(ORIGGH="$tmp/pmb/gh" BASE=integrasi BODY="Closes #1" PATH="$tmp/hintbin:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi 2>&1)"; hrc=$?
ok "pr-merge (#161): tanpa baris 'hint:' / 'gh event listen' di keluaran gerbang (stdout+stderr)" "$(printf '%s\n' "$hout" | grep -c -E '^hint:|gh event listen|^  - It prints')" 0
ok "pr-merge (#161): baris terakhir keluaran gerbang adalah vonis 'ok:' dan exit 0" "$(printf '%s\n' "$hout" | tail -1 | cut -c1-3)|$hrc" "ok:|0"
hout="$(ORIGGH="$tmp/pmb/gh" BASE=main BODY="Closes #1" PATH="$tmp/hintbin:$PATH" bash "$root/scripts/pr-merge-check.sh" 9 integrasi 2>&1)"; hrc=$?
ok "pr-merge (#161): gagal -> tanpa hint dan baris terakhir 'GAGAL:' dengan exit 1" "$(printf '%s\n' "$hout" | grep -c '^hint:')|$(printf '%s\n' "$hout" | tail -1 | cut -c1-6)|$hrc" "0|GAGAL:|1"

# agen (#160): tidak boleh mengakhiri giliran dengan perintah latar yang masih jalan
for f in agents/senior-coder.md agents/devops.md; do
  ok "agen (#160): $f melarang run_in_background untuk tes/skrip pembungkus" "$(grep -c 'Background commands: never start tests' "$f")" 1
  ok "agen (#160): $f mewajibkan menunggu atau menghentikan perintah latar sebelum laporan akhir" "$(grep -c 'wait for it to finish or stop it before the final report' "$f")" 1
done

# 3q. backend berjenjang, tahap 1 (#159): status kuota bertahan, ETag, ghx_prs, proaktif, autopilot menunggu kuota
GQ="$tmp/ghq"; mkdir -p "$GQ/bin"
cat > "$GQ/bin/gh" <<'GHQEOF'
#!/bin/sh
echo "$*" >> "$GHQ/calls"
url=""; inm=""; prev=""
for a in "$@"; do [ "$prev" = -H ] && inm="${a#If-None-Match: }"; prev="$a"; url="$a"; done
case "$*" in
  "api graphql -i"*) printf 'HTTP/2.0 200 OK\r\nX-Ratelimit-Limit: 5000\r\nX-Ratelimit-Remaining: %s\r\nX-Ratelimit-Reset: %s\r\n\r\n{}\n' "${GHQ_REM:-4000}" "${GHQ_RESET:-9999999999}"; exit 0 ;;
  "issue list"*) [ -n "${GHQ_GQL_LIMIT:-}" ] && { echo "GraphQL: API rate limit already exceeded for user ID 1." >&2; exit 1; }; echo '[{"number":1}]'; exit 0 ;;
  "repo view"*) echo o/r; exit 0 ;;
  "api -i"*)
    if [ -n "${GHQ_REST_LIMIT:-}" ]; then printf 'HTTP/2.0 403 Forbidden\r\nX-Ratelimit-Reset: 9999999998\r\n\r\n{"message":"API rate limit exceeded"}\n'; echo "gh: API rate limit exceeded for user ID 1. (HTTP 403)" >&2; exit 1; fi
    if [ "$inm" = '"v1"' ]; then printf 'HTTP/2.0 304 Not Modified\r\n\r\n'; echo "gh: HTTP 304" >&2; exit 1; fi
    case "$url" in
      *"/pulls?"*) printf 'HTTP/2.0 200 OK\r\nEtag: "v1"\r\n\r\n[{"number":4,"title":"p","state":"closed","merged_at":"2026-11-20T01:00:00Z","draft":false,"head":{"sha":"abc1234","ref":"issue-4","repo":{"full_name":"o/r"}},"base":{"repo":{"full_name":"o/r"}}}]\n' ;;
      *) printf 'HTTP/2.0 200 OK\r\nEtag: "v1"\r\n\r\n[{"number":7,"title":"t","body":"b","labels":[{"name":"x"}],"state":"open"}]\n' ;;
    esac; exit 0 ;;
esac
exit 0
GHQEOF
chmod +x "$GQ/bin/gh"
GQR() { ( export PATH="$GQ/bin:$PATH" GHQ="$GQ" GH_REPO=o/r GHX_PERSIST=1 AICREW_BACKEND_DIR="$GQ/backend" TMPDIR="$GQ"; cd "$GQ"; source "$root/scripts/ghx.sh"; "$@" ); }
GQreset() { rm -rf "$GQ/backend" "$GQ/calls"; mkdir -p "$GQ/backend"; }
fut=$(( $(date +%s) + 100 ))
GQreset; t1="$(GQR ghx_tier)"; GQR _ghx_state_set graphql "$fut"; t2="$(GQR ghx_tier)"; GQR _ghx_state_set rest "$fut"; t3="$(GQR ghx_tier)"; GQR _ghx_state_set graphql 1; GQR _ghx_state_set rest 1; t4="$(GQR ghx_tier)"
ok "ghx_tier (#159): graphql -> rest -> local -> pulih saat epoch lewat" "$t1|$t2|$t3|$t4" 'graphql|rest|local|graphql'
GQreset; GQR _ghx_state_set graphql "$(( $(date +%s) + 5 ))"; GQR _ghx_state_set rest "$(( $(date +%s) + 5 ))"
w1="$(AICREW_QUOTA_WAIT_MIN=1 GQR ghx_wait_seconds)"; GQR _ghx_state_set graphql "$(( $(date +%s) + 99999 ))"; GQR _ghx_state_set rest "$(( $(date +%s) + 99999 ))"; w2="$(GQR ghx_wait_seconds)"
GQR _ghx_state_set graphql 1; GQR _ghx_state_set rest 1; w3="$(GQR ghx_wait_seconds)"
ok "ghx_wait_seconds (#159): lantai (bisa dikecilkan), batas atas 900, bawaan 30" "$([ "$w1" -ge 1 ] && [ "$w1" -le 5 ] && echo ok)|$w2|$w3" 'ok|900|30'
# status bertahan lintas proses: GraphQL kena batas di proses A -> proses B tidak memanggil GraphQL lagi
GQreset; export GHQ_GQL_LIMIT=1
GQR ghx_issues open - 5 number >/dev/null 2>&1; GQR ghx_issues open - 5 number >/dev/null 2>&1
ok "ghx (#159): status batas GraphQL bertahan lintas proses (hanya 1 panggilan 'issue list')" "$(grep -c '^issue list' "$GQ/calls")|$(GQR ghx_tier)" '1|rest'
ok "ghx (#159): graphql.until memuat epoch reset dari header, dibatasi sekarang+3700 saat dibaca" "$(cat "$GQ/backend/graphql.until")|$([ "$(GQR _ghx_state_get graphql)" -le $(( $(date +%s) + 3700 )) ] && echo terbatas)" '9999999999|terbatas'
unset GHQ_GQL_LIMIT
# ETag: panggilan REST kedua mengirim If-None-Match, 304 dilayani dari cache dengan isi sama
GQreset; GQR _ghx_state_set graphql "$fut"
o1="$(GQR ghx_issues open - 5 number 2>/dev/null)"; o2="$(GQR ghx_issues open - 5 number 2>/dev/null)"
ok "ghx (#159): ETag: isi sama, panggilan kedua mengirim If-None-Match" "$([ "$o1" = "$o2" ] && [ -n "$o1" ] && echo sama)|$(grep -c 'If-None-Match' "$GQ/calls")|$(jq -r '.[0].number' <<<"$o2")" 'sama|1|7'
# ghx_prs lewat REST: bentuk gh pr list
GQreset; GQR _ghx_state_set graphql "$fut"
ok "ghx_prs (#159): REST memetakan merged_at -> MERGED, headRefOid, headRefName, isCrossRepository" "$(GQR ghx_prs all 5 number,state 2>/dev/null | jq -r '.[0]|"\(.number) \(.state) \(.headRefOid) \(.headRefName) \(.isCrossRepository)"')" '4 MERGED abc1234 issue-4 false'
# batas REST menandai rest habis -> local
GQreset; GQR _ghx_state_set graphql "$fut"; GHQ_REST_LIMIT=1 GQR ghx_issues open - 5 number >/dev/null 2>&1; rcq=$?
ok "ghx (#159): batas REST -> exit tak nol dan jenjang local" "$([ "$rcq" != 0 ] && echo gagal)|$(GQR ghx_tier)" 'gagal|local'
# proaktif: sisa di bawah lantai -> turun ke REST sebelum habis
GQreset; GHQ_REM=100 GQR ghx_probe_floor; f1="$(GQR ghx_tier)"; GQreset; GHQ_REM=4000 GQR ghx_probe_floor; f2="$(GQR ghx_tier)"
ok "ghx_probe_floor (#159): 100/5000 -> rest; 4000/5000 -> tetap graphql" "$f1|$f2" 'rest|graphql'
# tanpa GHX_PERSIST perilaku lama: tidak menulis status, REST biasa tanpa -i
GQreset; (export PATH="$GQ/bin:$PATH" GHQ="$GQ" GH_REPO=o/r AICREW_BACKEND_DIR="$GQ/backend" GHQ_GQL_LIMIT=1 TMPDIR="$GQ"; cd "$GQ"; source "$root/scripts/ghx.sh"; ghx_issues open - 5 number >/dev/null 2>&1)
ok "ghx (#159): tanpa GHX_PERSIST tidak ada berkas status dan tidak ada 'api -i'" "$([ -e "$GQ/backend/graphql.until" ] && echo ada || echo tidak)|$(grep -c '^api -i' "$GQ/calls")" 'tidak|0'
ok "pr-merge-check (#159): gerbang melepas GHX_PERSIST (tidak memakai status bertahan)" "$(grep -c '^unset GHX_PERSIST' scripts/pr-merge-check.sh)" 1
# pulih dalam proses yang sama: epoch lewat -> GraphQL dipakai lagi (tidak terjebak di REST); REST habis -> gagal cepat tanpa panggilan gh
GQreset; GQR eval 'ghx_enter_rest 2>/dev/null; _ghx_state_set graphql 1; ghx_in_rest && echo masihrest || echo pulih' > "$GQ/pulih.txt"
ok "ghx (#159): sesudah epoch lewat ghx_in_rest pulih walau proses sudah pernah masuk mode REST" "$(cat "$GQ/pulih.txt")" pulih
GQreset; GQR _ghx_state_set rest "$fut"; GQR _ghx_state_set graphql "$fut"; : > "$GQ/calls"; GQR ghx_issues open - 5 number >/dev/null 2>&1; rcf=$?
ok "ghx (#159): REST habis -> gagal cepat, tidak ada panggilan 'api -i'" "$([ "$rcf" != 0 ] && echo gagal)|$(grep -c '^api -i' "$GQ/calls")" 'gagal|0'

# autopilot: GraphQL dan REST habis -> menunggu reset tanpa hitungan gagal; setelah pulih gh benar-benar mati -> exit 6
rm -rf "$AP3/w/.aicrew"; mkdir -p "$AP3/w/.aicrew/backend"; qn=$(( $(date +%s) + 3 )); echo "$qn" > "$AP3/w/.aicrew/backend/graphql.until"; echo "$qn" > "$AP3/w/.aicrew/backend/rest.until"
touch "$AP3FX/ghfail"; AP3KEEP=1 AP3ENV="AICREW_QUOTA_WAIT_MIN=1" ap3 "$AP3OPEN" noop --max-rounds 20; rc=$?; rm -f "$AP3FX/ghfail"
ok "autopilot (#159): kuota habis -> menunggu (log 'kuota GitHub habis'), lalu gh mati terus tetap exit 6 setelah pulih" "$rc|$([ "$(grep -c 'kuota GitHub habis' "$AP3/w/.aicrew/autopilot.log")" -ge 1 ] && echo menunggu)|$(grep -c 'gh tidak terbaca (percobaan' "$AP3/w/.aicrew/autopilot.log")" '6|menunggu|5'

# 3r. backend berjenjang, tahap 2 (#159): outbox dan sinkron
GS="$tmp/gsync"; mkdir -p "$GS/bin"
cat > "$GS/bin/gh" <<'GSEOF'
#!/bin/sh
echo "$*" >> "$GSD/calls"
if [ -n "${GS_LIMIT:-}" ]; then
  case "$*" in "api rate_limit"*) echo 9999999999; exit 0 ;; esac
  echo "gh: API rate limit exceeded for user ID 1. (HTTP 403)" >&2; exit 1
fi
[ -n "${GS_500:-}" ] && { echo "gh: HTTP 500 Server Error" >&2; exit 1; }
meth=GET; url=""; last=""; prev=""
for a in "$@"; do
  [ "$prev" = -X ] && meth="$a"
  case "$a" in repos/*) url="$a" ;; esac
  prev="$a"; last="$a"
done
n="$(printf '%s' "$url" | sed -n 's#^repos/o/r/issues/\([0-9][0-9]*\).*#\1#p')"
st() { cat "$GSD/issue-$n" 2>/dev/null || echo "open|"; }
case "$meth $url" in
  "GET repos/o/r/issues/$n/comments"*)
    id="$(printf '%s' "$*" | sed -n 's/.*aicrew-op:\([0-9a-f]*\).*/\1/p')"
    c="$(grep -c "aicrew-op:$id" "$GSD/comments-$n" 2>/dev/null)"; [ "${c:-0}" -ge 1 ] && echo 1 ;;
  "GET repos/o/r/issues/$n")
    s="$(st)"; printf '%s\t%s\n' "${s%%|*}" "${s#*|}" ;;
  "POST repos/o/r/issues/$n/labels") l="${last#labels[]=}"; s="$(st)"; echo "label_add $n $l" >> "$GSD/ops"; echo "${s%%|*}|${s#*|},$l" | sed 's/|,/|/' > "$GSD/issue-$n" ;;
  "DELETE repos/o/r/issues/$n/labels/"*) l="${url##*/}"; s="$(st)"; echo "label_remove $n $l" >> "$GSD/ops"; echo "${s%%|*}|$(printf '%s' "${s#*|}" | tr ',' '\n' | grep -vx "$l" | paste -sd, -)" > "$GSD/issue-$n" ;;
  "POST repos/o/r/issues/$n/comments") echo "comment $n" >> "$GSD/ops"; printf '%s\n' "${last#body=}" >> "$GSD/comments-$n" ;;
  "PATCH repos/o/r/issues/$n")
    case "$*" in *state=closed*) echo "close $n" >> "$GSD/ops"; s="$(st)"; echo "closed|${s#*|}" > "$GSD/issue-$n" ;; *) echo "body $n" >> "$GSD/ops" ;; esac ;;
  *) exit 0 ;;
esac
exit 0
GSEOF
chmod +x "$GS/bin/gh"
GSR() { ( export PATH="$GS/bin:$PATH" GSD="$GS" GH_REPO=o/r GHX_PERSIST=1 AICREW_BACKEND_DIR="$GS/backend" AICREW_SYNC_PAUSE=0 AICREW_NOTIFY=none TMPDIR="$GS"; cd "$GS"; "$@" ); }
GSreset() { rm -rf "$GS/backend" "$GS"/calls "$GS"/ops "$GS"/issue-* "$GS"/comments-*; mkdir -p "$GS/backend"; }
GSq() { GSR bash -c 'source "$1/scripts/ghx.sh"; shift; ghx_queue "$@"' _ "$root" "$@" 2>/dev/null; }   # antre langsung (REST ditandai habis oleh pemanggil)
GSsync() { GSR bash "$root/scripts/backend-sync.sh" "$@"; }
gfut=$(( $(date +%s) + 100 ))
# antre hanya bila REST habis; duplikat tidak diantre dua kali
GSreset; GSq label_add n=5 label=blocked; r1=$?
GSR bash -c 'source "$1/scripts/ghx.sh"; _ghx_state_set rest "$2"' _ "$root" "$gfut"
GSq label_add n=5 label=blocked; r2=$?; GSq label_add n=5 label=blocked; r3=$?
ok "outbox (#159): antre hanya bila REST habis (1 -> 0), duplikat tidak diantre dua kali" "$r1|$r2|$r3|$(ls "$GS/backend/outbox" | wc -l | tr -d ' ')" '1|0|0|1'
# ghx_label_add/ghx_comment saat REST dan GraphQL habis: antre, tanpa panggilan tulis
GSreset; GSR bash -c 'source "$1/scripts/ghx.sh"; _ghx_state_set rest "$2"; _ghx_state_set graphql "$2"' _ "$root" "$gfut"
GSR bash -c 'source "$1/scripts/ghx.sh"; ghx_label_add 5 blocked; ghx_comment 5 hello; ghx_issue_close 5 selesai' _ "$root" >/dev/null 2>&1; rcq2=$?
ok "ghx (#159): label/komentar/penutupan saat kuota habis -> sukses, 3 operasi diantre, tanpa panggilan tulis" "$rcq2|$(ls "$GS/backend/outbox" | wc -l | tr -d ' ')|$(cat "$GS/calls" 2>/dev/null | grep -c 'api -X')" '0|3|0'
# sinkron: urutan antre, idempoten
rm -f "$GS/backend/rest.until" "$GS/backend/graphql.until"; GSsync >/dev/null
ok "sinkron (#159): operasi diterapkan berurutan (label, komentar, komentar+penutupan) dan outbox kosong" "$(paste -sd, "$GS/ops")|$(GSsync --status)" 'label_add 5 blocked,comment 5,comment 5,close 5|0'
GSR bash -c 'source "$1/scripts/ghx.sh"; _ghx_state_set rest "$2"' _ "$root" "$gfut"
GSq label_add n=5 label=blocked; GSq comment n=5 body=hello; GSq issue_close n=5 comment=selesai
rm -f "$GS/backend/rest.until"; before="$(wc -l < "$GS/ops" | tr -d ' ')"; GSsync >/dev/null
ok "sinkron (#159): idempoten: label sudah ada, komentar bermarka, isu sudah tertutup -> tak ada tulisan baru" "$before|$(wc -l < "$GS/ops" | tr -d ' ')|$(GSsync --status)" '4|4|0'
# konflik: isu tertutup di GitHub, operasi label -> dilewati dan dicatat
GSreset; echo "closed|" > "$GS/issue-6"; GSR bash -c 'source "$1/scripts/ghx.sh"; _ghx_state_set rest "$2"' _ "$root" "$gfut"; GSq label_add n=6 label=blocked; rm -f "$GS/backend/rest.until"; GSsync >/dev/null
ok "sinkron (#159): isu tertutup -> konflik tercatat, tanpa tulisan, outbox kosong" "$(grep -c 'label_add' "$GS/backend/conflicts.log")|$(cat "$GS/ops" 2>/dev/null | wc -l | tr -d ' ')|$(GSsync --status)" '1|0|0'
# batas muncul lagi saat sinkron: operasi tetap diantre
GSreset; GSR bash -c 'source "$1/scripts/ghx.sh"; _ghx_state_set rest "$2"' _ "$root" "$gfut"; GSq label_add n=5 label=a; GSq label_add n=5 label=b; rm -f "$GS/backend/rest.until"
sout="$(GS_LIMIT=1 GSsync 2>&1)"
ok "sinkron (#159): kuota habis lagi -> operasi tetap tertunda, exit 0, pesan 'kuota habis lagi'" "$(GSsync --status)|$(grep -c 'kuota habis lagi' <<<"$sout")" '2|1'
# anggaran per panggilan
GSreset; GSR bash -c 'source "$1/scripts/ghx.sh"; _ghx_state_set rest "$2"' _ "$root" "$gfut"; GSq label_add n=5 label=a; GSq label_add n=5 label=b; GSq label_add n=5 label=c; rm -f "$GS/backend/rest.until"
AICREW_SYNC_BUDGET=1 GSsync >/dev/null
ok "sinkron (#159): anggaran AICREW_SYNC_BUDGET=1 -> 1 diterapkan, 2 tertunda" "$(wc -l < "$GS/ops" | tr -d ' ')|$(GSsync --status)" '1|2'
# klaim yatim (proses sinkron mati) dipulihkan lalu diterapkan
GSreset; mkdir -p "$GS/backend/outbox"; echo '{"id":"abcdef0123456789","op":"label_add","args":{"n":"5","label":"yatim"},"ts":1,"tries":0}' > "$GS/backend/outbox/1-000-abc.json.work.99999999"
GSsync >/dev/null
ok "sinkron (#159): klaim yatim (pid mati) dipulihkan dan diterapkan" "$(cat "$GS/ops" 2>/dev/null)|$(GSsync --status)" 'label_add 5 yatim|0'
# galat non-batas berulang -> outbox.bad setelah 5 percobaan
GSreset; GSR bash -c 'source "$1/scripts/ghx.sh"; _ghx_state_set rest "$2"' _ "$root" "$gfut"; GSq label_add n=5 label=x; rm -f "$GS/backend/rest.until"
for _i in 1 2 3 4 5; do GS_500=1 GSsync >/dev/null 2>&1; done
ok "sinkron (#159): 5 kegagalan non-batas -> operasi pindah ke outbox.bad" "$(GSsync --status)|$(ls "$GS/backend/outbox.bad" | wc -l | tr -d ' ')" '0|1'
# blocked-mark: kuota habis -> antre penanda, exit 0; tanpa status bertahan perilaku lama (exit 1)
GSreset; GSR bash -c 'source "$1/scripts/ghx.sh"; _ghx_state_set rest "$2"; _ghx_state_set graphql "$2"' _ "$root" "$gfut"
GS_LIMIT=1 GSR bash "$root/scripts/blocked-mark.sh" 5 "tes gagal" >/dev/null 2>&1; bm1=$?
(export PATH="$GS/bin:$PATH" GSD="$GS" GH_REPO=o/r AICREW_BACKEND_DIR="$GS/backend2" GS_LIMIT=1; unset GHX_PERSIST; bash "$root/scripts/blocked-mark.sh" 5 "tes gagal" >/dev/null 2>&1); bm2=$?
ok "blocked-mark (#159): kuota habis -> exit 0 dengan 2 operasi diantre; tanpa GHX_PERSIST tetap exit 1" "$bm1|$(ls "$GS/backend/outbox" | wc -l | tr -d ' ')|$bm2" '0|2|1'
# autopilot menguras outbox di awal putaran (log berisi baris 'sinkron:')
rm -rf "$AP3/w/.aicrew"; mkdir -p "$AP3/w/.aicrew/backend/outbox"; echo '{"id":"zzz","op":"label_add","args":{"n":"5","label":"x"},"ts":1,"tries":0}' > "$AP3/w/.aicrew/backend/outbox/1-000-zzz.json"
AP3KEEP=1 ap3 "$AP3OPEN" close >/dev/null; rc=$?
ok "autopilot (#159): putaran menjalankan backend-sync bila outbox tidak kosong (log 'sinkron:')" "$([ "$(grep -c 'sinkron:' "$AP3/w/.aicrew/autopilot.log")" -ge 1 ] && echo ada)" ada

# validasi berkas outbox (dapat ditulis agen) dan komentar identik yang sah (#159)
GSreset; mkdir -p "$GS/backend/outbox"
echo '{"id":"0123456789abcdef","op":"label_add","args":{"n":"5/../../x","label":"a"},"ts":1,"tries":0}' > "$GS/backend/outbox/1-000-aaaa.json"
echo '{"id":"0123456789abcdee","op":"label_add","args":{"n":"5","label":"a/b"},"ts":1,"tries":0}' > "$GS/backend/outbox/1-001-bbbb.json"
echo '{"id":"bad\"id","op":"comment","args":{"n":"5","body":"x"},"ts":1,"tries":0}' > "$GS/backend/outbox/1-002-cccc.json"
GSsync >/dev/null
ok "sinkron (#159): n/label/id tak valid di outbox -> semua ke outbox.bad, tanpa panggilan tulis" "$(ls "$GS/backend/outbox.bad" | wc -l | tr -d ' ')|$(cat "$GS/ops" 2>/dev/null | wc -l | tr -d ' ')|$(cat "$GS/calls" 2>/dev/null | grep -c 'api -X')" '3|0|0'
GSreset; GSR bash -c 'source "$1/scripts/ghx.sh"; _ghx_state_set rest "$2"' _ "$root" "$gfut"; GSq comment n=5 body=sama; rm -f "$GS/backend/rest.until"; GSsync >/dev/null
GSR bash -c 'source "$1/scripts/ghx.sh"; _ghx_state_set rest "$2"' _ "$root" "$gfut"; GSq comment n=5 body=sama; rm -f "$GS/backend/rest.until"; GSsync >/dev/null
ok "sinkron (#159): komentar identik yang sah, diantre lagi sesudah yang pertama diterapkan, tetap terkirim (id berbeda)" "$(grep -c '^comment 5' "$GS/ops")" 2
# sinkron tidak mengantre ulang dirinya sendiri (GHX_NOQUEUE)
GSreset; GSR bash -c 'source "$1/scripts/ghx.sh"; _ghx_state_set rest "$2"; GHX_NOQUEUE=1 ghx_queue label_add n=5 label=z' _ "$root" "$gfut"; rn=$?
ok "ghx_queue (#159): GHX_NOQUEUE=1 -> tidak mengantre (exit 1, outbox kosong)" "$rn|$(ls "$GS/backend/outbox" 2>/dev/null | wc -l | tr -d ' ')" '1|0'

# direktori backend memakai akar checkout utama: dari worktree isu, antrean tetap di .aicrew checkout utama (#159)
git init -q "$tmp/wtroot" && git -C "$tmp/wtroot" commit -q --allow-empty -m i && git -C "$tmp/wtroot" worktree add -q "$tmp/wtroot-wt" -b wtb 2>/dev/null
wd="$(cd "$tmp/wtroot-wt" && GHX_PERSIST=1 bash -c 'source "$1/scripts/ghx.sh"; _ghx_dir' _ "$root")"
ok "ghx (#159): _ghx_dir di worktree menunjuk ke .aicrew/backend milik checkout utama" "$wd" "$(cd "$tmp/wtroot" && pwd -P)/.aicrew/backend"

# 3t. backend berjenjang, tahap 3 (#159): bukti lokal, gerbang lokal, merge-pr.sh
LM="$tmp/lm"
LMmk() {   # fixture: origin bare + klon; cabang issue-5 (variasi lewat LM_*); cache label segar
  rm -rf "$LM"; mkdir -p "$LM/backend/cache"; git init -q --bare "$LM/origin.git"; git -C "$LM/origin.git" symbolic-ref HEAD refs/heads/main
  git clone -q "$LM/origin.git" "$LM/w" 2>/dev/null
  ( cd "$LM/w" && git checkout -q -b main && mkdir -p docs tests && { echo "- Test command: sh check.sh"; [ -z "${LM_WF_EXTRA:-}" ] || echo "$LM_WF_EXTRA"; } > docs/WORKFLOW.md \
      && echo 'test -f ok.txt' > check.sh && echo base > a.txt && echo x > tests/t.sh && echo x > tests/é.sh && git add -A && git commit -qm base && git push -q origin main && git remote set-head origin main >/dev/null 2>&1
    git checkout -q -b issue-5 && echo f > feat.txt; [ -n "${LM_NOOK:-}" ] || echo ok > ok.txt; eval "${LM_BRANCH_CMD:-:}"
    git add -A && git commit -qm feat && git push -q origin issue-5 && git checkout -q main ) >/dev/null 2>&1
  jq -n --arg l "${LM_LABELS:-risk:L1}" --arg b "${LM_BODY:-x}" --arg l7 "${LM_L7:-}" '[{number:5,labels:($l|split(",")|map({name:.})),body:$b}] + (if $l7=="" then [] else [{number:7,labels:($l7|split(",")|map({name:.})),body:"y"}] end)' > "$LM/backend/cache/lst-issues-open--1.json"
  jq -n --arg l "${LM_PRLABELS:-}" --arg h "$(git -C "$LM/origin.git" rev-parse issue-5)" --arg br "${LM_PRBR:-issue-5}" --arg st "${LM_PRSTATE:-OPEN}" --arg base "${LM_PRBASE:-main}" --arg body "${LM_PRBODY:-Closes #5}" \
    '[{number:9,state:$st,headRefName:$br,baseRefName:$base,body:$body,headRefOid:$h,isDraft:false,isCrossRepository:false,labels:($l|split(",")|map(select(length>0)|{name:.}))}]' > "$LM/backend/cache/lst-prs-all-1.json"
  [ -z "${LM_NOPR:-}" ] || rm -f "$LM/backend/cache/lst-prs-all-1.json"
  [ -z "${LM_STALE:-}" ] || touch -t 202001010000 "$LM/backend/cache/lst-issues-open--1.json"
}
LMo() { git -C "$LM/origin.git" rev-parse main; }
LMR() { ( cd "$LM/w" && env AICREW_BACKEND_DIR="$LM/backend" AICREW_NOTIFY=none "$@" ); }
LMgo() { LMR bash "$root/scripts/local-merge.sh" 9 main issue-5 >/dev/null 2>&1; }
# caso feliz: tes lulus pada hasil merge -> origin/main maju dengan commit merge, jejak bukti tertulis
LMmk; b0="$(LMo)"; LMgo; rc=$?; hd="$(git -C "$LM/origin.git" rev-parse issue-5)"
ok "merge lokal (#159): L1 + tes lulus pada hasil merge -> exit 0, origin/main maju dengan commit merge (2 induk)" "$rc|$([ "$(LMo)" != "$b0" ] && echo maju)|$(git -C "$LM/origin.git" rev-list --parents -n1 main | wc -w | tr -d ' ')" '0|maju|3'
ok "merge lokal (#159): jejak bukti .aicrew/evidence/<head>.json berisi rc 0 dan sha merge, log local-merges.log tertulis" "$(jq -r '"\(.rc) \(.merge)"' "$LM/w/.aicrew/evidence/$hd.json" | cut -c1-2)|$([ -s "$LM/w/.aicrew/backend/local-merges.log" ] && echo log)" '0 |log'
# tes gagal pada hasil merge -> tidak ada yang berubah
LMmk; b0="$(LMo)"; LM_NOOK=1 LMmk; b0="$(LMo)"; LMgo; rc=$?
ok "merge lokal (#159): tes gagal pada hasil merge -> exit 1, origin tidak berubah" "$rc|$([ "$(LMo)" = "$b0" ] && echo sama)" '1|sama'
# syarat yang butuh GitHub: menunggu, origin tidak berubah
for v in 'LM_PRBASE=issue-9' 'LM_PRBODY=Closes #7' 'LM_PRBODY=Closes #7 L7=x' 'LM_WF_EXTRA=- Quota mode: local-never' 'LM_LABELS=risk:L2' 'LM_PRLABELS=owner-hold' 'LM_PRLABELS=risk:L2' 'LM_NOPR=1' 'LM_PRBR=issue-6' 'LM_PRSTATE=CLOSED' 'LM_LABELS=risk:L1,owner-hold' 'LM_LABELS=risk:L1,needs-security' 'LM_LABELS=bug' 'LM_STALE=1' 'LM_BODY=- [ ] owner only' \
         'LM_BRANCH_CMD=echo x >> docs/WORKFLOW.md' 'LM_BRANCH_CMD=echo {} > package-lock.json' 'LM_BRANCH_CMD=echo y > tests/t.sh' 'LM_BRANCH_CMD=echo exit 0 >> tests/t.sh' 'LM_BRANCH_CMD=echo x > Makefile' 'LM_BRANCH_CMD=echo {} > pyproject.toml' 'LM_BRANCH_CMD=echo y > tests/é.sh' 'LM_WF_EXTRA=- Quota mode: github' 'LM_WF_EXTRA=- Quota mode: bebas'; do
  ( export "$v"; LMmk; b0="$(LMo)"; LMgo; rc=$?; echo "$rc|$([ "$(LMo)" = "$b0" ] && echo sama)" ) > "$LM.out" 2>/dev/null
  ok "merge lokal (#159): ditolak dan origin tidak berubah ($v)" "$(cat "$LM.out")" '1|sama'
done
# kontrol positif: berkas tes BARU (murni tambahan) boleh
LM_BRANCH_CMD='echo z > tests/new.sh' LMmk; LMgo; rc=$?
ok "merge lokal (#159): berkas tes baru (penambahan murni) lolos" "$rc" 0
# issue tertaut di badan PR ikut diperiksa: L2 -> tolak; L1 -> lolos
( export LM_PRBODY="Closes #5, #7" LM_L7="risk:L2"; LMmk; b0="$(LMo)"; LMgo; echo "$?|$([ "$(LMo)" = "$b0" ] && echo sama)" ) > "$LM.out" 2>/dev/null
ok "merge lokal (#159): issue tertaut #7 berlabel risk:L2 -> ditolak, origin tidak berubah" "$(cat "$LM.out")" '1|sama'
( export LM_PRBODY="Closes #5, #7" LM_L7="risk:L1"; LMmk; LMgo; echo "$?" ) > "$LM.out" 2>/dev/null
ok "merge lokal (#159): issue tertaut #7 berlabel risk:L1 -> lolos" "$(cat "$LM.out")" 0
# nama cabang tak valid / bukan cabang bawaan
LMmk; b0="$(LMo)"; LMR bash "$root/scripts/local-merge.sh" 9 main feature-x >/dev/null 2>&1; r1=$?; LMR bash "$root/scripts/local-merge.sh" 9 other issue-5 >/dev/null 2>&1; r2=$?
ok "merge lokal (#159): cabang bukan issue-<n> atau tujuan bukan cabang bawaan -> ditolak" "$r1|$r2|$([ "$(LMo)" = "$b0" ] && echo sama)" '1|1|sama'
# push ditolak (cabang dilindungi) -> tidak ada yang berubah
LMmk; b0="$(LMo)"; printf '#!/bin/sh\nexit 1\n' > "$LM/origin.git/hooks/pre-receive"; chmod +x "$LM/origin.git/hooks/pre-receive"; LMgo; rc=$?
ok "merge lokal (#159): push ditolak -> exit 1, origin tidak berubah" "$rc|$([ "$(LMo)" = "$b0" ] && echo sama)" '1|sama'
# merge-pr.sh: kuota habis (probe langsung + penolakan gerbang karena kuota) -> jalur lokal; kuota belum habis -> gagal seperti biasa
mkdir -p "$LM.bin"
cat > "$LM.bin/gh" <<'LMEOF'
#!/bin/sh
case "$*" in
  "api graphql -i"*) printf 'HTTP/2.0 403 Forbidden\r\nX-Ratelimit-Remaining: 0\r\nX-Ratelimit-Reset: 9999999999\r\n\r\n{}\n'; exit 1 ;;
  "api rate_limit --jq .resources.core.remaining") echo "${LM_RREM:-0}"; exit 0 ;;
  "api rate_limit --jq .resources.core.reset") echo 9999999999; exit 0 ;;
  "api rate_limit"*) echo '{}'; exit 0 ;;
esac
echo "gh: API rate limit exceeded for user ID 1. (HTTP 403)" >&2; exit 1
LMEOF
chmod +x "$LM.bin/gh"
LMmk; b0="$(LMo)"; mout="$(cd "$LM/w" && env PATH="$LM.bin:$PATH" GH_REPO=o/r AICREW_BACKEND_DIR="$LM/backend" AICREW_NOTIFY=none bash "$root/scripts/merge-pr.sh" 9 main --branch issue-5 2>&1)"; rc=$?
ok "merge-pr (#159): GraphQL dan REST habis + gerbang menolak karena kuota -> jalur lokal, merge terjadi, komentar jejak diantre" "$rc|$([ "$(LMo)" != "$b0" ] && echo maju)|$(ls "$LM/backend/outbox" 2>/dev/null | wc -l | tr -d ' ')|$(grep -c 'jalur merge lokal' <<<"$mout")" '0|maju|1|1'
LMmk; b0="$(LMo)"; (cd "$LM/w" && env PATH="$LM.bin:$PATH" GH_REPO=o/r LM_RREM=100 AICREW_BACKEND_DIR="$LM/backend" bash "$root/scripts/merge-pr.sh" 9 main --branch issue-5 >/dev/null 2>&1); rc=$?
ok "merge-pr (#159): REST belum habis -> tidak ada jalur lokal, exit 1, origin tidak berubah" "$rc|$([ "$(LMo)" = "$b0" ] && echo sama)" '1|sama'
LMmk; b0="$(LMo)"; (cd "$LM/w" && env PATH="$LM.bin:$PATH" GH_REPO=o/r AICREW_BACKEND_DIR="$LM/backend" bash "$root/scripts/merge-pr.sh" 9 main >/dev/null 2>&1); rc=$?
ok "merge-pr (#159): kuota habis tanpa --branch -> exit 1, origin tidak berubah" "$rc|$([ "$(LMo)" = "$b0" ] && echo sama)" '1|sama'
# gerbang menolak BUKAN karena kuota (owner-hold) walau probe langsung menunjukkan kuota habis -> tidak ada jalur lokal (agen tak bisa memaksa jalur lokal dengan membakar kuota)
mkdir -p "$LM.bin3"
cat > "$LM.bin3/gh" <<'LMEOF3'
#!/bin/sh
case "$*" in
  "api graphql -i"*) printf 'HTTP/2.0 403 Forbidden\r\nX-Ratelimit-Remaining: 0\r\nX-Ratelimit-Reset: 9999999999\r\n\r\n{}\n'; exit 1 ;;
  "api rate_limit --jq .resources.core.remaining") echo 0; exit 0 ;;
  "api rate_limit --jq .resources.core.reset") echo 9999999999; exit 0 ;;
esac
exec "$PMB_GH" "$@"
LMEOF3
chmod +x "$LM.bin3/gh"
a40x="$(printf 'a%.0s' $(seq 1 40))"
LMmk; b0="$(LMo)"; mout="$(cd "$LM/w" && env PMB_GH="$tmp/pmb/gh" BASE=main BODY="Closes #1" HEAD="$a40x" ISSL=owner-hold PATH="$LM.bin3:$tmp/pmb:$PATH" GH_REPO=o/r AICREW_BACKEND_DIR="$LM/backend" bash "$root/scripts/merge-pr.sh" 9 main --branch issue-5 2>&1)"; rc=$?
ok "merge-pr (#159): gerbang menolak karena owner-hold (bukan kuota) walau kuota 0 -> tanpa jalur lokal, exit 1, origin tidak berubah" "$rc|$([ "$(LMo)" = "$b0" ] && echo sama)|$(grep -c 'jalur merge lokal' <<<"$mout")" '1|sama|0'
# gerbang lolos (tingkat 1-2) -> gh pr merge dengan --merge dan --match-head-commit (sha 40 heks dari keluaran gerbang)
mkdir -p "$LM.bin2"; : > "$LM.bin2/log"
cat > "$LM.bin2/gh" <<'LMEOF2'
#!/bin/sh
case "$*" in "pr merge"*) echo "$*" >> "$LMLOG"; exit 0 ;; esac
exec "$PMB_GH" "$@"
LMEOF2
chmod +x "$LM.bin2/gh"
a40="$(printf 'a%.0s' $(seq 1 40))"
env LMLOG="$LM.bin2/log" PMB_GH="$tmp/pmb/gh" BASE=main BODY="Closes #1" HEAD="$a40" ISSL=risk:L1 PATH="$LM.bin2:$tmp/pmb:$PATH" bash "$root/scripts/merge-pr.sh" 9 main >/dev/null 2>&1
ok "merge-pr (#159): gerbang lolos -> 'gh pr merge 9 --merge --match-head-commit <sha 40 heks>'" "$(cat "$LM.bin2/log")" "pr merge 9 --merge --match-head-commit $a40"
# cache daftar: hasil GraphQL ditulis ke cache (status bertahan) dan dibaca ghx_cached_issue; umur dibatasi
GQreset; GQR ghx_issues open - 5 number,labels >/dev/null 2>&1
ok "ghx (#159): hasil GraphQL ditulis ke cache daftar (berkas ada dan memuat isu 1)" "$(ls "$GQ/backend/cache"/lst-issues-open--*.json >/dev/null 2>&1 && echo ada)|$(jq -r '.[0].number' "$GQ/backend/cache"/lst-issues-open--*.json | head -1)" 'ada|1'
echo '[{"number":1,"labels":[{"name":"risk:L1"}],"body":"b"}]' > "$GQ/backend/cache/lst-issues-open--9.json"
ok "ghx_cached_issue (#159): catatan segar dengan label+body dibaca; basi -> exit 1" "$(GQR ghx_cached_issue 1 | jq -r '.labels[0].name')|$(touch -t 202001010000 "$GQ/backend/cache"/lst-issues-*.json; GQR ghx_cached_issue 1 >/dev/null; echo $?)" 'risk:L1|1'

# 3u. mode lokal penuh, tahap 4A (#159): isu lokal (localstore, issue.sh) dan ghx tanpa gh
LS="$tmp/lstore"; git init -q "$LS"; mkdir -p "$LS/bin"; : > "$LS/ghcalls"
printf '#!/bin/sh\necho "$*" >> "%s/ghcalls"\nexit 1\n' "$LS" > "$LS/bin/gh"; chmod +x "$LS/bin/gh"
LSI() { ( cd "$LS" && env PATH="$LS/bin:$PATH" AICREW_QUOTA_MODE=local bash "$root/scripts/issue.sh" "$@" ); }
n1="$(LSI create --title "Satu" --body 'baris "satu"
baris $dua' --label risk:L1 --label bug)"; n2="$(LSI create --title "Dua" --label bug)"; n3="$(LSI create --title "Tiga" --parent 1)"
ok "issue.sh (#159): create mencetak nomor berurutan 1 2 3" "$n1 $n2 $n3" '1 2 3'
ok "issue.sh: list bentuk gh (state OPEN, labels [{name}]), berurut, badan multibaris utuh" "$(LSI list | jq -r '[.[].number]|join(",")')|$(LSI list | jq -r '.[0].state')|$(LSI list | jq -r '.[0].labels[0].name')|$(LSI list | jq -r '.[0].body' | sed -n 2p)" '1,2,3|OPEN|bug|baris $dua'
ok "issue.sh: list --label filter dan --limit" "$(LSI list --label risk:L1 | jq length)|$(LSI list --limit 2 | jq length)" '1|2'
LSI label 2 --add risk:L2 --add risk:L2 --remove bug; LSI comment 2 --body 'verdict "ok"'; LSI close 3 --comment selesai
ok "issue.sh: label (unik, tambah/cabut), komentar, close dengan komentar" "$(LSI view 2 | jq -r '[.labels[].name]|join(",")')|$(LSI view 2 | jq -r '.comments[0].body')|$(LSI view 3 | jq -r '.state')|$(LSI view 3 | jq -r '.comments[0].body')|$(LSI list --state closed | jq -r '.[0].number')" 'risk:L2|verdict "ok"|CLOSED|selesai|3'
LSI reopen 3; ok "issue.sh: reopen" "$(LSI view 3 | jq -r .state)" OPEN
printf 'a "b" $c\n\nd\n' > "$LS/body.txt"; LSI edit 1 --body-file "$LS/body.txt"
ok "issue.sh: --body-file mempertahankan kutip, \$ dan baris kosong" "$(LSI view 1 | jq -r .body | tr '\n' '|')" 'a "b" $c||d|'
# paralel: 12 create bersamaan -> nomor unik
for _i in $(seq 1 12); do ( LSI create --title "p$_i" >> "$LS/par.txt" ) & done; wait
ok "localstore (#159): 12 create paralel menghasilkan 12 nomor unik" "$(sort -u "$LS/par.txt" | wc -l | tr -d ' ')|$(sort -n "$LS/par.txt" | head -1)|$(sort -n "$LS/par.txt" | tail -1)" '12|4|15'
# validasi
LSI create --title x --label 'a/b' >/dev/null 2>&1; r1=$?; LSI comment abc --body x >/dev/null 2>&1; r2=$?; LSI create >/dev/null 2>&1; r3=$?; LSI bogus >/dev/null 2>&1; r4=$?; LSI view 999 >/dev/null 2>&1; r5=$?
ok "issue.sh (#159): label tak valid, nomor non-angka, tanpa judul, perintah asing, isu tak ada -> ditolak" "$([ $r1 != 0 ] && echo y)|$([ $r2 != 0 ] && echo y)|$r3|$r4|$([ $r5 != 0 ] && echo y)" 'y|y|64|64|y'
# deteksi mode dari WORKFLOW.md (akar checkout utama), tanpa env
mkdir -p "$LS/docs"; echo "- Quota mode: local. Mode mandiri." > "$LS/docs/WORKFLOW.md"
m1="$(cd "$LS" && env -u AICREW_QUOTA_MODE -u _GHX_LOCAL_MEMO bash -c 'source "$1/scripts/ghx.sh"; ghx_local && echo local || echo bukan' _ "$root")"
echo "- Quota mode: local-never" > "$LS/docs/WORKFLOW.md"; m2="$(cd "$LS" && env -u AICREW_QUOTA_MODE -u _GHX_LOCAL_MEMO bash -c 'source "$1/scripts/ghx.sh"; ghx_local && echo local || echo bukan' _ "$root")"
echo "- Quota mode: auto" > "$LS/docs/WORKFLOW.md"; m3="$(cd "$LS" && env -u AICREW_QUOTA_MODE -u _GHX_LOCAL_MEMO bash -c 'source "$1/scripts/ghx.sh"; ghx_local && echo local || echo bukan' _ "$root")"
(cd "$LS" && env -u AICREW_QUOTA_MODE -u _GHX_LOCAL_MEMO bash "$root/scripts/issue.sh" list >/dev/null 2>&1); r6=$?
ok "ghx_local (#159): WORKFLOW 'Quota mode: local' -> lokal; 'local-never' dan 'auto' -> bukan; issue.sh di luar mode lokal exit 2" "$m1|$m2|$m3|$r6" 'local|bukan|bukan|2'
rm -f "$LS/docs/WORKFLOW.md"
# flag tanpa nilai tidak boleh menggantung; label peka huruf besar-kecil seperti GitHub; --parent divalidasi sebelum membuat; '-' bukan label
hang() { ( "$@" >/dev/null 2>&1 ) & local p=$! i=0; while kill -0 "$p" 2>/dev/null && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i+1)); done; if kill -0 "$p" 2>/dev/null; then kill -9 "$p" 2>/dev/null; echo 124; return; fi; wait "$p"; echo $?; }   # macOS tanpa timeout(1)
h1="$(cd "$LS" && hang env AICREW_QUOTA_MODE=local bash "$root/scripts/issue.sh" comment 1 --body)"
h2="$(cd "$LS" && hang env AICREW_QUOTA_MODE=local bash "$root/scripts/issue.sh" create --title)"
ok "issue.sh (#159): flag tanpa nilai tidak menggantung (exit 64, bukan timeout 124)" "$h1|$h2" '64|64'
LSI label 1 --add Bug >/dev/null; LSI label 1 --remove BUG >/dev/null
cnt_before="$(LSI list | jq length)"; LSI create --title y --parent 9999 >/dev/null 2>&1; pr1=$?
ok "issue.sh (#159): label tanpa peka huruf (Bug/BUG mencabut bug), --parent tak ada ditolak tanpa membuat isu, label '-' ditolak" "$(LSI view 1 | jq -r '[.labels[].name|ascii_downcase]|index("bug")')|$([ $pr1 != 0 ] && echo ditolak)|$([ "$(LSI list | jq length)" = "$cnt_before" ] && echo tanpa-yatim)|$(LSI label 1 --add - >/dev/null 2>&1; echo $?)" 'null|ditolak|tanpa-yatim|1'
# kunci yatim (pid mati) diambil alih; penomoran tidak menimpa isu lama bila next rusak
mkdir -p "$LS/.aicrew/issues/.lock"; echo 99999999 > "$LS/.aicrew/issues/.lock/pid"; echo 1 > "$LS/.aicrew/issues/next"
nn="$(LSI create --title yatim)"
ok "localstore (#159): kunci yatim (pid mati) diambil alih dan next yang rusak (menunjuk isu yang sudah ada) tidak menimpa isu lama" "$([ "$nn" -gt 15 ] && echo baru)|$(LSI view 1 | jq -r .title)" 'baru|Satu'
# blocked-mark/blocked-list di mode lokal tanpa gh
: > "$LS/ghcalls"
( cd "$LS" && env PATH="$LS/bin:$PATH" AICREW_QUOTA_MODE=local bash "$root/scripts/blocked-mark.sh" 1 "alasan uji" >/dev/null 2>&1 ); bm=$?
ok "blocked-mark/blocked-list (#159): mode lokal: label blocked + komentar lewat store, blocked-list membaca alasan, tanpa panggilan gh" "$bm|$(LSI view 1 | jq -r '[.labels[].name]|index("blocked")|type')|$(cd "$LS" && env PATH="$LS/bin:$PATH" AICREW_QUOTA_MODE=local bash "$root/scripts/blocked-list.sh")|$(wc -l < "$LS/ghcalls" | tr -d ' ')" "0|number|#1	alasan uji|0"
# ghx di mode lokal: tanpa satu pun panggilan gh
LSG() { ( cd "$LS" && env PATH="$LS/bin:$PATH" AICREW_QUOTA_MODE=local bash -c 'source "$1/scripts/ghx.sh"; shift; "$@"' _ "$root" "$@" ); }
: > "$LS/ghcalls"
LSG ghx_label_add 1 baru >/dev/null; LSG ghx_label_remove 1 bug >/dev/null; LSG ghx_comment 1 "komentar ghx" >/dev/null; LSG ghx_issue_set_body 2 "badan baru" >/dev/null; LSG ghx_issue_close 2 "tutup" >/dev/null
ok "ghx (#159): mode lokal: label/komentar/badan/penutupan lewat store, tanpa panggilan gh" "$(LSI view 1 | jq -r '[.labels[].name]|sort|join(",")')|$(LSI view 1 | jq -r '.comments[-1].body')|$(LSG ghx_issue_body 2)|$(LSI view 2 | jq -r .state)|$(wc -l < "$LS/ghcalls" | tr -d ' ')" 'baru,blocked,risk:L1|komentar ghx|badan baru|CLOSED|0'
ok "ghx_issues (#159): mode lokal mengembalikan larik bentuk gh dari store; label filter bekerja" "$(LSG ghx_issues open - 100 number,labels | jq -r '[.[].number]|join(",")')|$(LSG ghx_issues all baru 100 number | jq length)" '1,3,4,5,6,7,8,9,10,11,12,13,14,15,16|1'
(cd "$LS" && env AICREW_QUOTA_MODE=local bash -c 'source "$1/scripts/ghx.sh"; ghx_require_github "board.sh"' _ "$root" >/dev/null 2>&1); r7=$?
ok "ghx_require_github (#159): mode lokal -> exit 2 dengan pesan; msg backend.local_unsupported ada di en dan id" "$r7|$(AICREW_LANG=en bash -c '. "$1/scripts/lib/msg.sh"; msg backend.local_unsupported board.sh' _ "$root" | grep -c 'not available')|$(AICREW_LANG=id bash -c '. "$1/scripts/lib/msg.sh"; msg backend.local_only' _ "$root" | grep -c 'Quota mode: local')" '2|1|1'

# 3v. mode lokal penuh, tahap 4B (#159): PR lokal, merge tanpa remote, persetujuan pemilik lokal (owner-local.sh)
SM="$tmp/solo"
SMR() { ( cd "$SM" && env AICREW_QUOTA_MODE=local AICREW_NOTIFY=none "$@" ); }   # chave pemilik: ~/.config/aicrew/owner.key do HOME real (env tidak dapat menggesernya)
SMmk() {   # repo tanpa remote: main + cabang issue-1; isu lokal #1 berlabel (SM_LABELS)
  rm -rf "$SM"; git init -q "$SM"
  ( cd "$SM" && git checkout -q -b main 2>/dev/null; mkdir -p docs tests; { echo "- Quota mode: ${SM_QM:-local}"; echo "- Test command: sh check.sh"; } > docs/WORKFLOW.md
    echo 'test -f ok.txt' > check.sh; echo base > a.txt; echo x > tests/t.sh; git add -A; git commit -qm base
    git checkout -q -b issue-1; echo f > feat.txt; [ -n "${SM_NOOK:-}" ] || echo ok > ok.txt; eval "${SM_BRANCH_CMD:-:}"; git add -A; git commit -qm feat; git checkout -q main ) >/dev/null 2>&1
  local l; for l in $(printf '%s' "${SM_LABELS:-risk:L1}" | tr ',' ' '); do SMR bash "$root/scripts/issue.sh" label 1 --add "$l" >/dev/null 2>&1 || true; done
  SMR bash "$root/scripts/issue.sh" create --title Feature --body "${SM_BODY:-isi}" --label "$(printf '%s' "${SM_LABELS:-risk:L1}" | cut -d, -f1)" >/dev/null
  for l in $(printf '%s' "${SM_LABELS:-risk:L1}" | tr ',' ' '); do SMR bash "$root/scripts/issue.sh" label 1 --add "$l" >/dev/null; done
}
SMtip() { git -C "$SM" rev-parse main; }
SMgo() { SMR bash "$root/scripts/merge-pr.sh" 1 main --branch issue-1 2>&1; }
SMok() { SMR bash -c 'source "$1/scripts/lib/ownerlocal.sh"; ol_record 1 "$(git rev-parse refs/heads/issue-1)" merge' _ "$root"; }
# model PR lokal sebelum merge
SMmk
ok "ghx_prs (#159): mode lokal: cabang issue-1 dengan komit di luar main = PR OPEN (nomor, head, base, label dari store)" "$(SMR bash -c 'source "$1/scripts/ghx.sh"; ghx_prs open 10 x | jq -r ".[0]|\"\(.number) \(.state) \(.headRefName) \(.baseRefName) \(.labels[0].name) \(.headRefOid|length)\""' _ "$root")|$(SMR bash -c 'source "$1/scripts/ghx.sh"; ghx_has_open_pr issue-1 && echo ya || echo tidak' _ "$root")|$(SMR bash -c 'source "$1/scripts/ghx.sh"; ghx_has_open_pr issue-9 && echo ya || echo tidak' _ "$root")" '1 OPEN issue-1 main risk:L1 40|ya|tidak'
# kasus sukses tanpa remote: ff-only, isu ditutup, tercatat, PR jadi MERGED
b0="$(SMtip)"; out="$(SMgo)"; rc=$?
ok "merge lokal mandiri (#159): L1 + tes lulus -> exit 0, main maju ff (tanpa remote), berkas ada di checkout, isu CLOSED + komentar, log tertulis" "$rc|$(git -C "$SM" merge-base --is-ancestor "$b0" "$(SMtip)" && echo ff)|$([ -f "$SM/feat.txt" ] && [ -f "$SM/ok.txt" ] && echo berkas)|$(SMR bash "$root/scripts/issue.sh" view 1 | jq -r '"\(.state) \(.comments|length)"')|$(git -C "$SM" remote | wc -l | tr -d ' ')|$(grep -c 'issue #1 ' "$SM/.aicrew/backend/local-merges.log")" '0|ff|berkas|CLOSED 1|0|1'
ok "ghx_prs (#159): sesudah merge lokal PR berstatus MERGED dan bukan PR terbuka" "$(SMR bash -c 'source "$1/scripts/ghx.sh"; ghx_prs all 10 x | jq -r ".[0].state"; ghx_prs open 10 x | jq length' _ "$root" | paste -sd' ' -)" 'MERGED 0'
# tes gagal pada hasil merge
SM_NOOK=1 SMmk; b0="$(SMtip)"; SMgo >/dev/null; rc=$?
ok "merge lokal mandiri (#159): tes gagal -> exit 1, main tidak berubah" "$rc|$([ "$(SMtip)" = "$b0" ] && echo sama)" '1|sama'
# L2 menunggu pemilik; persetujuan terikat sha; baris palsu ditolak
SM_LABELS=risk:L2 SMmk; b0="$(SMtip)"; out="$(SMgo)"; rc=$?
ok "merge lokal mandiri (#159): risk:L2 -> menunggu pemilik (pesan memuat 'owner-local.sh approve 1'), main tidak berubah" "$rc|$(grep -c 'owner-local.sh approve 1' <<<"$out")|$([ "$(SMtip)" = "$b0" ] && echo sama)" '1|1|sama'
SMok; SMgo >/dev/null; rc=$?
ok "merge lokal mandiri (#159): persetujuan pemilik sah untuk sha kepala -> L2 lolos" "$rc|$([ "$(SMtip)" != "$b0" ] && echo maju)" '0|maju'
SM_LABELS=risk:L2 SMmk; SMok; ( cd "$SM" && git checkout -q issue-1 && echo more > more.txt && git add -A && git commit -qm more && git checkout -q main ) >/dev/null 2>&1; b0="$(SMtip)"; SMgo >/dev/null; rc=$?
ok "merge lokal mandiri (#159): persetujuan lama tak berlaku setelah push baru (sha berubah)" "$rc|$([ "$(SMtip)" = "$b0" ] && echo sama)" '1|sama'
SM_LABELS=risk:L2 SMmk; sh1="$(git -C "$SM" rev-parse refs/heads/issue-1)"; mkdir -p "$SM/.aicrew"; echo "$(date +%s)|1|$sh1|merge|deadbeef" > "$SM/.aicrew/owner.log"; b0="$(SMtip)"; SMgo >/dev/null; rc=$?
ok "merge lokal mandiri (#159): baris persetujuan dengan HMAC palsu ditolak" "$rc|$([ "$(SMtip)" = "$b0" ] && echo sama)" '1|sama'
# tes yang sudah ada diubah: menunggu pemilik, lalu lolos dengan persetujuan
SM_BRANCH_CMD='echo y > tests/t.sh' SMmk; b0="$(SMtip)"; SMgo >/dev/null; r1=$?; SMok; SMgo >/dev/null; r2=$?
ok "merge lokal mandiri (#159): mengubah tes yang ada -> menunggu pemilik; dengan persetujuan lolos" "$r1|$r2|$([ "$(SMtip)" != "$b0" ] && echo maju)" '1|0|maju'
# kunci pemilik tidak dapat digeser lewat env; persetujuan terikat konteks isu; owner-hold/blocked tak dapat disetujui; keputusan solo dari WORKFLOW.md tercatat (bukan env)
SM_LABELS=risk:L2 SMmk; sh1="$(git -C "$SM" rev-parse refs/heads/issue-1)"; mkdir -p "$SM/.aicrew"; printf 'palsu' > "$SM.fakekey"
fm="$(date +%s)|1|$sh1|merge|$(SMR bash -c 'source "$1/scripts/lib/ownerlocal.sh"; ol_context 1' _ "$root")"; echo "$fm|$(printf '%s' "$fm" | openssl dgst -sha256 -hmac palsu | sed 's/^.* //')" > "$SM/.aicrew/owner.log"
b0="$(SMtip)"; SMR env AICREW_OWNER_KEY="$SM.fakekey" HOME="$SM" bash "$root/scripts/merge-pr.sh" 1 main --branch issue-1 >/dev/null 2>&1; rc=$?
ok "merge lokal mandiri (#159): kunci palsu lewat AICREW_OWNER_KEY/HOME tidak diterima (lokasi kunci tetap dari basis data pengguna)" "$rc|$([ "$(SMtip)" = "$b0" ] && echo sama)" '1|sama'
SM_LABELS=risk:L2 SMmk; SMok; SMR bash "$root/scripts/issue.sh" label 1 --add owner-hold >/dev/null; b0="$(SMtip)"; SMgo >/dev/null; r1=$?
SMR bash "$root/scripts/issue.sh" label 1 --remove owner-hold >/dev/null; SMR bash "$root/scripts/issue.sh" edit 1 --body "badan diubah" >/dev/null; SMgo >/dev/null; r2=$?
ok "merge lokal mandiri (#159): sesudah persetujuan, owner-hold menahan (ditolak keras) dan perubahan badan isu membatalkan persetujuan (konteks)" "$r1|$r2|$([ "$(SMtip)" = "$b0" ] && echo sama)" '1|1|sama'
SM_LABELS=risk:L1,blocked SMmk; SMok; b0="$(SMtip)"; SMgo >/dev/null; rc=$?
ok "merge lokal mandiri (#159): label blocked tidak dapat disetujui, persetujuan pun tidak membuka" "$rc|$([ "$(SMtip)" = "$b0" ] && echo sama)" '1|sama'
mkdir -p "$SM.bin"; printf '#!/bin/sh\nexit 1\n' > "$SM.bin/gh"; chmod +x "$SM.bin/gh"
SM_QM=auto SMmk; b0="$(SMtip)"; SMR env PATH="$SM.bin:$PATH" bash "$root/scripts/merge-pr.sh" 1 main --branch issue-1 >/dev/null 2>&1; rc=$?
ok "merge-pr (#159): AICREW_QUOTA_MODE=local di env tetapi WORKFLOW.md tercatat bukan local -> tidak ada jalur lokal (lewat gerbang GitHub, gagal), main tidak berubah" "$rc|$([ "$(SMtip)" = "$b0" ] && echo sama)" '1|sama'
# log merge palsu tidak membuat PR terbuka tampak MERGED; --dry menampilkan alasan
SM_LABELS=risk:L2 SMmk; mkdir -p "$SM/.aicrew/backend"; echo "2026-01-01 00:00:00 PR #1 issue #1 head $(git -C "$SM" rev-parse issue-1) merge $(git -C "$SM" rev-parse issue-1) -> main" > "$SM/.aicrew/backend/local-merges.log"
ok "ghx_prs (#159): baris local-merges.log palsu tidak mengubah PR terbuka menjadi MERGED; --dry mencetak alasan (needs: risk:L2)" "$(SMR bash -c 'source "$1/scripts/ghx.sh"; ghx_prs all 10 x | jq -r ".[0].state"' _ "$root")|$(SMR bash "$root/scripts/local-merge.sh" 1 main issue-1 --dry 2>&1 | grep -c 'needs:.*risk:L2')" 'OPEN|1'
# checkout kotor, PR tak cocok, cabang bukan bawaan
SMmk; echo dirty >> "$SM/a.txt"; b0="$(SMtip)"; SMgo >/dev/null; r1=$?; s1="$([ "$(SMtip)" = "$b0" ] && echo sama)"
SMmk; b1="$(SMtip)"; SMR bash "$root/scripts/merge-pr.sh" 2 main --branch issue-1 >/dev/null 2>&1; r2=$?; SMR bash "$root/scripts/merge-pr.sh" 1 other --branch issue-1 >/dev/null 2>&1; r3=$?
ok "merge lokal mandiri (#159): checkout kotor, nomor PR tak cocok, cabang tujuan bukan bawaan -> semua ditolak tanpa mengubah main" "$r1|$r2|$r3|$s1|$([ "$(SMtip)" = "$b1" ] && echo sama)" '1|1|1|sama|sama'
# owner-local.sh: tanpa TTY tidak dapat menyetujui; izin agen menolak approve, kunci, dan log
SMmk; SMR bash "$root/scripts/owner-local.sh" approve 1 </dev/null >/dev/null 2>&1; ro=$?
ok "owner-local.sh (#159): approve tanpa TTY -> exit 3 dan tidak ada log persetujuan" "$ro|$([ -e "$SM/.aicrew/owner.log" ] && echo ada || echo tidak)" '3|tidak'
ok "autopilot-permissions (#159): agen dilarang approve, membaca kunci pemilik, dan menulis owner.log" "$(grep -c 'owner-local.sh \*approve\*\|~/.config/aicrew\|owner.log' "$root/templates/autopilot-permissions.json")" 5
ok "owner-local.sh (#159): status dan list: sah untuk sha kepala sesudah ol_record" "$(SMok; SMR bash "$root/scripts/owner-local.sh" status 1 >/dev/null; echo $?)|$(SMR bash "$root/scripts/owner-local.sh" list | awk -F'\t' '{print $5}')" '0|sah'

# 3w. mode lokal penuh, tahap 4C (#159): skrip yang punya padanan lokal, penanda skrip khusus GitHub, teks skill/README
SMmk
rcs=""; for sc in board board-init epic-link release-report release-notes cve-audit scheduled-workflow awaiting-release; do SMR bash "$root/scripts/$sc.sh" x y z >/dev/null 2>&1; rcs="$rcs$?"; done
ok "mode lokal (#159): skrip khusus GitHub (board, board-init, epic-link, release-report, release-notes, cve-audit, scheduled-workflow, awaiting-release) keluar 2" "$rcs" 22222222
SMR bash "$root/scripts/board.sh" x y z 2>&1 | grep -q 'Quota mode: local'; ok "mode lokal (#159): pesan skrip khusus GitHub menyebut Quota mode: local" $? 0
AICREW_LANG=en SMR bash "$root/scripts/board.sh" x y z 2>&1 | grep -q 'not available in Quota mode: local'; ok "mode lokal (#159): pesan board.sh/epic-link.sh lewat katalog (en) bukan cadangan keras" $? 0
ok "cleanup.sh --count (#159): mode lokal mencetak angka 0 (bukan teks)" "$(SMR bash "$root/scripts/cleanup.sh" --count 2>&1)" 0
# integrated.sh: belum merged -> 1; sesudah merge lokal -> 0 dan label integrated dipasang, in-progress dilepas
SMR bash "$root/scripts/issue.sh" label 1 --add in-progress >/dev/null; SMR bash "$root/scripts/integrated.sh" 1 1 >/dev/null 2>&1; i1=$?
# resume.sh: PR terbuka -> continue-pr; isu in-progress tanpa cabang -> requeue
SMR bash "$root/scripts/issue.sh" create --title "Tanpa cabang" --label in-progress >/dev/null
rs="$(SMR bash "$root/scripts/resume.sh" 2>/dev/null | awk -F'\t' '{print $1":"$2}' | sort | paste -sd, -)"
ok "resume.sh (#159): mode lokal: PR terbuka -> continue-pr, isu tanpa cabang -> requeue" "$rs" '1:continue-pr,2:requeue'
# owner-actions.sh: needs-principal terdaftar, tanpa gh
SMR bash "$root/scripts/issue.sh" label 2 --add needs-principal >/dev/null; oa="$(SMR bash "$root/scripts/owner-actions.sh" "$SM/.aicrew" 2>&1)"
ok "owner-actions.sh (#159): mode lokal: isu needs-principal masuk ringkasan, exit 0" "$?|$(grep -c '#2' "$SM/.aicrew/owner-actions.md")" '0|1'
# blocked-note: komentar sekali (idempoten); codex-prompt dari store; cleanup dilewati; preflight lokal
SMR bash "$root/scripts/blocked-note.sh" 1 "go test ./..." >/dev/null 2>&1; SMR bash "$root/scripts/blocked-note.sh" 1 "go test ./..." >/dev/null 2>&1
ok "blocked-note.sh (#159): mode lokal: komentar 'blocked-by-permission:' sekali saja (idempoten)" "$(SMR bash "$root/scripts/issue.sh" view 1 | jq -r '[.comments[]|select(.body|startswith("blocked-by-permission:"))]|length')" 1
SMR env AICREW_LOCAL_AUTHOR=owner bash "$root/scripts/issue.sh" comment 1 --body "catatan pemilik" >/dev/null; SMR env AICREW_LOCAL_AUTHOR=agent bash "$root/scripts/issue.sh" comment 1 --body "catatan agen" >/dev/null
cp_out="$(SMR bash "$root/scripts/codex-prompt.sh" 1 2>&1)"
ok "codex-prompt.sh (#159): mode lokal: judul, badan, dan hanya komentar pemilik dari store" "$(grep -c 'Feature' <<<"$cp_out")|$(grep -c 'catatan pemilik' <<<"$cp_out")|$(grep -c 'catatan agen' <<<"$cp_out")" '1|1|0'
cl="$(SMR bash "$root/scripts/cleanup.sh" 2>&1)"; ok "cleanup.sh (#159): mode lokal dilewati dengan pesan, exit 0" "$?|$(grep -c 'Quota mode: local' <<<"$cl")" '0|1'
pf="$(SMR bash "$root/scripts/preflight.sh" 2>&1)"
ok "preflight.sh (#159): mode lokal memeriksa openssl, Test command, dan mode ter-commit (tanpa pemeriksaan gh)" "$(grep -c 'Quota mode: local (tanpa GitHub' <<<"$pf")|$(grep -c 'Test command: ada' <<<"$pf")|$(grep -c 'tercatat di WORKFLOW.md' <<<"$pf")|$(grep -c 'gh login\|gh belum login\|gh tidak terpasang' <<<"$pf")" '1|1|1|0'
# merge lokal lalu integrated.sh -> 0, label integrated, in-progress lepas
SMR bash "$root/scripts/merge-pr.sh" 1 main --branch issue-1 >/dev/null 2>&1; m1=$?; SMR bash "$root/scripts/integrated.sh" 1 1 >/dev/null 2>&1; i2=$?
ok "integrated.sh (#159): mode lokal: belum merged -> 1; sesudah merge lokal -> 0, label integrated dipasang dan in-progress dilepas" "$i1|$m1|$i2|$(SMR bash "$root/scripts/issue.sh" view 1 | jq -r '[.labels[].name]|(index("integrated")!=null)|tostring')|$(SMR bash "$root/scripts/issue.sh" view 1 | jq -r '[.labels[].name]|(index("in-progress")==null)|tostring')" '1|0|0|true|true'
# teks: kickoff/breakdown/orchestrate/agen/template/README
t1=0; for f in skills/kickoff/SKILL.md skills/breakdown/SKILL.md skills/orchestrate/SKILL.md agents/senior-coder.md agents/qa.md README.md; do grep -q 'Quota mode: local' "$root/$f" || t1=$((t1+1)); done
ok "teks (#159 4C): kickoff, breakdown, orchestrate, senior-coder, qa, README menjelaskan Quota mode: local" "$t1" 0
ok "teks (#159 4C): template WORKFLOW memuat 'auto | github | local'; orchestrate menyebut merge-pr.sh dan owner-local.sh approve; kickoff meminta Test command" "$(grep -c 'auto | github | local' "$root/templates/WORKFLOW.md")|$(grep -c 'owner-local.sh approve' "$root/skills/orchestrate/SKILL.md")|$(grep -c 'Test command:' "$root/skills/kickoff/SKILL.md")" '1|1|1'

# issue-close.sh dan label-remove.sh (#155): REST, jalur tetap, penolakan tertutup, tanpa aturan gh api lebar
IC="$tmp/icx"; mkdir -p "$IC/bin"; : > "$IC/calls"
cat > "$IC/bin/gh" <<'ICEOF'
#!/bin/sh
echo "$*" >> "$ICD/calls"
meth=GET; url=""; prev=""
for a in "$@"; do [ "$prev" = -X ] && meth="$a"; case "$a" in repos/*) url="$a" ;; esac; prev="$a"; done
n="$(printf '%s' "$url" | sed -n 's#^repos/o/r/issues/\([0-9][0-9]*\).*#\1#p')"
case "$meth $url" in
  "GET repos/o/r/issues/$n") [ -f "$ICD/issue-$n.json" ] && cat "$ICD/issue-$n.json" || { echo "gh: Not Found (HTTP 404)" >&2; exit 1; } ;;
  *) exit 0 ;;
esac
ICEOF
chmod +x "$IC/bin/gh"
ICR() { ( cd "$IC" && env PATH="$IC/bin:$PATH" ICD="$IC" GH_REPO=o/r bash "$@" ); }
icj() { printf '%s' "$2" > "$IC/issue-$1.json"; }
icw() { grep -c -- '-X' "$IC/calls"; }
icj 1 '{"number":1,"state":"open","locked":false,"labels":[{"name":"bug"}]}'
: > "$IC/calls"; out="$(ICR "$root/scripts/issue-close.sh" 1 --comment "selesai terintegrasi" 2>&1)"; rc=$?
ok "issue-close.sh (#155): issue terbuka biasa -> komentar lalu penutupan lewat REST (POST comments, PATCH state=closed), exit 0" "$rc|$(grep -c 'api -X POST repos/o/r/issues/1/comments' "$IC/calls")|$(grep -c 'api -X PATCH repos/o/r/issues/1 -f state=closed' "$IC/calls")|$(grep -c 'graphql\|issue close' "$IC/calls")" '0|1|1|0'
for lb in epic needs-principal owner-hold; do icj 2 "{\"number\":2,\"state\":\"open\",\"locked\":false,\"labels\":[{\"name\":\"bug\"},{\"name\":\"$lb\"}]}"; : > "$IC/calls"; ICR "$root/scripts/issue-close.sh" 2 >/dev/null 2>&1; r=$?
  ok "issue-close.sh (#155): menolak issue berlabel $lb tanpa tulisan" "$r|$(icw)" '1|0'; done
icj 3 '{"number":3,"state":"open","locked":true,"labels":[]}'; icj 4 '{"number":4,"state":"open","labels":[],"pull_request":{"url":"x"}}'; icj 5 '{"number":5,"state":"closed","labels":[]}'
: > "$IC/calls"; ICR "$root/scripts/issue-close.sh" 3 >/dev/null 2>&1; r3=$?; ICR "$root/scripts/issue-close.sh" 4 >/dev/null 2>&1; r4=$?; ICR "$root/scripts/issue-close.sh" 5 >/dev/null 2>&1; r5=$?; ICR "$root/scripts/issue-close.sh" 99 >/dev/null 2>&1; r6=$?; ICR "$root/scripts/issue-close.sh" abc >/dev/null 2>&1; r7=$?
ok "issue-close.sh (#155): terkunci -> 1, PR -> 1, sudah tertutup -> 0 tanpa tulis, tak terbaca -> 1 (gagal tertutup), nomor tak valid -> 64" "$r3|$r4|$r5|$r6|$r7|$(icw)" '1|1|0|1|64|0'
icj 6 '{"number":6,"state":"open","locked":false,"labels":[{"name":"in-review"},{"name":"bug"}]}'; icj 7 '{"number":7,"state":"open","locked":false,"labels":[{"name":"epic"},{"name":"in-review"}]}'
: > "$IC/calls"; ICR "$root/scripts/label-remove.sh" 6 in-review >/dev/null 2>&1; l1=$?; c1="$(grep -c 'api -X DELETE repos/o/r/issues/6/labels/in-review' "$IC/calls")"
: > "$IC/calls"; ICR "$root/scripts/label-remove.sh" 6 owner-hold >/dev/null 2>&1; l2=$?; ICR "$root/scripts/label-remove.sh" 7 in-review >/dev/null 2>&1; l3=$?; ICR "$root/scripts/label-remove.sh" 6 absent >/dev/null 2>&1; l4=$?; ICR "$root/scripts/label-remove.sh" 6 'a/b' >/dev/null 2>&1; l5=$?
ok "label-remove.sh (#155): remove in-review via DELETE; owner-hold nunca; issue epic ditolak; label tak ada -> 0; label tak valid -> 64; tanpa tulisan pada penolakan" "$l1|$c1|$l2|$l3|$l4|$l5|$(icw)" '0|1|1|1|0|64|0'
# mode lokal: lewat store, aturan penolakan sama, tanpa gh
SMmk; SMR bash "$root/scripts/issue.sh" create --title "dua" --label epic >/dev/null
SMR bash "$root/scripts/issue-close.sh" 2 >/dev/null 2>&1; k1=$?; SMR bash "$root/scripts/issue-close.sh" 1 --comment "ok" >/dev/null 2>&1; k2=$?; SMR bash "$root/scripts/label-remove.sh" 1 risk:L1 >/dev/null 2>&1; k3=$?
ok "issue-close.sh/label-remove.sh (#155): mode lokal: epic ditolak, isu biasa ditutup lewat store, label dicabut" "$k1|$k2|$k3|$(SMR bash "$root/scripts/issue.sh" view 1 | jq -r '"\(.state) \([.labels[].name]|length)"')" '1|0|0|CLOSED 0'
# templat workflow: badan PR hanya lewat env; hanya angka ke gh; izin tidak memuat gh api lebar
WF="$root/templates/close-on-integration-merge.yml"
ok "templat close-on-integration-merge (#155): badan PR hanya sebagai nilai env (PR_BODY), tak ada \${{ }} di dalam run:" "$(grep -c 'github.event.pull_request.body' "$WF")|$(grep 'github.event.pull_request.body' "$WF" | grep -vc '^ *PR_BODY: \${{ github.event.pull_request.body }}$')|$(awk '/run: \|/{r=1;next} r' "$WF" | grep -c '\${{')" '1|0|0'
ok "templat close-on-integration-merge (#155): hanya PR ter-merge, cabang integrasi bisa diatur, menolak epic/needs-principal/owner-hold; permissions: issues write saja" "$(grep -c 'merged == true' "$WF")|$(grep -c '. == "owner-hold"' "$WF")|$(grep -c 'branches: \[integration\]' "$WF")|$(grep -c 'issues: write' "$WF")" '1|1|1|1'
ok "izin (#155): template izin tidak mendapat aturan gh api lebar; README mendokumentasikan kedua skrip" "$(jq -r '[.permissions.allow[]|select(test("gh api"))]|length' "$root/templates/autopilot-permissions.json")|$(grep -c 'issue-close.sh' "$root/README.md")" '0|1'
# git -C <wt> merge/rebase (#165): bentuk yang dianjurkan agen cocok dengan aturan izin; deny --exec/-x tetap menang pada bentuk -C
PT="$root/templates/autopilot-permissions.json"
ok "izin (#165): allow memuat git -C * merge*/rebase* (dan rtk) berdampingan dengan git merge/rebase" "$(jq -r '[.permissions.allow[]|select(test("^Bash\\((rtk )?git -C \\* (merge|rebase)\\*\\)$"))]|length' "$PT")" 4
ok "izin (#165): deny memuat rebase*exec* dan rebase*-x* untuk bentuk git -C (dan rtk), tanpa aturan gh api lebar" "$(jq -r '[.permissions.deny[]|select(test("git -C \\* rebase\\*(exec|-x)\\*"))]|length' "$PT")|$(jq -r '[.permissions.allow[]|select(test("gh api"))]|length' "$PT")" '4|0'
# aturan tanpa skip pada tes DB/integrasi (#156): tiga berkas memuat aturan yang sama
for f in agents/senior-coder.md agents/qa.md templates/codex-prompt.md; do
  ok "aturan no-skip (#156): $f melarang t.Skip/skip/xit/@Disabled pada tes DB/integrasi dan meminta melapor" "$(grep -c 'Never add `t.Skip`, `skip`, `xit`, `@Disabled`' "$f")|$(grep -c 'counts as NOT VERIFIED' "$f")" '1|1'
done
# localstore (#159 perbaikan CI): create tanpa kunci (ln atomik) tahan banting terhadap banyak proses paralel; kunci yatim lama diambil alih untuk penyuntingan
LSP="$tmp/lspar"; git init -q "$LSP"; rm -f "$LSP/par.txt"
for _i in $(seq 1 40); do ( cd "$LSP" && AICREW_QUOTA_MODE=local bash "$root/scripts/issue.sh" create --title "p$_i" >> "$LSP/par.txt" ) & done; wait
ok "localstore (#159): 40 create paralel -> 40 nomor unik berurutan 1..40, semua berkas JSON valid" "$(sort -u "$LSP/par.txt" | wc -l | tr -d ' ')|$(sort -n "$LSP/par.txt" | head -1)|$(sort -n "$LSP/par.txt" | tail -1)|$(for f in "$LSP"/.aicrew/issues/[0-9]*.json; do jq -e .number "$f" >/dev/null || echo rusak; done | wc -l | tr -d ' ')" '40|1|40|0'
mkdir -p "$LSP/.aicrew/issues/.lock"; echo 1 > "$LSP/.aicrew/issues/.lock/pid"; touch -t 202001010000 "$LSP/.aicrew/issues/.lock"
( cd "$LSP" && AICREW_QUOTA_MODE=local bash "$root/scripts/issue.sh" label 1 --add yatim-lama >/dev/null 2>&1 ); lr=$?
ok "localstore (#159): kunci lama (> 2 menit) diambil alih untuk penyuntingan label" "$lr|$(cd "$LSP" && AICREW_QUOTA_MODE=local bash "$root/scripts/issue.sh" view 1 | jq -r '[.labels[].name]|index("yatim-lama")|type')" '0|number'

# board.sh (#154): mode batch --apply (field dan item diambil sekali), tanpa proses yatim (EXIT/TERM mematikan keturunan, jam pengawas internal)
BD="$tmp/bdx"; mkdir -p "$BD/bin" "$BD/repo"; git init -q "$BD/repo"; : > "$BD/calls"
cat > "$BD/bin/gh" <<'BDEOF'
#!/usr/bin/env bash
echo "$*" >> "$BDD/calls"
case "$*" in
  "repo view"*) echo o/r ;;
  "project view"*) [ -n "${BD_SLOW:-}" ] && sleep 37; echo PID ;;
  "project field-list"*) echo '{"fields":[{"name":"Status","id":"F1","options":[{"name":"In review","id":"O1"},{"name":"Done","id":"OD"},{"name":"Backlog","id":"OB"}]}]}' ;;
  "project item-list"*) echo '{"items":[{"id":"I5","status":"Backlog","content":{"number":5,"type":"Issue"}},{"id":"I6","status":"Backlog","content":{"number":6,"type":"Issue"}}]}' ;;
  "project item-add"*) echo '{"id":"INEW"}' ;;
esac
BDEOF
chmod +x "$BD/bin/gh"
BDR() { ( cd "$BD/repo" && env PATH="$BD/bin:$PATH" BDD="$BD" "$@" ); }
printf '5\tDone\n6\tin review\n9\tDone\n# comentario\n\nabc\tDone\n7\tTidakAda\n' > "$BD/plan.tsv"
: > "$BD/calls"; bout="$(BDR bash "$root/scripts/board.sh" o 3 --apply "$BD/plan.tsv" 2>&1)"; brc=$?
ok "board --apply (#154): 3 kartu dipindah (termasuk menambah #9), baris tak valid/status tak ada dilaporkan, exit 1 karena ada yang gagal" "$brc|$(grep -c '^project field-list' "$BD/calls")|$(grep -c '^project item-list' "$BD/calls")|$(grep -c '^project item-edit' "$BD/calls")|$(grep -c '^project item-add' "$BD/calls")|$(grep -c -- '--apply 3 dipindah, 2 gagal' <<<"$bout")" '1|1|1|3|1|1'
: > "$BD/calls"; printf '5\tDone\n' | BDR bash "$root/scripts/board.sh" o 3 --apply - >/dev/null 2>&1; brc2=$?
ok "board --apply (#154): rencana dari stdin ('-'), exit 0 bila semua berhasil" "$brc2|$(grep -c '^project item-edit.*I5.*OD' "$BD/calls")" '0|1'
BDR bash "$root/scripts/board.sh" o 3 --apply /tidak/ada >/dev/null 2>&1; ok "board --apply (#154): berkas rencana tak terbaca -> exit 64" $? 64
# tanpa proses yatim: TERM pada board.sh mematikan gh/sleep turunannya; jam pengawas internal menghentikan sendiri
( cd "$BD/repo" && env PATH="$BD/bin:$PATH" BDD="$BD" BD_SLOW=1 bash "$root/scripts/board.sh" o 3 5 Done >/dev/null 2>&1 ) & bpid=$!
sleep 2; pkill -TERM -f "scripts/board.sh o 3 5 Done" 2>/dev/null; sleep 2
ok "board.sh (#154): TERM mematikan seluruh keturunan (tidak ada 'sleep 37' yatim)" "$(pgrep -f 'sleep 37' | wc -l | tr -d ' ')" 0
wait "$bpid" 2>/dev/null
( cd "$BD/repo" && env PATH="$BD/bin:$PATH" BDD="$BD" BD_SLOW=1 AICREW_BOARD_TIMEOUT=1 bash "$root/scripts/board.sh" o 3 5 Done >/dev/null 2>&1 ); trc=$?; sleep 1
ok "board.sh (#154): jam pengawas AICREW_BOARD_TIMEOUT=1 menghentikan skrip (exit 143) dan tidak meninggalkan proses yatim" "$trc|$(pgrep -f 'sleep 37' | wc -l | tr -d ' ')" '143|0'
# tick-status.sh (#157): REST saja, kolom TSV tetap, vonis terikat head, tetap jalan saat GraphQL habis
TS="$tmp/tick"; mkdir -p "$TS/bin" "$TS/repo"; git init -q "$TS/repo"
cat > "$TS/bin/gh" <<'TSEOF'
#!/bin/sh
echo "$*" >> "$TSD/calls"
case "$*" in *graphql*|"pr list"*|"issue list"*|"repo view"*) echo "gh: GraphQL: API rate limit already exceeded for user ID 1." >&2; exit 1 ;; esac
url=""; for a in "$@"; do case "$a" in repos/*) url="$a" ;; esac; done
case "$url" in
  repos/o/r/pulls\?*) cat "$TSD/pulls.json" ;;
  repos/o/r/commits/*/check-runs*) sha="${url#repos/o/r/commits/}"; sha="${sha%%/*}"; { cat "$TSD/cr-$sha.json" 2>/dev/null || echo '{"check_runs":[]}'; } | jq -c '.check_runs[]' ;;   # emula --jq .check_runs[] do gh
  repos/o/r/issues/*/comments*) n="${url#repos/o/r/issues/}"; n="${n%%/*}"; cat "$TSD/cm-$n.json" 2>/dev/null || echo '[]' ;;
esac
exit 0
TSEOF
chmod +x "$TS/bin/gh"
A40="$(printf 'a%.0s' $(seq 1 40))"; B40="$(printf 'b%.0s' $(seq 1 40))"; C40="$(printf 'c%.0s' $(seq 1 40))"; D40="$(printf 'd%.0s' $(seq 1 40))"
cat > "$TS/pulls.json" <<TSJ
[{"number":11,"head":{"ref":"issue-5","sha":"$A40","repo":{"full_name":"o/r"}},"base":{"repo":{"full_name":"o/r"}}},
 {"number":12,"head":{"ref":"issue-6","sha":"$B40","repo":{"full_name":"o/r"}},"base":{"repo":{"full_name":"o/r"}}},
 {"number":13,"head":{"ref":"issue-7","sha":"$C40","repo":{"full_name":"o/r"}},"base":{"repo":{"full_name":"o/r"}}},
 {"number":14,"head":{"ref":"feature-x","sha":"$D40","repo":{"full_name":"o/r"}},"base":{"repo":{"full_name":"o/r"}}},
 {"number":15,"head":{"ref":"issue-8","sha":"$D40","repo":{"full_name":"fork/r"}},"base":{"repo":{"full_name":"o/r"}}}]
TSJ
echo '{"check_runs":[{"name":"tests","status":"completed","conclusion":"success","app":{"id":1}}]}' > "$TS/cr-$A40.json"
echo '{"check_runs":[{"name":"tests","status":"in_progress","conclusion":null,"app":{"id":1}}]}' > "$TS/cr-$B40.json"
echo '{"check_runs":[{"name":"tests","status":"completed","conclusion":"failure","app":{"id":1},"output":{"title":"t","summary":"assert failed"}}]}' > "$TS/cr-$C40.json"
printf '[{"body":"Laporan qa: lulus\\nCommit: %s","author_association":"OWNER"},{"body":"Laporan security: lulus\\nCommit: %s","author_association":"MEMBER"},{"body":"Laporan perf: lulus Commit: %s","author_association":"NONE"}]' "$A40" "$A40" "$A40" > "$TS/cm-11.json"
printf '[{"body":"Laporan qa: lulus\\nCommit: %s","author_association":"OWNER"}]' "${A40:0:20}$(printf 'f%.0s' $(seq 1 20))" > "$TS/cm-12.json"
printf '[{"body":"Laporan qa: lulus\\nCommit: %s","author_association":"OWNER"},{"body":"Laporan qa: gagal\\nCommit: %s","author_association":"OWNER"}]' "$C40" "$C40" > "$TS/cm-13.json"
mkdir -p "$TS/repo/.aicrew/executors"; sleep 30 & slp=$!; echo "$slp" > "$TS/repo/.aicrew/executors/issue-5.pid"; echo 99999999 > "$TS/repo/.aicrew/executors/issue-6.pid"
TSR() { ( cd "$TS/repo" && env PATH="$TS/bin:$PATH" TSD="$TS" GH_REPO=o/r bash "$root/scripts/tick-status.sh" "$@" ); }
: > "$TS/calls"; tout="$(TSR --header)"; trc=$?; kill "$slp" 2>/dev/null
ok "tick-status (#157): PR hijau dengan vonis qa+security lulus untuk head (komentar NONE diabaikan), eksekutor running" "$(grep -P '^11\t' <<<"$tout" 2>/dev/null || awk -F'\t' '$1==11' <<<"$tout")" "$(printf '11\t5\taaaaaaa\tnone\tlulus\tlulus\t-\trunning\t-')"
ok "tick-status (#157): vonis untuk head lama -> stale; check berjalan -> pending; eksekutor dengan PID mati -> dead" "$(awk -F'\t' '$1==12' <<<"$tout")" "$(printf '12\t6\tbbbbbbb\tpending\tstale\t-\t-\tdead\t-')"
ok "tick-status (#157): vonis gagal terakhir untuk head menang; CI gagal -> code" "$(awk -F'\t' '$1==13' <<<"$tout")" "$(printf '13\t7\tccccccc\tcode\tgagal\t-\t-\t-\t-')"
ok "tick-status (#157): header tetap, PR non-issue dan PR dari fork dilewati, exit 0, urut nomor PR" "$trc|$(head -1 <<<"$tout")|$(awk -F'\t' 'NR>1{print $1}' <<<"$tout" | paste -sd, -)" "0|$(printf 'pr\tissue\thead7\tci\tqa\tsecurity\tperf\texecutor\tgate')|11,12,13"
ok "tick-status (#157): hanya REST: tidak ada panggilan graphql/pr list/issue list/repo view (GraphQL habis tidak mengganggu)" "$(grep -c 'graphql\|^pr list\|^issue list\|^repo view' "$TS/calls")" 0
(cd "$TS/repo" && env PATH="$TS/bin:$PATH" TSD="$TS" GH_REPO=o/r bash "$root/scripts/tick-status.sh" --bogus >/dev/null 2>&1); ok "tick-status (#157): argumen asing -> exit 64" $? 64
# mode lokal: PR dari cabang issue-<n>, vonis dari komentar isu lokal
SMmk; ( cd "$SM" && git checkout -q issue-1 ) >/dev/null 2>&1; ( cd "$SM" && git checkout -q main ) >/dev/null 2>&1
sh1="$(git -C "$SM" rev-parse refs/heads/issue-1)"; SMR bash "$root/scripts/issue.sh" comment 1 --body "Laporan qa: lulus
Commit: $sh1" >/dev/null
ok "tick-status (#157): mode lokal: baris PR dari cabang issue-1, vonis qa dari komentar lokal, ci '-'" "$(SMR bash "$root/scripts/tick-status.sh" | awk -F'\t' '{print $1"|"$2"|"$4"|"$5"|"$6}')" '1|1|-|lulus|-'

# izin Docker sempit hanya bila target tes membutuhkannya (#107)
DK="$tmp/dk"; mkdir -p "$DK/h" "$DK/none" "$DK/comp" "$DK/mk" "$DK/mk2"; for r in none comp mk mk2; do git init -q "$DK/$r"; done
: > "$DK/comp/docker-compose.yml"; printf 'test-db:\n\tdocker compose -f docker-compose.yml up -d\n' > "$DK/mk/Makefile"; printf 'build:\n\tgo build ./...\n' > "$DK/mk2/Makefile"
for r in none comp mk mk2; do ( cd "$DK/$r" && echo '{}' > s.json && HOME="$DK/h" bash "$root/scripts/install-permissions.sh" "$DK/$r/s.json" >/dev/null 2>&1 ); done
dkn() { jq -r '[.permissions.allow[]|select(test("docker"))]|length' "$DK/$1/s.json"; }
ok "install-permissions (#107): izin Docker sempit HANYA bila ada berkas compose atau Makefile yang menyebut docker" "$(dkn none)|$(dkn comp)|$(dkn mk)|$(dkn mk2)" '0|10|10|0'
( cd "$DK/comp" && echo '{}' > s0.json && AICREW_DOCKER=0 HOME="$DK/h" bash "$root/scripts/install-permissions.sh" "$DK/comp/s0.json" >/dev/null 2>&1 ); ( cd "$DK/none" && echo '{}' > s1.json && AICREW_DOCKER=1 HOME="$DK/h" bash "$root/scripts/install-permissions.sh" "$DK/none/s1.json" >/dev/null 2>&1 )
ok "install-permissions (#107): AICREW_DOCKER=0 menekan dan =1 memaksa" "$(jq -r '[.permissions.allow[]|select(test("docker"))]|length' "$DK/comp/s0.json")|$(jq -r '[.permissions.allow[]|select(test("docker"))]|length' "$DK/none/s1.json")" '0|10'
ok "izin Docker (#107): hanya docker info dan docker compose -f <berkas> up|exec|ps|down; tidak pernah docker:*, docker run, docker exec: atau docker compose tanpa -f" "$(jq -r '[.features.docker.allow[]|select(test("^Bash\\((rtk )?docker (info:\\*|compose -f \\* (up|exec|ps|down)\\*)\\)$"))]|length' "$root/templates/autopilot-permissions.json")|$(jq -r '[.features.docker.allow[]|select(test("docker:\\*|docker run|docker exec:|docker rm|docker compose:"))]|length' "$root/templates/autopilot-permissions.json")|$(jq -r '[.permissions.allow[]|select(test("docker"))]|length' "$root/templates/autopilot-permissions.json")" '10|0|0'
# preflight: pada proyek yang butuh Docker, rule yang hilang disebut namanya; bila ada, ok
out="$(cd "$DK/mk" && HOME="$DK/h" bash "$root/scripts/preflight.sh" 2>&1)"
ok "preflight (#107): proyek butuh Docker tanpa izin -> AWAS menyebut Bash(docker info:*)" "$(grep '^AWAS.*izin subagen' <<<"$out" | grep -c 'Bash(docker info:\*)')" 1
out="$(cd "$DK/mk2" && HOME="$DK/h" bash "$root/scripts/preflight.sh" 2>&1)"
ok "preflight (#107): proyek tanpa kebutuhan Docker tidak diminta izin docker" "$(grep '^AWAS.*izin subagen' <<<"$out" | grep -c 'docker')" 0
mkdir -p "$DK/mk/.claude"; printf '{"permissions":{"allow":["Bash(git worktree:*)","Bash(git commit:*)","Bash(git push:*)","Bash(make:*)","Bash(docker info:*)"]}}' > "$DK/mk/.claude/settings.local.json"
out="$(cd "$DK/mk" && HOME="$DK/h" bash "$root/scripts/preflight.sh" 2>&1)"
ok "preflight (#107): dengan Bash(docker info:*) terpasang -> aturan Bash yang dibutuhkan ada" "$(grep -c '^ok.*izin subagen: aturan Bash yang dibutuhkan ada' <<<"$out")" 1
# katalog pesan, tahap D terakhir grup A (#64): cve-check, cve-audit, grants, baseline-scan: en bawaan, id identik dengan teks lama, awalan mesin tetap literal
CD="$tmp/catd"; mkdir -p "$CD"; echo '{"lockfileVersion":1,"dependencies":{}}' > "$CD/package-lock.json"
for l in en id; do
  case "$l" in en) wu='usage: cve-check.sh --list <file>'; wl='tidak lengkap: lockfileVersion 1 without a packages key'; ba='BLOK: .env file added: .env'; au='usage: cve-audit.sh [--dry-run] [<file>...]'; gk="PERINGATAN: unknown grant key 'zzz' (line has no effect)" ;;
    id) wu='pakai: cve-check.sh --list <berkas>'; wl='tidak lengkap: lockfileVersion 1 tanpa kunci packages'; ba='BLOK: berkas .env ditambahkan: .env'; au='pakai: cve-audit.sh [--dry-run] [<berkas>...]'; gk="PERINGATAN: kunci izin tak dikenal 'zzz' (baris tidak berlaku)" ;; esac
  o1="$(AICREW_LANG=$l bash "$root/scripts/cve-check.sh" --list 2>&1)"; o2="$(AICREW_LANG=$l bash "$root/scripts/cve-check.sh" --list "$CD/package-lock.json" 2>&1 >/dev/null)"
  o3="$(printf 'diff --git a/.env b/.env\nnew file mode 100644\n--- /dev/null\n+++ b/.env\n@@ -0,0 +1 @@\n+X=1\n' | AICREW_LANG=$l bash "$root/scripts/baseline-scan.sh" 2>&1)"
  o4="$(AICREW_LANG=$l bash "$root/scripts/cve-audit.sh" --bogus 2>&1)"
  o5="$(AICREW_LANG=$l bash -c 'source "$1/scripts/lib/grants.sh"; wf="## Temporary grants
- Grant: scope=merge; risk=L2; branch=main; zzz=1; expires=2099-01-01T00:00:00Z"; grant_allows L2 main "$wf" 0 "main" 2>&1 >/dev/null' _ "$root")"
  ok "katalog (#64 D): $l: cve-check usage, penanda 'tidak lengkap:' tetap literal, BLOK: baseline-scan, cve-audit usage, PERINGATAN: grants" "$(grep -c -F -- "$wu" <<<"$o1")|$(grep -c -F -- "$wl" <<<"$o2")|$(grep -c -F -- "$ba" <<<"$o3")|$(grep -c -F -- "$au" <<<"$o4")|$(grep -c -F -- "$gk" <<<"$o5")" '1|1|1|1|1'
done

# katalog pesan, tahap D terakhir grup B (#64): en bawaan, id identik dengan teks lama
CB="$tmp/catb"; git init -q "$CB"
for l in en id; do
  case "$l" in
    en) e1='usage: lock.sh <name>'; e2='usage: label.sh integrated|auto'; e3='usage: create|list|view'; e4='usage: epic-link.sh <epic> <children...>'; e5='Usage: board.sh <owner> <proj>'; e6='git repository'; e7='no git remote yet' ;;
    id) e1='pakai: lock.sh <nama>'; e2='pakai: label.sh integrated|auto'; e3='pakai: create|list|view'; e4='pakai: epic-link.sh <epic> <anak...>'; e5='Pemakaian: board.sh <owner> <proj>'; e6='repo git'; e7='belum ada remote git' ;;
  esac
  o1="$(cd "$CB" && AICREW_LANG=$l bash "$root/scripts/lock.sh" nm 2>&1)"; o2="$(cd "$CB" && AICREW_LANG=$l bash "$root/scripts/label.sh" bogus 2>&1)"
  o3="$(cd "$CB" && AICREW_LANG=$l AICREW_QUOTA_MODE=local bash "$root/scripts/issue.sh" bogus 2>&1)"; o4="$(cd "$CB" && GH_REPO=o/r AICREW_LANG=$l bash "$root/scripts/epic-link.sh" 5 2>&1)"
  o5="$(cd "$CB" && AICREW_LANG=$l bash "$root/scripts/board.sh" o 2>&1)"; o6="$(cd "$CB" && AICREW_LANG=$l bash "$root/scripts/preflight.sh" 2>&1)"
  ok "katalog (#64 D grup B): $l: usage lock/label/issue/epic-link/board dan baris preflight" "$(grep -c -F -- "$e1" <<<"$o1")|$(grep -c -F -- "$e2" <<<"$o2")|$(grep -c -F -- "$e3" <<<"$o3")|$(grep -c -F -- "$e4" <<<"$o4")|$(grep -c -F -- "$e5" <<<"$o5")|$(grep -c -F -- "$e6" <<<"$o6")|$(grep -c -F -- "$e7" <<<"$o6")" '1|1|1|1|1|1|1'
done

# katalog pesan, sisa tahap D (#64): argumen tak dikenal (baseline-scan, board), baris rencana tak valid, habis waktu lock
CR="$tmp/catr"; git init -q "$CR"; : > "$CR/plan.tsv"; printf 'abc\tDone\n' > "$CR/plan.tsv"
for l in en id; do
  case "$l" in en) m1='unknown argument: --x'; m2='board: unknown argument: --zz'; m3='lock: '"'"'catr-lk'"'"' is held by pid' ;; id) m1='argumen tak dikenal: --x'; m2='board: argumen tak dikenal: --zz'; m3='lock: '"'"'catr-lk'"'"' dipegang pid' ;; esac
  o1="$(echo | AICREW_LANG=$l bash "$root/scripts/baseline-scan.sh" --x 2>&1)"; o2="$(cd "$CR" && AICREW_LANG=$l bash "$root/scripts/board.sh" o 3 --sync-cards --zz 2>&1)"
  mkdir -p "${TMPDIR:-/tmp}/aicrew-lock-catr-lk"; echo $$ > "${TMPDIR:-/tmp}/aicrew-lock-catr-lk/pid"
  o3="$(AICREW_LANG=$l bash "$root/scripts/lock.sh" catr-lk --wait 1 -- true 2>&1)"; rm -rf "${TMPDIR:-/tmp}/aicrew-lock-catr-lk"
  ok "katalog (#64 sisa): $l: argumen tak dikenal (baseline-scan, board) dan habis waktu lock" "$(grep -c -F -- "$m1" <<<"$o1")|$(grep -c -F -- "$m2" <<<"$o2")|$(grep -c -F -- "$m3" <<<"$o3")" '1|1|1'
done

. "$root/tests/forge.sh"
. "$root/tests/forge-autopilot.sh"
. "$root/tests/forge-guard.sh"

[ "$fails" = 0 ] && echo "SEMUA LULUS" || { echo "$fails GAGAL"; exit 1; }
