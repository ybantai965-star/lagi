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
3. Di **Edge Functions → Secrets**, isi `ARCHIVE_PIN` dengan PIN baru yang tidak pernah dipublikasikan, `ARCHIVE_SESSION_SECRET` dengan string acak rahasia minimal 32 karakter, dan `VIDEO_COMPRESS_SECRET` dengan string acak rahasia minimal 32 karakter yang berbeda dari `ARCHIVE_SESSION_SECRET`. Simpan nilai `VIDEO_COMPRESS_SECRET` untuk dipakai juga di Render. Jangan commit atau bagikan secrets ini.
4. Pastikan secrets bawaan `SUPABASE_URL` dan `SUPABASE_SERVICE_ROLE_KEY` tersedia untuk fungsi. Jangan pernah masukkan service-role key ke frontend atau GitHub repo.
5. Setelah workflow pertama berhasil, buka situs dan gunakan PIN. Unggah JPG, PNG, atau WebP hingga 20 MB; browser mengecilkan foto dan mengubahnya ke JPEG sebelum diunggah ke bucket `kenangan` yang privat. Format yang tidak didukung browser (misalnya HEIC di beberapa perangkat) perlu dikonversi ke JPG terlebih dahulu.

### Kompresi video lewat Render

1. Buat Blueprint baru di Render dari repo ini dan gunakan `render.yaml`. Service `rapa-video-compressor` memakai Docker dan FFmpeg. Paket Free dapat tidur setelah tidak aktif, sehingga permintaan pertama mungkin menunggu service hidup kembali.
2. Pada konfigurasi service Render, isi `VIDEO_COMPRESS_SECRET` dengan nilai acak minimal 32 karakter yang sama dengan secret di Supabase. Jangan pernah menaruh secret ini di file atau frontend.
3. Setelah service aktif, salin URL publik Render (misalnya `https://rapa-video-compressor.onrender.com`) ke `videoCompressorUrl` dalam `supabase-config.js`.
4. Di Supabase Dashboard > **Edge Functions → Secrets**, pastikan `VIDEO_COMPRESS_SECRET` memiliki nilai yang sama. Deploy ulang fungsi `archive` setelah perubahan kodenya masuk ke `main`.

Video di atas batas unggah dikirim ke Render lewat koneksi HTTPS, dikompres dengan FFmpeg (target sekitar 49 MiB untuk arsip atau 19 MiB untuk Ruang Rahasia, maksimal 540p/20 fps), lalu dikirim kembali ke browser untuk diunggah ke Supabase Storage privat. Token kompresi berdurasi singkat hanya diterbitkan oleh Edge Function setelah sesi arsip/ruang tervalidasi. Server membatasi input 150 MiB dan durasi 10 menit; file sementara dihapus setelah selesai. Pertimbangkan bahwa video privat diproses sementara oleh Render. Arsip mendukung maksimal 2 video, masing-masing maksimal 50 MB; Ruang Rahasia mendukung maksimal 5 video, masing-masing maksimal 20 MB.

Fitur **Ruang Rahasia** memungkinkan pengunjung membuat ruang terpisah untuk cerita, maksimal 20 foto, dan maksimal 5 video (maksimal 20 MB per video). Sandi minimal 12 karakter, disimpan dalam bentuk hash, dan dipakai sebagai satu-satunya cara menemukan ruang. Sandi yang sama membuka ruang yang sama; bagikan hanya kepada orang tepercaya. Setelah menjalankan ulang `supabase/schema.sql`, deploy fungsi `archive`.

**Penting:** PIN enam digit mudah ditebak. Fungsi membatasi 5 kegagalan per IP setiap 15 menit; untuk privasi lebih kuat gunakan PIN/frasa panjang. Siapa pun yang mengetahui PIN dapat melihat, menambah, dan menghapus foto serta cerita. Jangan simpan informasi sangat sensitif.

Foto yang sebelumnya pernah masuk ke repo publik masih dapat tersimpan di riwayat commit lama. Menghapusnya sepenuhnya memerlukan penulisan ulang riwayat Git.

## Menjalankan

Buka `index.html` atau gunakan server lokal. Arsip baru aktif setelah skema SQL dijalankan, secrets diatur, dan workflow deploy sukses.
