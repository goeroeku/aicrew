# Tes sisa pohon autopilot + penjaga inventaris (#189, Task 7): di-source dari tests/run.sh setelah tests/forge-autopilot.sh
# (memakai ok, $fails, $tmp, $root, FG, AF, APR, APFIX, APCALLS, fgrepo dari berkas-berkas itu).
export AICREW_LANG=id
# --- Penjaga inventaris: skrip yang menyebut `gh` wajib source forge.sh, memanggil forge_require_github, atau ada di tests/forge-github-only.txt ---
allow="$(grep -v '^[[:space:]]*#' "$root/tests/forge-github-only.txt" 2>/dev/null | awk 'NF{print $1}')"
miss=""
for f in "$root"/scripts/*.sh "$root"/scripts/lib/*.sh; do
  grep -qE '\bgh\b' "$f" || continue; rel="${f#$root/}"
  grep -qE 'lib/forge\.sh|forge_require_github' "$f" && continue
  grep -qxF "$rel" <<<"$allow" && continue
  miss="$miss $rel"
done
ok "guard: setiap skrip yang menyebut gh memakai forge atau ada di daftar github-only (kurang:$miss)" "$miss" ""
stale=""; for a in $allow; do [ -f "$root/$a" ] || stale="$stale $a"; done
ok "guard: daftar github-only tak memuat berkas yang tak ada ($stale)" "$stale" ""
ok "guard: daftar github-only memberi alasan di setiap baris" "$(grep -v '^[[:space:]]*#' "$root/tests/forge-github-only.txt" 2>/dev/null | awk 'NF==1' | wc -l | tr -d ' ')" 0

GF="$AF/fix2"; mkdir -p "$GF"
GR() { ( cd "$FG/apg" && PATH="$AF/bin:$PATH" APFIX="$GF" AICREW_FORGE= "$@" ); }
echo '[{"id":1,"access_level":40,"state":"active"},{"id":2,"access_level":10,"state":"active"}]' > "$GF/P_members_all.json"
echo '{"iid":5,"state":"opened","title":"Judul Lima","description":"Isi isu lima","labels":[]}' > "$GF/P_issues_5.json"
echo '[{"id":1,"body":"Dari pemilik","author":{"id":1,"username":"o"},"system":false,"created_at":"2026-01-01T00:00:00Z"},{"id":2,"body":"Dari tamu","author":{"id":2,"username":"t"},"system":false,"created_at":"2026-01-01T00:00:01Z"}]' > "$GF/P_issues_5_notes.json"
# --- codex-prompt.sh di gitlab ---
: > "$APCALLS"; out="$(GR bash "$root/scripts/codex-prompt.sh" 5 2>&1)"; rc=$?
ok "codex-prompt gitlab: judul + isi + komentar anggota tepercaya saja, tanpa gh" "$rc|$(grep -c '^# Issue #5: Judul Lima' <<<"$out")|$(grep -c 'Isi isu lima' <<<"$out")|$(grep -c 'Dari pemilik' <<<"$out")|$(grep -c 'Dari tamu' <<<"$out")|$(grep -c '^gh ' "$APCALLS")" '0|1|1|1|0|0'
GR bash "$root/scripts/codex-prompt.sh" 99 >/dev/null 2>&1; ok "codex-prompt gitlab: isu tak terbaca -> exit 1" "$?" 1
# --- blocked-list / blocked-mark / blocked-note di gitlab ---
echo '[{"iid":3,"labels":["blocked"]}]' > "$GF/P_issues@blocked.json"
echo '[{"id":9,"body":"blocked: butuh kunci API","author":{"id":1,"username":"o"},"system":false,"created_at":"2026-01-01T00:00:00Z"}]' > "$GF/P_issues_3_notes.json"
ok "blocked-list gitlab: #n<TAB>alasan dari catatan terakhir" "$(GR bash "$root/scripts/blocked-list.sh" 2>&1)" "$(printf '#3\tbutuh kunci API')"
echo '{"iid":4,"state":"opened","title":"x","description":"","labels":["in-progress"]}' > "$GF/P_issues_4.json"
echo '{"iid":6,"state":"opened","title":"x","description":"","labels":["blocked"]}' > "$GF/P_issues_6.json"
: > "$APCALLS"; GR bash "$root/scripts/blocked-mark.sh" 4 "alasan uji" >/dev/null 2>&1; rc=$?
ok "blocked-mark gitlab: label blocked + satu komentar, tanpa gh" "$rc|$(grep -c 'add_labels=blocked' "$APCALLS")|$(grep -c "POST projects/$P_/issues/4/notes .*body=blocked: alasan uji" "$APCALLS")|$(grep -c '^gh ' "$APCALLS")" '0|1|1|0'
: > "$APCALLS"; GR bash "$root/scripts/blocked-mark.sh" 6 "lagi" >/dev/null 2>&1; rc=$?
ok "blocked-mark gitlab: sudah berlabel blocked = tanpa tulis (idempoten)" "$rc|$(grep -c ' -X ' "$APCALLS")" '0|0'
GR bash "$root/scripts/blocked-mark.sh" 98 "x" >/dev/null 2>&1; ok "blocked-mark gitlab: isu tak terbaca -> exit non-nol" "$([ $? -ne 0 ] && echo nz)" nz
echo '[]' > "$GF/P_merge_requests_7_notes.json"; : > "$APCALLS"; out="$(GR bash "$root/scripts/blocked-note.sh" 7 'git push' 2>&1)"; rc=$?
ok "blocked-note gitlab: satu komentar MR + petunjuk izin" "$rc|$(grep -c "POST projects/$P_/merge_requests/7/notes .*body=blocked-by-permission: git push" "$APCALLS")|$(grep -c 'git push' <<<"$out")|$(grep -c '^gh ' "$APCALLS")" '0|1|1|0'
echo '[{"id":3,"body":"blocked-by-permission: git push","author":{"id":1,"username":"o"},"system":false,"created_at":"2026-01-01T00:00:00Z"}]' > "$GF/P_merge_requests_7_notes.json"; : > "$APCALLS"
GR bash "$root/scripts/blocked-note.sh" 7 'git push' >/dev/null 2>&1; ok "blocked-note gitlab: komentar sama sudah ada = tidak diulang" "$(grep -c ' -X POST' "$APCALLS")" 0
# --- owner-actions.sh di gitlab ---
echo '[{"iid":5,"state":"opened","title":"Judul Lima","description":"","labels":["needs-principal"]},{"iid":6,"state":"opened","title":"Tahan","description":"","labels":["owner-hold"]}]' > "$GF/P_issues.json"
echo '[{"iid":8,"state":"opened","title":"PR delapan","source_branch":"issue-8","sha":"abcdef1234567","target_branch":"main","draft":false,"source_project_id":1,"target_project_id":1,"labels":[],"description":"","merged_at":null}]' > "$GF/P_merge_requests.json"
echo '[{"id":4,"body":"owner-action: jalankan chmod | chmod +x a.sh | izin","author":{"id":1,"username":"o"},"system":false,"created_at":"2026-01-01T00:00:00Z"}]' > "$GF/P_issues_5_notes.json"
rm -rf "$AF/oa"; : > "$APCALLS"; out="$(GR bash "$root/scripts/owner-actions.sh" "$AF/oa" 2>&1)"; rc=$?
ok "owner-actions gitlab: 4 item (needs-principal, owner-hold, blocked, MR menunggu merge) + catatan agen, tanpa gh" "$rc|$(grep -c '(4 ' <<<"$out")|$(grep -c '#5' "$AF/oa/owner-actions.md")|$(grep -c 'chmod +x a.sh' "$AF/oa/owner-actions.md")|$(grep -c '#8' "$AF/oa/owner-actions.md")|$(grep -c '^gh ' "$APCALLS")" '0|1|1|1|1|0'
rm -rf "$AF/oa"; GLAB_FAIL=issues GR bash "$root/scripts/owner-actions.sh" "$AF/oa" >/dev/null 2>&1; ok "owner-actions gitlab: baca gagal -> exit 0, tanpa berkas basi" "$?|$([ -f "$AF/oa/owner-actions.md" ] && echo ada || echo tiada)" '0|tiada'
# --- file-overlap.sh di gitlab ---
echo '[{"iid":1,"state":"opened","title":"a","description":"## Related files\n- Expected to touch: src/x.go","labels":[]},{"iid":2,"state":"opened","title":"b","description":"## Related files\n- Expected to touch: src/x.go","labels":[]}]' > "$GF/P_issues.json"
out="$(GR bash "$root/scripts/file-overlap.sh" 2>&1)"; rc=$?; ok "file-overlap gitlab: dua isu terbuka menyentuh berkas sama -> exit 1 + baris overlap" "$rc|$(grep -c 'src/x.go' <<<"$out")" '1|1'
# --- cleanup.sh di gitlab: dilewati (exit 0), tanpa gh ---
: > "$APCALLS"; out="$(GR bash "$root/scripts/cleanup.sh" --after-merge --issue 1 2>&1)"; rc=$?
ok "cleanup gitlab: dilewati dengan pesan, exit 0, tanpa gh" "$rc|$(grep -c 'gitlab' <<<"$out")|$(grep -c '^gh ' "$APCALLS")" '0|1|0'
ok "cleanup gitlab: --hitung mencetak 0" "$(GR bash "$root/scripts/cleanup.sh" --hitung 2>/dev/null | head -1)" 0
# --- skrip khusus GitHub keluar 2 di gitlab dengan backend.gitlab_unsupported ---
for s in issue-close.sh label-remove.sh tick-status.sh backend-sync.sh cve-audit.sh board.sh board-init.sh epic-link.sh release-report.sh scheduled-workflow.sh awaiting-release.sh; do
  : > "$APCALLS"; out="$(GR bash "$root/scripts/$s" 1 x 2>&1 </dev/null)"; rc=$?
  ok "github-only $s di gitlab: exit 2 + 'tidak tersedia di GitLab', tanpa gh" "$rc|$(grep -c 'tidak tersedia di GitLab' <<<"$out")|$(grep -c '^gh ' "$APCALLS")" '2|1|0'
done

# --- release-notes.sh --parse-body (murni teks, dipakai gerbang di kedua forge) tetap jalan di gitlab ---
: > "$APCALLS"; out="$(printf '## Release note\nFixed: x\n' | GR bash "$root/scripts/release-notes.sh" --parse-body 2>&1)"; rc=$?
ok "release-notes --parse-body di gitlab: tidak diblokir guard (exit 0, tanpa pesan GitLab, tanpa gh)" "$rc|$(grep -c 'tidak tersedia di GitLab' <<<"$out")|$(grep -c '^gh ' "$APCALLS")" '0|0|0'

# --- resume.sh / integrated.sh: konflik Forge: vs remote berhenti exit 2 (bukan jatuh ke github) ---
fgrepo cfl git@gitlab.example.com:g/p.git github
( cd "$FG/cfl" && PATH="$AF/bin:$PATH" bash "$root/scripts/resume.sh" >/dev/null 2>&1 ); ok "resume: Forge: bertentangan dengan remote -> exit 2" "$?" 2
( cd "$FG/cfl" && PATH="$AF/bin:$PATH" bash "$root/scripts/integrated.sh" 7 >/dev/null 2>&1 ); ok "integrated: Forge: bertentangan dengan remote -> exit 2" "$?" 2
CF() { ( cd "$FG/cfl" && PATH="$AF/bin:$PATH" bash "$root/scripts/$1" "${@:2}" >/dev/null 2>"$FG/cf.err" ); echo "$?|$(grep -c 'bertentangan' "$FG/cf.err")"; }
for sc in "blocked-list.sh" "blocked-note.sh 7 x" "blocked-mark.sh 7 alasan" "cleanup.sh --count" "owner-actions.sh $FG/cf.d" "codex-prompt.sh 7" "file-overlap.sh"; do
  ok "${sc%% *}: Forge: bertentangan dengan remote -> berhenti exit 2 + pesan (bukan jatuh ke github)" "$(CF $sc)" '2|1'
done
( cd "$FG/cfl" && PATH="$AF/bin:$PATH" AICREW_CAFF=1 bash "$root/scripts/autopilot.sh" --sleep 0 >/dev/null 2>&1 ); ok "autopilot: Forge: bertentangan dengan remote -> exit 7 (bukan 2 = buntu)" "$?" 7

# --- snapshot dua halaman (glab --paginate mencetak tiap halaman berurutan) ---
PG="$AF/pg"; mkdir -p "$PG/bin" "$PG/fix"
printf '%s\n' '#!/bin/sh' '[ "$1 $2" = "auth status" ] && exit 0' 'p=""; for a; do case "$a" in -*) ;; *) p="$a" ;; esac; done' 'k="$(printf "%s" "${p%%\?*}" | sed -E "s#^projects/[^/]+/#P_#; s#[^A-Za-z0-9]+#_#g")"' 'cat "$PGFIX/$k.json" "$PGFIX/$k.p2.json" 2>/dev/null || exit 1' > "$PG/bin/glab"; chmod +x "$PG/bin/glab"
echo '[{"iid":1,"state":"opened","title":"a","labels":["x"],"description":"d1"}]' > "$PG/fix/P_issues.json"; echo '[{"iid":2,"state":"closed","title":"b","labels":[],"description":"d2"}]' > "$PG/fix/P_issues.p2.json"
echo '[{"iid":7,"state":"opened","title":"m","source_branch":"issue-1","sha":"a","target_branch":"main","labels":[],"description":"","source_project_id":1,"target_project_id":1}]' > "$PG/fix/P_merge_requests.json"
echo '[{"iid":8,"state":"merged","title":"n","source_branch":"issue-2","sha":"b","target_branch":"main","labels":[],"description":"","source_project_id":1,"target_project_id":1,"merged_at":"2026-01-01T00:00:00Z"}]' > "$PG/fix/P_merge_requests.p2.json"
PGK() { ( cd "$FG/apg" && PATH="$PG/bin:$PATH" PGFIX="$PG/fix" bash -c '. "$0/scripts/lib/forge.sh"; "$@"' "$root" "$@" ); }
ok "forge gitlab: issues_snapshot menggabung dua halaman" "$(PGK forge_issues_snapshot all | jq -c 'map(.number)')" '[1,2]'
ok "forge gitlab: prs_snapshot menggabung dua halaman" "$(PGK forge_prs_snapshot all | jq -c 'map(.number)')" '[7,8]'

# --- Ujung ke ujung (gitlab palsu, tanpa gh): isu -> MR -> gerbang -> merge -> label -> resume melihatnya selesai ---
E2="$FG/e2ebin"; mkdir -p "$E2/bin"
cat > "$E2/bin/glab" <<'EOS'
#!/bin/sh
# lapisan berstatus di atas glab palsu forge.sh: GET daftar isu/MR dibangun dari fixture satuan; PUT label mengubah fixture isu (bin2 mengubah status MR saat merge)
case "$*" in
  "api -X PUT projects/"*"/issues/"*)
    n="${4##*/}"; f="$FGFIX/glab-P_issues_$n.json"; echo "glab $*" >> "$CALLS_ALL"
    case "$6" in
      add_labels=*) jq --arg l "${6#add_labels=}" '.labels=((.labels // [])+[$l]|unique)' "$f" > "$f.t" ;;
      remove_labels=*) jq --arg l "${6#remove_labels=}" '.labels=((.labels // [])-[$l])' "$f" > "$f.t" ;;
      *) cp "$f" "$f.t" ;;
    esac; mv "$f.t" "$f"; echo '{}'; exit 0 ;;
  "api --paginate projects/"*"/issues?"*labels=?*) echo "glab $*" >> "$CALLS_ALL"; echo '[]'; exit 0 ;;
  "api --paginate projects/"*"/issues?"*) echo "glab $*" >> "$CALLS_ALL"; jq -s . "$FGFIX/glab-P_issues_61.json" | jq '[.[] | .iid=61]'; exit 0 ;;
  "api --paginate projects/"*"/merge_requests?"*) echo "glab $*" >> "$CALLS_ALL"; jq -s . "$FGFIX/glab-P_merge_requests_90.json"; exit 0 ;;
