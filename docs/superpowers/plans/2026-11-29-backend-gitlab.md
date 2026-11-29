# Backend GitLab (lapisan forge) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Jalur autopilot aicrew berjalan penuh di GitLab (isu -> MR -> gerbang -> merge -> resume) dengan semantik gerbang sama seperti GitHub; jalur lokal (`Quota mode: local`) tetap berlaku di kedua forge.

**Architecture:** `scripts/lib/forge.sh` (di-source) berisi fungsi netral `forge_*` dengan cabang github (membungkus `gh`/`ghx_*`, `ghx.sh` tidak diubah) dan gitlab (`glab api` REST). Keluaran dinormalkan ke bentuk JSON yang sudah dibaca skrip hari ini, jadi `jq` di pemanggil tidak berubah. Skrip dimigrasi per gelombang; yang tak dimigrasi keluar dengan `backend.gitlab_unsupported`.

**Tech Stack:** bash 3.2, `jq`, `gh`, `glab` 1.124.0; tes deterministik tanpa jaringan dengan `gh`/`glab` palsu di PATH.

**Spec:** `docs/superpowers/specs/2026-11-29-backend-gitlab-design.md` (issue #189). Gelombang 4 (board/epic/release) TIDAK ada di plan ini: keputusan pemilik belum ada.

## Global Constraints

- Gagal tertutup: data tak terbaca, SHA beda, CI tak hijau, isu penutup kosong -> tolak merge, exit non-nol.
- Penulis vonis tepercaya di GitLab = anggota proyek `access_level >= 30` (termasuk warisan grup); bukan anggota/tak terbaca = tak tepercaya. Di GitHub tetap `OWNER|MEMBER|COLLABORATOR` (`pr-merge-check.sh:167`).
- Pin SHA: `glab mr merge <iid> --sha <head>` bila flag ada; kalau tidak `glab api -X PUT projects/:id/merge_requests/:iid/merge` dengan `sha`. Merge commit biasa, tanpa squash/ff/"merge when pipeline succeeds".
- CI hijau di GitLab: pipeline head MR `success` (job gagal hanya yang `allow_failure`); tak ada pipeline, `skipped`, atau terhenti di job manual = tidak hijau.
- Penentu: `Forge: github|gitlab` di `docs/WORKFLOW.md` (akar checkout utama; untuk keputusan merge dibaca dari cabang tujuan lewat `git show`, bukan env); cadangan deteksi dari remote `origin`; konflik `Forge:` vs remote = galat. `AICREW_FORGE` hanya untuk tes, tidak dipakai keputusan merge.
- Pesan lewat katalog `scripts/lib/msg/{en,id}.sh` (kunci baru di KEDUA berkas; tes paritas yang ada harus hijau). Kontrak mesin (token vonis, `GAGAL:`) tidak dikatalogkan.
- Perilaku GitHub tidak berubah: `bash tests/run.sh` penuh hijau, tes yang ada tidak diubah selain menambah. Tes baru di `tests/forge.sh`, dipanggil dari ujung `tests/run.sh` (berbagi `ok`, `$fails`, `$tmp`).
- Jangan commit, push, atau merge atas nama agen; commit pesan bahasa Indonesia gaya repo (`Judul: uraian (#189)`), tanpa atribusi AI.

## Review Focus

- MR dari fork / sumber lain proyek: `glab` mengembalikan `source_project_id` berbeda -> gerbang menolak seperti `check-runs` fork di GitHub.
- Catatan sistem GitLab (mis. "added 1 commit") yang kebetulan memuat teks `Laporan qa: lulus` -> tidak boleh dihitung; hanya catatan `system:false` dari penulis tepercaya.
- Vonis `lulus` untuk head lama lalu commit baru didorong -> vonis basi ditolak (sama seperti GitHub).
- Proyek bersarang di grup (`aic-lab/sub/accentra`): path harus di-URL-encode (`%2F`) di `projects/:id`.
- Paginasi: >100 catatan/anggota/pipeline tidak boleh memotong diam-diam (vonis terakhir bisa di halaman 2).

---

### Task 1: Penentu forge dan kerangka tes

**Files:**
- Create: `scripts/lib/forge.sh`, `tests/forge.sh`, `tests/fixtures/forge/` (JSON fixture)
- Modify: `tests/run.sh` (ujung: `. tests/forge.sh` sebelum ringkasan akhir), `scripts/lib/msg/en.sh`, `scripts/lib/msg/id.sh`

**Interfaces:**
- Produces: `forge_kind` -> mencetak `github` atau `gitlab`, exit 0; galat -> pesan `forge.undetected`/`forge.conflict` ke stderr, exit 2. `forge_kind_committed <cabang>` -> sama tetapi membaca `Forge:` dari `git show refs/heads/<cabang>:docs/WORKFLOW.md` (tanpa env). `forge_require_github <nama-skrip>` -> exit 2 + `backend.gitlab_unsupported` bila gitlab. Kunci pesan: `forge.undetected`, `forge.conflict`, `backend.gitlab_unsupported`, `forge.glab_unreadable`.
- Pola baca `Forge:` meniru `ghx_local` (`scripts/ghx.sh:28-37`): `sed -n 's/^[- ]*Forge: *//p'`, kata pertama, huruf kecil.

- [ ] **Step 1: Tes gagal** di `tests/forge.sh`: repo git sementara; (a) WORKFLOW.md `Forge: gitlab` -> `forge_kind` = `gitlab`; (b) tanpa `Forge:` + remote `git@github.com:o/r.git` -> `github`; (c) tanpa `Forge:` + remote `git@gitlab.example.com:g/p.git` dengan `glab` palsu `auth status` sukses -> `gitlab`; (d) `Forge: github` + remote gitlab -> exit 2 dan pesan `forge.conflict`; (e) `forge_kind_committed` mengabaikan `AICREW_FORGE=gitlab` bila cabang mencatat `Forge: github`; (f) `forge_require_github x` di gitlab -> exit 2.
- [ ] **Step 2: Jalankan** `bash tests/run.sh 2>&1 | grep -i forge` -> GAGAL (fungsi belum ada).
- [ ] **Step 3: Implementasi** `forge.sh` dengan fungsi di atas; di-source dari skrip lewat `. "$here/lib/forge.sh"` (meniru `source "$here/ghx.sh"`); tambah kunci pesan di en.sh dan id.sh.
- [ ] **Step 4: Jalankan** `bash tests/run.sh` penuh -> semua `ok`, `fails=0`.
- [ ] **Step 5: Commit** `Forge: penentu github/gitlab dan kerangka tes (#189)`.

### Task 2: Bacaan forge (PR/MR, isu, label, catatan, anggota, CI)

**Files:**
- Modify: `scripts/lib/forge.sh`, `tests/forge.sh`; Create fixture `tests/fixtures/forge/glab-*.json`

**Interfaces:**
- Consumes: `forge_kind` (Task 1).
- Produces (semua keluaran JSON ke stdout, exit non-nol bila gagal baca, tanpa mencetak sebagian):
  - `forge_repo` -> `owner/repo` (gitlab: path penuh `g/sub/p`); `forge_pid` -> id proyek ter-URL-encode (gitlab) / kosong (github).
  - `forge_pr_view <n>` -> `{number,state:"OPEN|MERGED|CLOSED",headSha,baseRef,headRef,isDraft,body,labels:[name],sameRepo:bool}`.
  - `forge_pr_list --head <ref> --state <open|all>` -> `[{number,state,headRef}]` (paginasi penuh).
  - `forge_notes <n>` -> `[{body,author,createdAt,trusted:bool}]`; `trusted` github = authorAssociation OWNER|MEMBER|COLLABORATOR; gitlab = `system:false` DAN penulis `access_level>=30` di `projects/:id/members/all`.
  - `forge_issue_view <n>` -> `{number,state,body,labels:[name]}`; `forge_issue_list --state open [--label L]` -> `[{number,labels:[name]}]`.
  - `forge_closing_issues <pr>` -> baris nomor isu; gitlab: `closes_issues` lalu cadangan parse "Closes|Fixes|Resolves #N" di deskripsi MR untuk target non-default.
  - `forge_ci_status <pr>` -> satu kata `green|red|pending|none` mengikuti aturan CI di Global Constraints; github memetakan `check-runs` seperti `pr-merge-check.sh:110`.

- [ ] **Step 1: Tes gagal** per fungsi di kedua cabang dengan `gh`/`glab` palsu (fixture): bentuk JSON persis di atas; `forge_notes` gitlab: catatan `system:true` berisi `Laporan qa: lulus` -> `trusted:false`; penulis Reporter (access 20) -> `trusted:false`; Developer (30) -> `true`; 150 catatan lintas 2 halaman -> semua muncul; `forge_ci_status`: pipeline `success`->green, `failed`+job gagal bukan allow_failure->red, `manual` terhenti->pending... **tak hijau** (pending), tanpa pipeline->none, `skipped`->none; path proyek bersarang ter-encode `%2F` di URL yang dipanggil stub.
- [ ] **Step 2: Jalankan** -> GAGAL.
- [ ] **Step 3: Implementasi** fungsi-fungsi di atas. Gitlab: `glab api --paginate`; github: bungkus panggilan `gh api` yang sama dengan yang dipakai gerbang hari ini (jangan ubah semantiknya).
- [ ] **Step 4: Jalankan** `bash tests/run.sh` penuh -> hijau.
- [ ] **Step 5: Commit** `Forge: bacaan PR/MR, isu, catatan, CI github+gitlab (#189)`.

### Task 3: forge_pr_merge dengan pin SHA

**Files:** Modify `scripts/lib/forge.sh`, `tests/forge.sh`

**Interfaces:**
- Consumes: `forge_kind`.
- Produces: `forge_pr_merge <pr> <sha>` -> exit 0 hanya bila merge terjadi pada head == `<sha>`; github: `gh pr merge <pr> --merge --match-head-commit <sha>`; gitlab: `glab mr merge <iid> --sha <sha>` bila `glab mr merge --help` memuat `--sha`, kalau tidak `glab api -X PUT projects/:id/merge_requests/:iid/merge -f sha=<sha>`; keduanya tanpa `--squash`/`--auto-merge`/"when pipeline succeeds". Gagal -> exit 1, pesan `forge.merge_failed`.

- [ ] **Step 1: Tes gagal**: stub `glab` dengan dan tanpa `--sha` di help -> perintah yang dipanggil sesuai (dicatat ke `$CALLS`); stub merespons 409/"SHA does not match" -> exit 1 dan tidak ada panggilan kedua yang melonggarkan; `--squash` tidak pernah muncul.
- [ ] **Step 2: Jalankan** -> GAGAL. **Step 3: Implementasi.** **Step 4:** suite penuh hijau.
- [ ] **Step 5: Commit** `Forge: merge dengan pin SHA (#189)`.

### Task 4: Gerbang pr-merge-check.sh lewat forge

**Files:** Modify `scripts/pr-merge-check.sh` (33 panggilan gh/ghx), `tests/forge.sh`; tes lama `tests/run.sh` bagian 2 harus tetap hijau tanpa diubah.

**Interfaces:**
- Consumes: `forge_pr_view`, `forge_notes`, `forge_closing_issues`, `forge_ci_status`, `forge_issue_view` (Task 2).
- Produces: perilaku gerbang identik di github; di gitlab `pr-merge-check.sh <iid> <tujuan> --auto` mencetak `ok: <sha40>` (kontrak dengan `merge-pr.sh:19`) atau `GAGAL: ...`.
- `verdict_ok` (`:171-185`) dan `trusted_cmts` (`:167`) diganti agar membaca `forge_notes` dan memakai field `trusted`; teks vonis, aturan Commit=head, urutan "vonis terakhir menang" tidak berubah.

- [ ] **Step 1: Tes gagal** (gitlab, `glab` palsu): (a) semua hijau + vonis qa dari Developer untuk head -> `ok: <sha>`; (b) vonis untuk SHA lama -> ditolak; (c) vonis dari Reporter / catatan sistem -> ditolak; (d) `needs-security` tanpa `Laporan security: lulus` -> ditolak; (e) `closes_issues` kosong dan deskripsi tanpa "Closes #N" -> ditolak; (f) pipeline manual-terhenti -> ditolak; (g) `glab` gagal baca -> ditolak (gagal tertutup); (h) MR dari fork -> ditolak.
- [ ] **Step 2: Jalankan** -> GAGAL.
- [ ] **Step 3: Migrasi** panggilan data ke `forge_*` bertahap; blok khusus GitHub (kuota, `_ghx_probe`, `actions/runs`/workflows) dibungkus `[ "$(forge_kind)" = github ]`; di gitlab bagian itu dilewati secara eksplisit dengan alasan di komentar, kecuali CI yang diganti `forge_ci_status`.
- [ ] **Step 4: Jalankan** `bash tests/run.sh` penuh: bagian 2 (gerbang github) tetap hijau tanpa perubahan tes.
- [ ] **Step 5: Commit** `Gerbang: pr-merge-check lewat forge, github tak berubah (#189)`.

### Task 5: merge-pr.sh dan jalur lokal tetap utuh

**Files:** Modify `scripts/merge-pr.sh`, `tests/forge.sh`

**Interfaces:** Consumes `forge_kind_committed`, `forge_pr_merge`. `merge-pr.sh <pr> <tujuan> [--branch issue-N]` tak berubah antarmukanya.

- [ ] **Step 1: Tes gagal**: gitlab, gerbang lolos -> `forge_pr_merge` dipanggil dengan sha dari baris `ok:`; gerbang menolak -> tidak ada merge, exit 1, keluaran gerbang dicetak; `Quota mode: local` tercatat di cabang tujuan -> tetap `local-merge.sh` di kedua forge; jalur kuota-habis (`_ghx_probe`) hanya dicoba di github.
- [ ] **Step 2-4:** gagal -> ganti `gh pr merge ... --match-head-commit` (`merge-pr.sh:25`) dengan `forge_pr_merge`, bungkus probe kuota dengan cek github -> suite penuh hijau.
- [ ] **Step 5: Commit** `merge-pr: merge lewat forge (#189)`. **Akhir gelombang 2: buka PR, tunggu persetujuan pemilik.**

### Task 6: autopilot.sh, resume.sh, integrated.sh

**Files:** Modify `scripts/autopilot.sh` (20), `scripts/resume.sh` (14), `scripts/integrated.sh` (10), `tests/forge.sh`

**Interfaces:** Consumes `forge_issue_list`, `forge_pr_list`, `forge_pr_view`, `forge_issue_view`; label tulis `forge_label_add <issue> <label>` / `forge_label_remove <issue> <label>` (buat label bila belum ada di gitlab) dan `forge_issue_comment <n> <body>` ditambahkan ke `forge.sh` di task ini dengan tesnya.

- [ ] **Step 1: Tes gagal** (gitlab): `resume.sh` mengklasifikasi isu `in-progress` dengan MR `MERGED`/`OPEN`/tanpa MR sama seperti github (fixture setara); `integrated.sh` memasang label terintegrasi dan memverifikasi baca-ulang; `autopilot.sh` satu putaran dengan `glab` palsu: sidik jari/ringkasan/`has_open_pr` terbaca, `glab` gagal 5x -> berhenti seperti perilaku `gh`; label dibuat bila belum ada.
- [ ] **Step 2-4:** migrasi; pesan "GitHub/gh saja" di header autopilot.sh:4 dan resume.sh:2 diperbarui; github tak berubah (suite penuh hijau).
- [ ] **Step 5: Commit** `Autopilot/resume/integrated lewat forge (#189)`.

### Task 7: Sisa pohon panggilan dan penjaga inventaris

**Files:** Modify `scripts/codex-prompt.sh`, `scripts/file-overlap.sh`, `scripts/owner-actions.sh`, serta skrip lain di pohon panggilan autopilot yang ditemukan (`tick-status.sh`, `issue-close.sh`, `label.sh`, `label-remove.sh`, `worktree-for-issue.sh`, `cleanup.sh`, `lib/card-sync.sh` bila terbukti dipanggil); Create `tests/forge-github-only.txt`; Modify `tests/forge.sh`

- [ ] **Step 1: Tes gagal (penjaga)**: setiap `scripts/*.sh` dan `scripts/lib/*.sh` yang memuat `\bgh\b` harus `source` `forge.sh`, ATAU memanggil `forge_require_github`, ATAU tercantum di `tests/forge-github-only.txt` (satu nama per baris + alasan). Awalnya gagal untuk skrip yang belum dimigrasi.
- [ ] **Step 2:** telusuri pohon panggilan `autopilot.sh` -> (grep `bash "$here/..."`) untuk menetapkan skrip mana yang dimigrasi; migrasi sisanya yang ada di pohon itu; `codex-prompt.sh` tidak lagi gagal "none of the git remotes point to a known GitHub host" di remote GitLab (tes dengan remote gitlab).
- [ ] **Step 3:** skrip di luar pohon (`cve-audit.sh`, `backend-sync.sh`, `local-merge.sh`, `board.sh`, `epic-link.sh`, `release-report.sh`, dst.) -> `forge_require_github <nama>` di awal atau masuk daftar github-only dengan alasan. Board/epic/release: pesan `backend.gitlab_unsupported` (gelombang 4 menunggu pemilik).
- [ ] **Step 4:** suite penuh hijau; **tes ujung-ke-ujung** satu isu di gitlab (palsu): isu -> MR -> gerbang -> merge -> label -> `resume.sh` melihatnya selesai, tanpa langkah manual.
- [ ] **Step 5: Commit** `Forge: sisa pohon autopilot dan penjaga inventaris (#189)`.

### Task 8: Dokumentasi dan serah-terima uji nyata

**Files:** Modify tempat `Quota mode:` didokumentasikan (cari `grep -rn "Quota mode" docs README* templates skills 2>/dev/null`) untuk menambah `Forge:`; header `scripts/preflight.sh:98-101` bila perlu pesan.

- [ ] **Step 1:** tambah `Forge: github|gitlab` (bawaan: deteksi remote) di dokumen/templat WORKFLOW dan README (Inggris, aturan v1); tanpa berkas baru.
- [ ] **Step 2:** `bash tests/run.sh` penuh hijau; `git diff --stat` ditinjau.
- [ ] **Step 3:** tulis di PR: uji nyata terhadap `aic-lab/accentra` dilakukan pemilik/sesi accentra (tidak diverifikasi oleh agen). Rilis (versi + CHANGELOG) di luar plan ini.
- [ ] **Step 4: Commit** `Dokumentasi: Forge: github|gitlab (#189)`.

## Self-review

- Cakupan spec: penentu (T1), fungsi forge+padanan GitLab (T2-T3), gerbang+verdict+pin SHA (T4-T5), gelombang 3 (T6-T7), skrip tanpa padanan (T7), pengujian (semua), uji manual (T8). Gelombang 4 sengaja keluar.
- Konsistensi nama: `forge_kind`, `forge_kind_committed`, `forge_require_github`, `forge_pr_view/list`, `forge_notes`, `forge_closing_issues`, `forge_ci_status`, `forge_pr_merge`, `forge_label_add/remove`, `forge_issue_comment` dipakai sama di semua task.
- Risiko ukuran: Task 4 (33 panggilan) paling besar; boleh dipecah per blok (data PR, vonis, CI) bila pembangun menilai perlu, asal tes gerbang github tetap hijau di tiap commit.
