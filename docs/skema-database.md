# Dokumentasi Skema Sistem Persediaan Petshop dan Grooming

Dokumen ini menjelaskan skema basis data aplikasi **Petshop dan Grooming Dzakiya** yang didefinisikan dalam `backend/schema.sql`. Database menggunakan Supabase Postgres dan terdiri dari empat entitas: `customers`, `items`, `transactions`, dan `transaction_details`.

## Tujuan Sistem

Skema mendukung pencatatan pelanggan, katalog produk dan layanan grooming, stok produk, serta transaksi penjualan dan grooming. Produk dan layanan disimpan bersama pada tabel `items`, lalu dibedakan dengan kolom `type`.

## ERD

```mermaid
erDiagram
    CUSTOMERS ||--o{ TRANSACTIONS : melakukan
    TRANSACTIONS ||--|{ TRANSACTION_DETAILS : memiliki
    ITEMS ||--o{ TRANSACTION_DETAILS : dicatat_dalam

    CUSTOMERS {
        uuid id PK
        text name
        text phone UK
        timestamptz created_at
    }
    ITEMS {
        uuid id PK
        text name
        text type
        text category
        numeric price
        integer stock
        integer low_stock_threshold
        timestamptz created_at
    }
    TRANSACTIONS {
        uuid id PK
        uuid customer_id FK
        text kind
        numeric total
        timestamptz created_at
    }
    TRANSACTION_DETAILS {
        uuid id PK
        uuid transaction_id FK
        uuid item_id FK
        integer quantity
        numeric unit_price
        numeric line_total
    }
```

## Penjelasan Relasi

- **Customers ke Transactions: satu ke banyak.** Satu pelanggan dapat belum memiliki transaksi atau memiliki banyak transaksi. Setiap transaksi harus dimiliki tepat satu pelanggan melalui `transactions.customer_id`.
- **Transactions ke Transaction Details: satu ke banyak.** Satu transaksi berisi satu atau lebih baris rincian. Fungsi pencatatan transaksi memvalidasi bahwa minimal satu item dikirim. Jika transaksi dihapus, rinciannya ikut dihapus melalui `ON DELETE CASCADE`.
- **Items ke Transaction Details: satu ke banyak.** Satu item dapat muncul pada banyak rincian transaksi. Setiap rincian menunjuk tepat satu produk atau layanan.
- **Transactions dan Items secara konseptual banyak ke banyak.** Relasi tersebut direalisasikan melalui `transaction_details`, yang menyimpan jumlah dan snapshot harga item ketika transaksi terjadi.

## Entitas dan Kolom

### `customers`

Menyimpan identitas pelanggan.

| Kolom | Tipe | Aturan dan fungsi |
| --- | --- | --- |
| `id` | `uuid` | Primary key; dibuat otomatis dengan `gen_random_uuid()`. |
| `name` | `text` | Nama pelanggan; wajib diisi. |
| `phone` | `text` | Nomor telepon; boleh kosong (`NULL`) dan unik jika diisi. |
| `created_at` | `timestamptz` | Waktu pembuatan baris; default `now()`. |

Saat transaksi tanpa nomor telepon dibuat, fungsi akan mencari pelanggan dengan nama yang sama tanpa membedakan huruf besar-kecil. Jika belum ada, pelanggan baru dibuat. Jika nomor telepon diberikan, nomor digunakan untuk menemukan atau memperbarui pelanggan yang sama.

### `items`

Menyimpan produk persediaan dan layanan grooming.

| Kolom | Tipe | Aturan dan fungsi |
| --- | --- | --- |
| `id` | `uuid` | Primary key dengan UUID otomatis. |
| `name` | `text` | Nama produk atau layanan; wajib diisi. |
| `type` | `text` | Hanya `product` atau `service`. |
| `category` | `text` | Kategori; default `Umum`. |
| `price` | `numeric(12,2)` | Harga tidak boleh negatif. |
| `stock` | `integer` | Stok tidak boleh negatif; default `0`. Layanan harus memiliki stok `0`. |
| `low_stock_threshold` | `integer` | Batas minimum stok tidak boleh negatif; default `5`. |
| `created_at` | `timestamptz` | Waktu pembuatan baris; default `now()`. |

Pemeriksaan `CHECK` pada `type` membatasi jenis item. Pemeriksaan lain memastikan stok dan batas minimum tidak negatif serta layanan tidak dicatat sebagai barang bersedia stok.

### `transactions`

Menyimpan kepala transaksi.

