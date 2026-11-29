# Tes jalur autopilot lewat lapisan forge (#189, Task 6): di-source dari tests/run.sh setelah tests/forge.sh (memakai ok, $fails, $tmp, $root, FG, fgrepo).
AF="$tmp/fga"; mkdir -p "$AF/bin" "$AF/fix"; export APFIX="$AF/fix" APCALLS="$AF/calls" FAKE_AP="$AF/claude"
# glab/gh palsu: GET `api <path>` melayani fixture $APFIX/<kunci>.json (kunci seperti tests/forge.sh); `?labels=X` -> P_issues@X.json atau []; tulis (-X POST/PUT/DELETE) dicatat penuh dan sukses
# (APW_FAIL=1 -> gagal); GLAB_FAIL=<potongan path> -> gagal; label GET tanpa fixture = tak ada (exit 1)
for t in glab gh; do
  cat > "$AF/bin/$t" <<'EOS'
#!/bin/sh
t="$(basename "$0")"; pre=P; [ "$t" = gh ] && pre=R
[ "$t $1 $2" = "glab auth status" ] && exit 0
echo "$t $*" >> "$APCALLS"
[ "$1" = api ] || exit 1
shift; m=GET; p=""
while [ $# -gt 0 ]; do case "$1" in -X) m="$2"; shift ;; -f|-F) shift ;; -*) ;; *) p="$1" ;; esac; shift; done
case "$p" in *"${GLAB_FAIL:-@@}"*) exit 1 ;; esac
[ "$m" = GET ] || { [ -z "${APW_FAIL:-}" ] || exit 1; echo '{}'; exit 0; }
lab="$(printf '%s' "$p" | sed -n 's/.*[?&]labels=\([^&]*\).*/\1/p')"
k="$(printf '%s' "${p%%\?*}" | sed -E 's#^projects/[^/]+/#P_#; s#^repos/[^/]+/[^/]+/#R_#; s#[^A-Za-z0-9]+#_#g')"
if [ -n "$lab" ]; then f="$APFIX/${k}@$lab.json"; [ -f "$f" ] && cat "$f" || echo '[]'; exit 0; fi
f="$APFIX/$k.json"; [ -f "$f" ] || exit 1
cat "$f"
EOS
  chmod +x "$AF/bin/$t"
done
cat > "$AF/bin/claude" <<'EOS'
#!/bin/sh
echo noop
EOS
chmod +x "$AF/bin/claude"
fgrepo apg git@gitlab.example.com:g/p.git gitlab
P_="g%2Fp"
cat > "$APFIX/P_issues.json" <<'EOF'
[{"iid":1,"state":"opened","labels":["in-progress"],"description":"Blocked by #9"},{"iid":2,"state":"opened","labels":["in-review"],"description":""},{"iid":3,"state":"opened","labels":["in-progress"],"description":""}]
EOF
cat > "$APFIX/P_merge_requests.json" <<'EOF'
[{"iid":7,"state":"opened","source_branch":"issue-1","sha":"abcdef1234567","target_branch":"main","draft":false,"source_project_id":1,"target_project_id":1,"labels":["x"],"description":"Closes #1","merged_at":null},
 {"iid":6,"state":"merged","source_branch":"issue-2","sha":"1111111222","target_branch":"main","draft":false,"source_project_id":1,"target_project_id":1,"labels":[],"description":"","merged_at":"2026-11-29T10:00:00.000Z"}]
EOF
APR() { ( cd "$FG/apg" && PATH="$AF/bin:$PATH" AICREW_CAFF=1 AICREW_ERR_SLEEP=0 AICREW_IDLE_LIMIT=0 AICREW_CLAUDE=claude "$@" ); }

