# Petshop dan Grooming Dzakiya

Frontend statis HTML/CSS/JavaScript dengan backend opsional Node.js dan database Supabase PostgreSQL.

## Struktur

- `frontend/` — antarmuka petshop dan grooming.
- `backend/app.js` — server statis/API Node.js tanpa package eksternal.
- `backend/schema.sql` — skema awal untuk database baru.
- `supabase/migrations/2026112801_full_upgrade.sql` — upgrade lengkap: supplier, pembelian, stok, pet, booking, grooming, pengeluaran, jurnal, laporan, dan RLS.
- `docs/` — dokumentasi dan ERD.

## Instalasi Supabase yang Direkomendasikan

Gunakan satu file siap jalankan:

1. Buka Supabase Dashboard → SQL Editor.
2. Buat query baru.
3. Salin semua isi `supabase/DZAKIYA_SUPABASE_READY.sql`.
4. Tekan **Run**.
5. Jalankan sekali lagi untuk memastikan seluruh seed bersifat repeatable jika diperlukan.

File ini membuat tabel baru, melengkapi kolom tabel lama, menambahkan fungsi RPC, menonaktifkan RLS untuk akses langsung tanpa login, memberi akses `anon`, dan memasukkan data contoh sederhana.

### Perbaikan transaksi dan nama pelanggan

Jika project sudah memakai `DZAKIYA_SUPABASE_READY_V2.sql`, jalankan `supabase/DZAKIYA_FIX_CREATE_SALE.sql` di SQL Editor setelah versi frontend terbaru dipasang. Patch ini menyimpan snapshot nama dan telepon pada setiap transaksi baru agar nama pada riwayat tidak ikut berubah ketika data pelanggan diperbarui.

Laporan **Jurnal Umum** merinci setiap akun pada sisi debit atau kredit, menampilkan nomor referensi dan total yang harus seimbang. Gunakan filter tanggal/pencarian untuk menyaring entri, atau **Ekspor CSV** untuk mengunduh jurnal sesuai filter yang sedang aktif.

Setelah skema V2 dan patch operasi yang sudah digunakan project diterapkan, jalankan `supabase/DZAKIYA_FIX_CREATE_SALE.sql`, lalu `supabase/DZAKIYA_FIX_JOURNAL_SAK.sql` di SQL Editor. Patch jurnal mencatat pengeluaran lama dan baru, memisahkan pembayaran pembelian ke kas/bank dan utang, serta menyeimbangkan penerimaan penjualan setelah kembalian. Jumlah pembayaran pembelian parsial dari data lama tidak tersimpan dan tidak dapat dipulihkan; pembelian parsial lama diperlakukan sebagai utang yang belum dibayar. Skrip jurnal dapat dijalankan ulang tanpa membuat jurnal pengeluaran duplikat.

## Instalasi Supabase (detail lama)

1. Buat project Supabase.
2. Jalankan `backend/schema.sql` terlebih dahulu pada SQL Editor untuk project baru.
3. Jalankan `supabase/migrations/2026112801_full_upgrade.sql` untuk upgrade modular.
4. Jalankan `supabase/migrations/2026112802_no_login_public_access.sql` agar semua modul dapat dipakai tanpa login.
5. Jalankan `2026112803_simple_seed_all_modules.sql` untuk data contoh seluruh tab baru.
6. Jalankan `2026112804_crud_rpc_all_new_modules.sql` untuk fungsi tambah supplier, hewan, booking, retur penjualan, dan retur pembelian.
7. Pastikan URL project dan publishable key tersimpan pada frontend.

Website ini sengaja dikonfigurasi tanpa sistem login. Data bisnis dapat diakses oleh siapa pun yang memiliki URL/publishable key project. Gunakan hosting private atau deployment pribadi jika data bersifat rahasia.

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

GitHub Pages dapat menjalankan frontend statis. Pastikan project Supabase mengizinkan domain GitHub Pages pada Authentication URL configuration. Untuk backend Node, gunakan provider yang mendukung server (Render/Railway/VPS), set environment variable, dan jangan gunakan secret key di browser.

## Integritas

Penjualan, pembelian, penyesuaian stok, penyelesaian grooming, dan pengeluaran dibuat sebagai fungsi PostgreSQL dan jurnalnya harus mengikuti transaksi database yang sama. RLS utama memperbolehkan operasi data oleh `authenticated` user. Jalankan migration hanya pada project yang memang dituju.
