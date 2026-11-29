# Tes lapisan forge (#189): di-source dari tests/run.sh sebelum ringkasan akhir (memakai ok, $fails, $tmp, $root).
export AICREW_LANG=id
FG="$tmp/forge"; mkdir -p "$FG/bin"
printf '#!/bin/sh\n[ "$1 $2" = "auth status" ] && exit "${GLAB_AUTH:-0}"\nexit 1\n' > "$FG/bin/glab"; chmod +x "$FG/bin/glab"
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