# --- forge_label_add / forge_label_remove / forge_issue_comment / forge_default_branch (blok akhir forge.sh) ---
AFK() { ( cd "$FG/apg" && PATH="$AF/bin:$PATH" bash -c '. "$0/scripts/lib/forge.sh"; "$@"' "$root" "$@" ); }
AFH() { ( cd "$FG/gh" && PATH="$AF/bin:$PATH" GH_REPO=o/r bash -c '. "$0/scripts/lib/forge.sh"; "$@"' "$root" "$@" ); }
: > "$APCALLS"; AFK forge_label_add 4 'needs perf'; rc=$?
ok "forge gitlab: label_add membuat label bila belum ada (POST labels), lalu menambah ke isu" "$rc|$(grep -c "^glab api -X POST projects/$P_/labels .*name=needs perf" "$APCALLS")|$(grep -c "^glab api -X PUT projects/$P_/issues/4 .*add_labels=needs perf" "$APCALLS")" '0|1|1'
echo '{"name":"needs-perf"}' > "$APFIX/P_labels_needs_perf.json"; : > "$APCALLS"; AFK forge_label_add 4 needs-perf
ok "forge gitlab: label_add tidak membuat label yang sudah ada" "$(grep -c 'X POST.*labels' "$APCALLS")|$(grep -c 'add_labels=needs-perf' "$APCALLS")" '0|1'
APW_FAIL=1 AFK forge_label_add 4 needs-perf >/dev/null 2>&1; ok "forge gitlab: label_add gagal tulis -> exit non-nol" "$?" 1
: > "$APCALLS"; AFK forge_label_remove 4 in-progress; ok "forge gitlab: label_remove memakai remove_labels" "$?|$(grep -c "^glab api -X PUT projects/$P_/issues/4 .*remove_labels=in-progress" "$APCALLS")" '0|1'
: > "$APCALLS"; AFK forge_issue_comment 4 'halo dunia'; ok "forge gitlab: issue_comment POST notes" "$?|$(grep -c "^glab api -X POST projects/$P_/issues/4/notes .*body=halo dunia" "$APCALLS")" '0|1'
: > "$APCALLS"; AFH forge_label_add 4 'needs perf'; ok "forge github: label_add POST labels[]" "$?|$(grep -c '^gh api -X POST repos/o/r/issues/4/labels .*labels\[\]=needs perf' "$APCALLS")" '0|1'
: > "$APCALLS"; AFH forge_label_remove 4 'needs perf'; ok "forge github: label_remove DELETE (nama ter-encode)" "$?|$(grep -c '^gh api -X DELETE repos/o/r/issues/4/labels/needs%20perf' "$APCALLS")" '0|1'
: > "$APCALLS"; AFH forge_issue_comment 4 'halo'; ok "forge github: issue_comment POST comments" "$?|$(grep -c '^gh api -X POST repos/o/r/issues/4/comments .*body=halo' "$APCALLS")" '0|1'
echo '{"default_branch":"trunk"}' > "$APFIX/projects_g_2Fp.json"; echo '{"default_branch":"dev"}' > "$APFIX/repos_o_r.json"
ok "forge github: default_branch" "$(AFH forge_default_branch)" dev
ok "forge gitlab: default_branch" "$(AFK forge_default_branch)" trunk
GLAB_FAIL=projects AFK forge_default_branch >/dev/null 2>&1; ok "forge gitlab: default_branch tak terbaca -> exit non-nol" "$([ $? -ne 0 ] && echo nz)" nz
ok "forge gitlab: issues_snapshot (bentuk gh: labels objek, state huruf besar, body)" "$(jq -cS "map(del(.title))" <<<"$(AFK forge_issues_snapshot open)")" "$(jq -cS . <<<'[{"number":1,"state":"OPEN","labels":[{"name":"in-progress"}],"body":"Blocked by #9"},{"number":2,"state":"OPEN","labels":[{"name":"in-review"}],"body":""},{"number":3,"state":"OPEN","labels":[{"name":"in-progress"}],"body":""}]')"
ok "forge gitlab: prs_snapshot (bentuk gh)" "$(jq -cS '.[0]|del(.title)' <<<"$(AFK forge_prs_snapshot all)")" "$(jq -cS . <<<'{"number":7,"state":"OPEN","mergedAt":null,"headRefOid":"abcdef1234567","headRefName":"issue-1","baseRefName":"main","isDraft":false,"isCrossRepository":false,"labels":[{"name":"x"}],"body":"Closes #1"}')"
ok "forge gitlab: snapshot gagal baca -> exit non-nol, tanpa keluaran" "$(GLAB_FAIL=issues AFK forge_issues_snapshot all 2>/dev/null | wc -c | tr -d ' ')" 0
ok "forge: snapshot hanya gitlab (github -> exit 1)" "$(AFH forge_issues_snapshot open >/dev/null 2>&1; echo $?)" 1

# --- resume.sh di gitlab: MR MERGED/OPEN/tanpa ---
: > "$APCALLS"
ok "resume gitlab: klasifikasi dari fakta (MR OPEN, MERGED, tanpa MR)" "$(APR bash "$root/scripts/resume.sh" 2>/dev/null | cut -f1,2 | tr '\t\n' '::')" "1:continue-pr:2:finish-merge:3:requeue:"
ok "resume gitlab: kolom 3 detail (MR #6)" "$(APR bash "$root/scripts/resume.sh" 2>/dev/null | awk -F'\t' '$1==2{print $3}')" "PR #6"
echo '[{"iid":5,"state":"opened","labels":["awaiting-release"],"description":""}]' > "$APFIX/P_issues@awaiting-release.json"
ok "resume gitlab: menunggu-rilis lewat forge_issue_list" "$(APR bash "$root/scripts/resume.sh" 2>/dev/null | awk -F'\t' '$2=="check-release"{print $1}' | tr '\n' ' ')" "5 "
ok "resume gitlab: MR tak terbaca -> exit 1 (bukan 'tak ada MR')" "$(GLAB_FAIL=merge_requests APR bash "$root/scripts/resume.sh" >/dev/null 2>&1; echo $?)" 1
ok "resume gitlab: tidak memanggil gh" "$(grep -c '^gh ' "$APCALLS")" 0