esac
exec "$BIN2/glab" "$@"
EOS
chmod +x "$E2/bin/glab"
fgrepo e2e - gitlab; git clone -q --bare "$FG/e2e" "$FG/e2e-origin.git"; git -C "$FG/e2e" remote add origin "file://$FG/e2e-origin.git"
TIP2="$(git -C "$FG/e2e" rev-parse main)"
ggate_mk 90; jq --arg t "$TIP2" '.merge_commit_sha=$t | .merged_at=null' "$FGFIX/glab-P_merge_requests_90.json" > "$FG/x" && cp "$FG/x" "$FGFIX/glab-P_merge_requests_90.json"
jq '.labels=["in-progress"] | .title="isu 61"' "$FGFIX/glab-P_issues_61.json" > "$FG/x" && cp "$FG/x" "$FGFIX/glab-P_issues_61.json"
pidk="$(cd "$FG/e2e" && PATH="$FG/bin:$PATH" bash -c '. "$0/scripts/lib/forge.sh"; forge_pid' "$root" | sed -E 's#[^A-Za-z0-9]+#_#g')"
echo '{"default_branch":"main"}' > "$FGFIX/glab-projects_$pidk.json"
E2R() { : > "$CALLS_ALL"; ( cd "$FG/e2e" && PATH="$E2/bin:$FG/bin2:$FG/bin:$PATH" BIN2="$FG/bin2" GLAB_SHA_FLAG=1 "$@" 2>&1 ); }
out="$(E2R bash "$root/scripts/resume.sh")"; ok "e2e gitlab: MR terbuka -> resume: continue-pr" "$(printf '%s' "$out" | awk -F'\t' '$1==61{print $2}')" continue-pr
out="$(E2R bash "$root/scripts/merge-pr.sh" 90 main --branch issue-61)"; rc=$?
ok "e2e gitlab: merge-pr.sh (gerbang -> merge pin sha -> --after) exit 0" "$rc|$(grep -c '^ok: ' <<<"$out")" '0|2'
out="$(E2R bash "$root/scripts/resume.sh")"; ok "e2e gitlab: setelah merge, sebelum label -> resume: finish-merge" "$(printf '%s' "$out" | awk -F'\t' '$1==61{print $2}')" finish-merge
out="$(E2R bash "$root/scripts/integrated.sh" 90 61)"; rc=$?; ok "e2e gitlab: integrated.sh 90 61 -> exit 0, label integrated" "$rc|$(jq -r '.labels|join(",")' "$FGFIX/glab-P_issues_61.json")" '0|integrated'
out="$(E2R bash "$root/scripts/resume.sh")"; ok "e2e gitlab: resume tak lagi melihat isu 61 (selesai tanpa langkah manual)" "$(printf '%s' "$out" | awk -F'\t' '$1==61' | wc -l | tr -d ' ')" 0
ok "e2e gitlab: tak ada panggilan gh sepanjang alur" "$(grep -c '^gh ' "$CALLS_ALL")" 0
: > "$APCALLS"; out="$(GR bash "$root/scripts/release-notes.sh" 1 x 2>&1 </dev/null)"; rc=$?
ok "release-notes (mode normal) di gitlab: exit 2 + 'tidak tersedia di GitLab'" "$rc|$(grep -c 'tidak tersedia di GitLab' <<<"$out")" '2|1'
