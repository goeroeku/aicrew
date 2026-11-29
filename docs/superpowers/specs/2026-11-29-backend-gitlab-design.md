# Backend GitLab untuk jalur autopilot (lapisan forge)

## Masalah
Permintaan dari sesi accentra (repo `aic-lab/accentra`, backend GitLab), atas permintaan pemilik, terhadap aicrew 1.6.1 (issue #189).
Skrip jalur autopilot hanya memakai `gh`. Dihitung 2026-11-29 (`grep -c '\bgh\b\|ghx'`): autopilot.sh 20, resume.sh 14, pr-merge-check.sh 33,
merge-pr.sh 11, integrated.sh 10, codex-prompt.sh 3, file-overlap.sh 2, epic-link.sh 14, board.sh 25, release-report.sh 5, owner-actions.sh 6
(±143 kecocokan). Tidak ada satu pun `glab` di skrip itu (hanya `preflight.sh`, `guard-attribution.sh`, `lib/msg/*`).
Akibat di GitLab: orkestrasi semi-manual, tanpa pemulihan status, tanpa gerbang merge terkode, tanpa polling.
Pemilik ingin autopilot GitLab segera siap. GitLab adalah non-goal eksplisit spec #159 (`2026-11-20-backend-berjenjang-design.md:31`); spec ini membukanya.

## Tujuan
1. Dengan `Forge: gitlab` autopilot menyelesaikan isu sampai merge di GitLab dengan semantik gerbang yang sama seperti GitHub.
2. Tiga jalur backend yang jelas: **github**, **gitlab**, dan **lokal/manual** (`Quota mode: local`, sudah ada; tetap berlaku di kedua forge).
3. Gerbang merge hidup di satu tempat per operasi (bukan 11 salinan) dan teruji dengan `gh`/`glab` palsu.
4. Perilaku GitHub tidak berubah (suite penuh `tests/run.sh` hijau tanpa mengubah tes yang ada selain menambah).

## Non-goal / anti-goal
- Bukan shim yang menerjemahkan `gh` ke `glab` (rapuh di gerbang merge; lihat Pendekatan).
- Bukan cabang `if gitlab` tersebar di tiap skrip (logika gerbang ganda, mudah menyimpang).
- Tidak ada jenjang GraphQL/REST/ETag untuk GitLab: `glab api` REST saja. Jenjang kuota #159 tetap khusus GitHub.
- Tidak ada Forgejo/Gitea/Bitbucket. Tidak ada pengganti GitHub Projects v2 di gelombang 1-3.
- Anti-goal: gerbang GitLab yang lebih longgar dari GitHub (gagal tertutup bila data tak terbaca atau SHA beda).

## Pendekatan (dipilih pemilik: A)
- **A. Lapisan forge** `scripts/lib/forge.sh`: fungsi netral, tiap fungsi punya cabang `github` (gh) dan `gitlab` (glab); `local` mengikuti `ghx_local`/`localstore` yang ada. Dipilih: logika gerbang satu tempat, bisa dites dengan stub.
- B. Cabang `if` per skrip: ditolak, logika gerbang ganda di 11 skrip.
- C. Shim `gh` palsu ke `glab`: ditolak; `gh api repos/.../timeline`, bentuk JSON, `closingIssuesReferences` tak punya padanan 1:1; salah terjemah di gerbang = merge salah.

## Rancangan
**Penentu forge.** `Forge: github|gitlab` di `docs/WORKFLOW.md` (dibaca dari akar checkout utama, pola sama dengan `Quota mode:` di `ghx.sh`, `ghx_local_committed` untuk keputusan merge: dibaca dari cabang tujuan, bukan env). Bila tak ada: deteksi dari URL remote `origin` (host `github.com` -> github; host lain yang cocok dengan `glab auth status`/`GITLAB_HOST` -> gitlab). Tak terdeteksi -> galat jelas, bukan tebakan. `AICREW_FORGE` env hanya untuk tes dan tidak dipakai keputusan merge.

**Fungsi `forge.sh`** (nama final dipilih pembangun; cakupan minimum):
`forge_repo`, `forge_default_branch`, `forge_pr_view` (state, head sha, base, labels, body, mergeable, draft, closing issues), `forge_pr_list` (by head/state), `forge_pr_merge <pr> --sha <head>`,
`forge_pr_notes` (catatan/komentar PR beserta penulis dan waktu), `forge_ci_status <sha>`, `forge_issue_list/view/labels/comment/close`, `forge_label_add/remove`, `forge_auth_ok`.
Bentuk keluaran dinormalkan ke JSON yang sama dengan yang dibaca skrip hari ini (agar `jq` di pemanggil tak berubah).

**Padanan GitLab.** PR = MR (`glab mr`), nomor = IID. Merge dengan pin SHA: `glab mr merge <iid> --sha <head>` (padanan `--match-head-commit`; pembangun wajib memverifikasi flag di `glab` 1.124.0 dan menolak merge bila flag tak ada). Status CI: pipeline MR (`glab api projects/:id/merge_requests/:iid/pipelines`/head pipeline), padanan `check-runs`. Verdict `Laporan qa|security|perf|ci-lokal:` dibaca dari catatan MR (notes) dengan aturan yang sama: terikat head SHA, penulis sah, gagal tertutup. Label isu/MR via `glab api`.

**Gerbang.** `pr-merge-check.sh` dan `merge-pr.sh` memanggil `forge_*`; aturan (owner-hold, needs-security/needs-perf, qa untuk non-doc, izin `ci-local`, waiver, tumpang tindih, integrasi) tidak berubah dan tidak diduplikasi. Jalur kuota-habis (`_ghx_probe`, `local-merge.sh`) tetap khusus github; di gitlab kegagalan `glab` = gagal tertutup, kecuali `Quota mode: local` tercatat.

**Skrip tanpa padanan** (`board.sh` Projects v2, `epic-link.sh` sub_issues): di gitlab keluar bersih dengan pesan katalog (`backend.gitlab_unsupported`, gaya `ghx_require_github`) sampai gelombang 4; bukan galat diam.

## Urutan pengerjaan (gelombang; tiap gelombang satu PR, suite penuh hijau)
1. `lib/forge.sh` + deteksi `Forge:` + tes stub `gh`/`glab` + pesan katalog en/id.
2. Gerbang: `pr-merge-check.sh`, `merge-pr.sh` (verdict dari notes, pin SHA).
3. `autopilot.sh`, `resume.sh`, `integrated.sh`, `codex-prompt.sh` (pesan "none of the git remotes point to a known GitHub host" diperbaiki), `file-overlap.sh`, `owner-actions.sh`.
4. Board/epic/release: `board.sh`, `epic-link.sh`, `release-report.sh`. Keputusan pemilik belum ada; usulan saya: kartu = label berskop `status::...` dibaca board GitLab. Bila pemilik menolak, `board.sh` tetap no-op di gitlab.

## Pengujian
`gh` dan `glab` palsu di `tests/` (pola stub yang sudah dipakai suite): tiap fungsi `forge_*` diuji di kedua cabang dengan fixture JSON; gerbang diuji: SHA beda ditolak, verdict basi (head lama) ditolak, penulis tak sah ditolak, `glab` gagal -> tolak. Uji manual satu kali terhadap `aic-lab/accentra` oleh pemilik/sesi accentra setelah gelombang 3 (tidak bisa saya verifikasi tanpa repo itu).

## Diserahkan ke pembangun
Nama fungsi dan pembagian berkas; bentuk JSON normal yang tepat; cara menemukan `project id`/URL-encode path di `glab api`; strategi polling (`--paginate` vs `per_page`); kunci pesan katalog.

## Risiko
`glab` beda versi (flag `--sha`), self-hosted GitLab (host non-`gitlab.com`), nomor IID vs ID di API, notes sistem vs notes pengguna untuk verdict (harus menolak notes yang bisa dipalsukan pihak tak sah).

## Keputusan tambahan (hasil pemeriksaan pembangun; tanda [saya] = keputusan penulis, bukan pemilik)
- **Penulis tepercaya** (`pr-merge-check.sh:167` hari ini: `authorAssociation` OWNER/MEMBER/COLLABORATOR): di GitLab = anggota proyek dengan `access_level >= 30` (Developer+) dari API members proyek (termasuk yang diwarisi grup). Bukan anggota atau tak terbaca = tak tepercaya. **Dikonfirmasi pemilik 2026-11-29** (Developer+, usul penulis diterima).
- **Pin SHA** [saya]: pakai `glab mr merge --sha` bila ada di versi terpasang; bila tidak, `glab api -X PUT projects/:id/merge_requests/:iid/merge` dengan parameter `sha`. Keduanya menolak bila head berbeda. Bila keduanya tak mungkin: gagal tertutup, tidak merge.
- **Gaya merge** [saya]: merge commit biasa (setara `gh pr merge --merge`), tanpa squash/fast-forward, tanpa "merge when pipeline succeeds"; gerbang sendiri sudah menuntut CI hijau.
- **Isu penutup** [saya]: pakai `GET .../merge_requests/:iid/closes_issues`; untuk target non-default (API itu hanya melihat cabang default) cadangan = parse "Closes/Fixes/Resolves #N" di deskripsi MR. Keduanya kosong = gagal tertutup di GitLab (di GitHub perilaku lama tidak berubah).
- **CI hijau** [saya]: pipeline head MR berstatus `success`, atau job gagal hanya yang `allow_failure`. Pipeline tak ada, `skipped`, atau terhenti di job manual = tidak hijau (gagal tertutup). Pipeline dengan job bridge (child/multi-project) yang tidak `success` = merah. Revisi 2026-11-29 (hasil review gerbang): klasifikasi infrastruktur `ci-classify.sh` dan izin `ci-local` TIDAK berlaku di GitLab (pipeline gagal = tolak; lebih ketat, bukan lebih longgar); L2 di GitLab bergantung pada pembacaan WORKFLOW.md lewat ref dan perlu uji nyata.
- **Cakupan skrip** [saya]: ada 35 skrip memakai `gh`. Gelombang 1 membuat inventaris dengan menelusuri pohon panggilan autopilot sampai merge; skrip di pohon itu (mis. `tick-status.sh`, `issue-close.sh`, `label*.sh`, `worktree-for-issue.sh`, `cleanup.sh`) dimigrasi di gelombang 3. Sisanya (`cve-audit.sh`, `backend-sync.sh`, `local-merge.sh`, dst.) tetap khusus GitHub dan keluar dengan pesan `backend.gitlab_unsupported`. `forge.sh` membungkus `ghx_*` di cabang github; `ghx.sh` tidak diubah. Kriteria "siap" gelombang 3: satu isu berjalan isu -> MR -> gerbang -> merge -> label/resume di GitLab tanpa langkah manual.
- **Deteksi** [saya]: `Forge:` yang bertentangan dengan host remote = galat, bukan peringatan. Host remote lebih dari satu atau `glab` belum login = galat dengan petunjuk mengisi `Forge:`.
- **Label** [saya]: nama tanpa skop (`needs-security`, `owner-hold`, dst.) dipetakan 1:1; `forge_label_add` membuat label bila belum ada. Label `status::` hanya gelombang 4.
- **Tes** [saya]: stub `glab` dan tes forge di berkas tes baru yang dipanggil `tests/run.sh` (bukan menambah berkas 424K itu); tes paritas katalog en/id yang ada tetap harus hijau.

## Revisi setelah review akhir (2026-11-29)
- `forge_pr_merge` bersifat posisional `<pr> <sha>` (bukan `--sha`). Di GitLab selalu lewat API `PUT .../merge` dengan `sha`, tanpa `merge_when_pipeline_succeeds`; hasil dibaca ulang (`state==merged` dan `sha==pin`) dan antrean auto-merge dibatalkan bila gagal.
- Deteksi forge: GitLab hanya bila `glab auth status --hostname <host>` berhasil atau host = `GITLAB_HOST`; `Forge:` yang bertentangan dengan remote = galat (exit 2 di semua skrip; autopilot memakai kode keluar tersendiri).
- Skrip di luar pohon autopilot (`tick-status.sh`, `issue-close.sh`, `label-remove.sh`, `awaiting-release.sh`, `release-*`, `board*`, `epic-link.sh`) keluar 2 di GitLab; `cleanup.sh` dilewati. Gelombang 4 menunggu keputusan pemilik.
- Skill orchestrate/breakdown/kickoff memuat instruksi GitLab (`glab`) agar agen yang dijalankan autopilot tidak memakai `gh`.
- Fungsi `forge_auth_ok`, `forge_issue_close`, `forge_issue_labels`, dan field `mergeable` di `forge_pr_view` tidak dibuat (tidak dibutuhkan jalur autopilot; YAGNI).