| Kolom | Tipe | Aturan dan fungsi |
| --- | --- | --- |
| `id` | `uuid` | Primary key dengan UUID otomatis. |
| `customer_id` | `uuid` | Foreign key ke `customers.id`; wajib diisi. |
| `kind` | `text` | Jenis transaksi: `sale` atau `grooming`. |
| `total` | `numeric(12,2)` | Total transaksi; tidak boleh negatif dan diawali `0` sebelum dihitung. |
| `created_at` | `timestamptz` | Waktu transaksi; default `now()`. |

### `transaction_details`

Menyimpan item-item dalam transaksi beserta harga saat transaksi dilakukan.

| Kolom | Tipe | Aturan dan fungsi |
| --- | --- | --- |
| `id` | `uuid` | Primary key dengan UUID otomatis. |
| `transaction_id` | `uuid` | Foreign key ke `transactions.id`; rincian ikut terhapus bersama transaksi. |
| `item_id` | `uuid` | Foreign key ke `items.id`. |
| `quantity` | `integer` | Jumlah item; harus lebih besar dari `0`. |
| `unit_price` | `numeric(12,2)` | Snapshot harga per unit pada waktu transaksi; tidak boleh negatif. |
| `line_total` | `numeric(12,2)` | Total baris, dihitung sebagai `unit_price × quantity`; tidak boleh negatif. |

Penyimpanan `unit_price` dan `line_total` di rincian mempertahankan harga historis walaupun harga item di katalog berubah kemudian.

## Alur Pencatatan Transaksi

Aplikasi memanggil fungsi Postgres `create_transaction(p_customer_name, p_customer_phone, p_kind, p_items)`. Fungsi ini berjalan sebagai satu transaksi database, sehingga perubahan tidak diterapkan sebagian jika suatu validasi gagal.

1. Memastikan nama pelanggan terisi, jenis transaksi valid, dan daftar item tidak kosong.
2. Menemukan atau membuat pelanggan berdasarkan nomor telepon atau nama.
3. Membuat baris `transactions` untuk pelanggan dan jenis transaksi.
4. Untuk setiap item, mengunci baris `items` dengan `FOR UPDATE`, memeriksa item dan jenisnya, serta memastikan stok cukup untuk penjualan.
5. Membuat satu baris `transaction_details` dengan harga item saat itu.
6. Mengurangi stok hanya untuk `product`. Layanan grooming tidak mengubah stok.
7. Menyimpan jumlah total pada `transactions.total` dan mengembalikan ID serta total transaksi.

Transaksi `sale` hanya dapat berisi item bertipe `product`; transaksi `grooming` hanya dapat berisi item bertipe `service`. Penguncian baris mencegah dua transaksi serentak menjual stok tersedia yang sama.

## Indeks

- `transactions_created_at_idx` mempercepat pengurutan atau pencarian transaksi berdasarkan waktu terbaru.
- `transaction_details_transaction_id_idx` mempercepat pengambilan rincian untuk suatu transaksi.
- Primary key membuat indeks untuk kolom ID masing-masing tabel.

## Data Awal

`schema.sql` menyediakan lima item katalog contoh: tiga produk dan dua layanan grooming. Skrip juga menambahkan sepuluh pelanggan fiktif berbahasa Indonesia tanpa nomor telepon. Seed menggunakan pemeriksaan `NOT EXISTS`, sehingga dapat dijalankan ulang tanpa menggandakan item dengan nama yang sama atau pelanggan dengan nama yang sama tanpa membedakan kapitalisasi.

## Akses dan Keamanan

Konfigurasi skema saat ini menonaktifkan Row Level Security (RLS) pada keempat tabel dan memberi role `anon` hak `SELECT`, `INSERT`, `UPDATE`, dan `DELETE`. Fungsi transaksi juga dapat dipanggil oleh role `anon` serta `service_role`.

Akibatnya, siapa pun yang mengetahui URL project dan publishable key dapat mengakses operasi database yang diberikan kepada role anon. Publishable key memang dirancang untuk penggunaan publik dan bukan pengganti kebijakan keamanan. Aktifkan autentikasi serta RLS dengan kebijakan yang sesuai sebelum memasukkan data pelanggan atau transaksi produksi.

## Menjalankan Skema

1. Buka **Supabase Dashboard → SQL Editor**.
2. Jalankan isi `backend/schema.sql` pada project yang dituju.
3. Pastikan tabel dan fungsi dibuat, lalu akses anon/RLS ditinjau sesuai kebutuhan keamanan.

Untuk diagram tambahan, lihat ERD pada `README.md`.
