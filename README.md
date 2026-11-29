# Sistem Persediaan Petshop dan Grooming Dzakiya

Website untuk membantu operasional petshop dan layanan grooming, meliputi katalog produk dan layanan, transaksi, pelanggan, pemasok, retur, data hewan peliharaan, serta laporan jurnal umum. Aplikasi menggunakan Supabase untuk menyimpan dan mengelola data.

## Demo Aplikasi

[Buka Demo Sistem Persediaan Petshop dan Grooming Dzakiya](https://dzakiyakode.github.io/Sistem-Persediaan-Petshop-dan-Grooming-Dzakiya-/#ringkasan)

## Identitas

- **Nama:** Dzakiya Fauziah Mufidaturrizqi
- **NIM:** 12030124120004
- **Mata Kuliah:** Pengkodean dan Pemrograman
- **Dosen Pengampu:** Dr. Totok Dewayanto, S.E., M.Si.,
                    - Akt. Aulizza Abdul Fanni, S.Ak., M.Sc.

## Struktur

- `frontend/` — antarmuka petshop dan grooming.
- `backend/app.js` — server statis/API Node.js tanpa package eksternal.
- `supabase/DZAKIYA_DATABASE_SCHEMA.sql` — skema lengkap yang dapat dijalankan pada project Supabase baru atau project lama tanpa menghapus data.
- `docs/skema-database.md` — diagram relasi, kelompok tabel, aturan integritas, dan catatan akses.

## Instalasi Supabase yang Direkomendasikan

Gunakan skrip skema baru sebagai satu-satunya langkah instalasi:

1. Buka Supabase Dashboard → SQL Editor.
2. Buat query baru.
3. Salin seluruh isi `supabase/DZAKIYA_DATABASE_SCHEMA.sql`.
4. Tekan **Run**.
5. Pastikan tabel inti, modul retur, dan jurnal sudah muncul di Table Editor.

Skrip bersifat aditif dan tidak menghapus data lama. Pada project baru, skrip menyiapkan contoh katalog, pemasok, pelanggan, dan hewan, serta bagan akun. Transaksi dan jurnal dimulai kosong. Untuk rincian tabel, hubungan, serta langkah verifikasi, lihat [`docs/skema-database.md`](docs/skema-database.md).

**Pembaruan fitur Edit/Hapus:** jalankan ulang seluruh skrip yang sama setelah mengunggah pembaruan aplikasi. Fungsi edit dan pembatalan transaksi, pembelian, serta retur menggunakan RPC tambahan agar perubahan stok dan jurnal tetap tercatat. Jalankan skrip pada project Supabase yang digunakan sebelum memakai fitur tersebut.

Satu pelanggan dapat memiliki banyak transaksi produk dan grooming, termasuk pada waktu yang sama. Saat skrip dijalankan ulang, constraint unik lama pada `customer_id` transaksi dihapus agar transaksi tiap jenis tetap berdiri sendiri; data pelanggan tetap digunakan bersama.

**Peringatan:** aplikasi demo tidak memakai login. Supabase memberi role `anon` akses baca/tulis agar website statis tetap dapat berfungsi. Siapa pun yang mengetahui alamat website dapat mengubah data. Jangan gunakan konfigurasi ini untuk data pelanggan atau data usaha nyata; gunakan autentikasi dan RLS sebelum produksi.

## Environment Variables

Frontend statis saat ini menggunakan konstanta pada `frontend/app.js`:

- `SUPABASE_URL`
- `SUPABASE_PUBLISHABLE_KEY`

Backend Node dapat menggunakan:

- `PORT=3000`
- `SUPABASE_URL`
- `SUPABASE_PUBLISHABLE_KEY` untuk penggunaan terbatas
- `SUPABASE_SECRET_KEY` atau `SUPABASE_SERVICE_ROLE_KEY` hanya pada server

Jangan pernah menaruh service role/secret key pada file frontend atau repository publik.

## Menjalankan Lokal

Tanpa Node:

```text
buka frontend/index.html
```

Dengan backend Node:

```text
node backend/app.js
```

Buka `http://localhost:3000`.

## Deployment

GitHub Pages hanya dapat menjalankan frontend statis, bukan backend Node.js. Workflow `.github/workflows/deploy-pages.yml` mengambil `frontend/index.html`, `frontend/app.js`, dan `frontend/styles.css` untuk artifact Pages agar sumber frontend yang diedit benar-benar terbit dan `backend/app.js` tidak tertukar dengan skrip browser.

Untuk memakai workflow tersebut, unggah file workflow ke repository pada path `.github/workflows/deploy-pages.yml`, lalu pada GitHub buka **Settings → Pages → Build and deployment → Source** dan pilih **GitHub Actions**. Jalankan workflow **Deploy Petshop Frontend to GitHub Pages** dari tab **Actions** (atau push perubahan ke tiga file root yang dipantau). Pastikan job berakhir **success** sebelum membuka situs. Project Supabase harus tetap tersedia dan URL/publishable key di `app.js` harus valid. Pastikan juga aturan akses Supabase/RLS mengizinkan operasi yang memang diperlukan aplikasi. Untuk backend Node, gunakan provider yang mendukung server (Render/Railway/VPS); jangan gunakan secret key di browser.

### Deployment Pages

Jangan gunakan **`backend/app.js`** sebagai skrip halaman; file itu memakai API Node.js `require` dan tidak dapat berjalan di browser. Setelah workflow Pages berjalan sukses, muat ulang halaman dengan `Ctrl+F5` dan periksa bahwa asset `app.js` yang dimuat adalah kode frontend browser.

## Integritas

Penjualan, pembelian, penyesuaian stok, penyelesaian grooming, dan pengeluaran dibuat sebagai fungsi PostgreSQL dan jurnalnya harus mengikuti transaksi database yang sama. RLS utama memperbolehkan operasi data oleh `authenticated` user. Jalankan migration hanya pada project yang memang dituju.
