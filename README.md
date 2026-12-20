# Web-rumahrapaa

Portofolio personal statis dengan ruang arsip privat untuk cerita dan foto. Arsip menggunakan Supabase Edge Function dan bucket privat; PIN dan service-role key tidak dimasukkan ke kode frontend.

## Menghubungkan GitHub Actions ke Supabase

Repo ini memiliki workflow untuk deploy otomatis fungsi `archive` ke project Supabase setiap ada perubahan pada `supabase/functions/archive/` atau `supabase/config.toml`.

1. Buat token di [Supabase Account → Access Tokens](https://supabase.com/dashboard/account/tokens). Jangan kirim atau commit token tersebut.
2. Buka **GitHub repo → Settings → Secrets and variables → Actions → New repository secret**.
3. Isi nama secret `SUPABASE_ACCESS_TOKEN`, tempel token sebagai nilainya, lalu simpan.
4. Jalankan workflow **Actions → Deploy Supabase archive → Run workflow** untuk deploy pertama. Deploy berikutnya berjalan otomatis saat file fungsi/config diubah pada `main`.

## Menyiapkan arsip privat

1. Project Supabase sudah diarahkan dari frontend melalui `supabase-config.js`.
2. Di Supabase Dashboard > **SQL Editor**, jalankan isi `supabase/schema.sql`. Jalankan ulang setelah perubahan skema agar tabel video dan batas penyimpanan diperbarui; foto lama akan tetap tersedia.
3. Di **Edge Functions → Secrets**, isi `ARCHIVE_PIN` dengan PIN baru yang tidak pernah dipublikasikan dan `ARCHIVE_SESSION_SECRET` dengan string acak rahasia minimal 32 karakter. Jangan commit atau bagikan secrets ini.
4. Pastikan secrets bawaan `SUPABASE_URL` dan `SUPABASE_SERVICE_ROLE_KEY` tersedia untuk fungsi. Jangan pernah masukkan service-role key ke frontend atau GitHub repo.
5. Setelah workflow pertama berhasil, buka situs dan gunakan PIN. Unggah JPG, PNG, atau WebP hingga 20 MB; browser mengecilkan foto dan mengubahnya ke JPEG sebelum diunggah ke bucket `kenangan` yang privat. Format yang tidak didukung browser (misalnya HEIC di beberapa perangkat) perlu dikonversi ke JPG terlebih dahulu.

Arsip foto mendukung maksimal 20 foto, masing-masing dengan caption opsional hingga 200 karakter. Arsip juga mendukung maksimal 2 video, masing-masing maksimal 50 MB, dengan caption opsional hingga 200 karakter. Format video yang didukung: MP4/M4V, WebM, MOV, dan 3GP. Video yang melebihi batas dikompres lokal menggunakan WebCodecs sebelum diunggah; untuk batas arsip 50 MiB, bitrate awal menargetkan hasil sekitar 49 MiB. Encoding mengutamakan akselerasi hardware dan membatasi output ke 540p/20 fps untuk mengurangi beban perangkat; jika hasil tetap melewati batas, kompresor mencoba ulang dengan bitrate lebih rendah hingga ukuran file masuk batas (maksimal tiga percobaan). Kecepatan aktual bergantung pada dukungan encoder dan kemampuan perangkat. Browser modern yang mendukung WebCodecs (Chrome atau Edge terbaru disarankan) diperlukan. Kode kompresor Mediabunny disimpan lokal di repo beserta lisensi MPL-2.0-nya. Video diunggah langsung ke Supabase Storage menggunakan signed upload, sementara Edge Function memeriksa file dan menyelesaikan penyimpanannya. Untuk memakai batas 50 MB, project Supabase dan bucket `kenangan` harus mengizinkan file 50 MB; jalankan ulang `supabase/schema.sql`, atur batas ukuran global di Dashboard Storage menjadi 50 MB, dan deploy ulang fungsi `archive`.

Fitur **Ruang Rahasia** memungkinkan pengunjung membuat ruang terpisah untuk cerita, maksimal 20 foto, dan maksimal 5 video (maksimal 20 MB per video). Sandi minimal 12 karakter, disimpan dalam bentuk hash, dan dipakai sebagai satu-satunya cara menemukan ruang. Sandi yang sama membuka ruang yang sama; bagikan hanya kepada orang tepercaya. Setelah menjalankan ulang `supabase/schema.sql`, deploy fungsi `archive`.

**Penting:** PIN enam digit mudah ditebak. Fungsi membatasi 5 kegagalan per IP setiap 15 menit; untuk privasi lebih kuat gunakan PIN/frasa panjang. Siapa pun yang mengetahui PIN dapat melihat, menambah, dan menghapus foto serta cerita. Jangan simpan informasi sangat sensitif.

Foto yang sebelumnya pernah masuk ke repo publik masih dapat tersimpan di riwayat commit lama. Menghapusnya sepenuhnya memerlukan penulisan ulang riwayat Git.

## Menjalankan

Buka `index.html` atau gunakan server lokal. Arsip baru aktif setelah skema SQL dijalankan, secrets diatur, dan workflow deploy sukses.