# --- integrated.sh di gitlab: label terintegrasi + baca ulang ---
echo '{"iid":7,"state":"merged","source_branch":"issue-1","sha":"abcdef1234567","target_branch":"trunk","draft":false,"source_project_id":1,"target_project_id":1,"labels":[],"description":"","merged_at":"2026-11-29T10:00:00.000Z"}' > "$APFIX/P_merge_requests_7.json"
echo '{"iid":1,"state":"opened","labels":["integrated"],"description":""}' > "$APFIX/P_issues_1.json"
echo '{"iid":2,"state":"opened","labels":["in-progress"],"description":""}' > "$APFIX/P_issues_2.json"
: > "$APCALLS"; out="$(APR bash "$root/scripts/integrated.sh" 7 1 2>&1)"; rc=$?
ok "integrated gitlab: merged ke cabang bawaan -> label dipasang, in-progress/in-review dilepas, exit 0" "$rc|$(grep -c 'add_labels=integrated' "$APCALLS")|$(grep -c 'remove_labels=in-progress' "$APCALLS")|$(grep -c 'remove_labels=in-review' "$APCALLS")" '0|1|1|1'
out="$(APR bash "$root/scripts/integrated.sh" 7 2 2>&1)"; rc=$?
ok "integrated gitlab: baca ulang tanpa label integrated -> exit 1" "$rc|$(grep -c 'integrated: #2 missing integrated label integrated' <<<"$out")" '1|1'
out="$(APR bash "$root/scripts/integrated.sh" 7 9 2>&1)"; rc=$?
ok "integrated gitlab: isu tak terbaca saat verifikasi -> exit 1" "$rc" 1
APW_FAIL=1 APR bash "$root/scripts/integrated.sh" 7 1 >/dev/null 2>&1; ok "integrated gitlab: label gagal dipasang -> exit 1" "$?" 1
echo '{"iid":8,"state":"opened","source_branch":"issue-8","sha":"2222222","target_branch":"main","draft":false,"source_project_id":1,"target_project_id":1,"labels":[],"description":"","merged_at":null}' > "$APFIX/P_merge_requests_8.json"
APR bash "$root/scripts/integrated.sh" 8 >/dev/null 2>&1; ok "integrated gitlab: MR belum merged -> exit 1" "$?" 1
GLAB_FAIL=merge_requests/7 APR bash "$root/scripts/integrated.sh" 7 >/dev/null 2>&1; ok "integrated gitlab: MR tak terbaca -> exit 2 (fail-closed)" "$?" 2
echo '{"iid":9,"state":"merged","source_branch":"issue-9","sha":"3333333","target_branch":"feat","draft":false,"source_project_id":1,"target_project_id":1,"labels":[],"description":"","merged_at":"2026-11-29T10:00:00.000Z"}' > "$APFIX/P_merge_requests_9.json"
APR bash "$root/scripts/integrated.sh" 9 >/dev/null 2>&1; ok "integrated gitlab: merged ke cabang non-bawaan tanpa integrasi dikenal -> exit 2" "$?" 2
ok "integrated gitlab: tidak memanggil gh" "$(grep -c '^gh ' "$APCALLS")" 0

# --- autopilot.sh di gitlab ---
: > "$APCALLS"; rm -rf "$FG/apg/.aicrew"
APR bash "$root/scripts/autopilot.sh" --sleep 0 --stuck 1 >/dev/null 2>&1; rc=$?
ok "autopilot gitlab: satu putaran, sidik jari terbaca -> buntu exit 2" "$rc" 2
ok "autopilot gitlab: ringkasan putaran memuat MR terbuka dengan sha7 dan MR digabung" "$(grep -c 'PR terbuka: #7@abcdef1' "$FG/apg/.aicrew/autopilot.log")" 1
ok "autopilot gitlab: tidak memanggil gh" "$(grep -c '^gh ' "$APCALLS")" 0
rm -rf "$FG/apg/.aicrew"
APR bash "$root/scripts/autopilot.sh" --sleep 0 --wait 1 --wait-max 2 >/dev/null 2>&1; rc=$?
ok "autopilot gitlab: has_open_pr terbaca (MR terbuka) -> menunggu owner, exit 3" "$rc" 3
rm -rf "$FG/apg/.aicrew"; GLAB_FAIL=issues APR bash "$root/scripts/autopilot.sh" --sleep 0 >/dev/null 2>&1; rc=$?
ok "autopilot gitlab: glab gagal 5 kali beruntun -> berhenti exit 6 seperti gh" "$rc|$(grep -c 'percobaan' "$FG/apg/.aicrew/autopilot.log")" '6|5'
rm -rf "$FG/apg/.aicrew"
