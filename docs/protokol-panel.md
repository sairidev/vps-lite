# Protokol panel ↔ VPS Lite

Kontrak berkas antara panel (Blueprint "VPS Lite", lewat API berkas Wings) dan VPS Lite yang
sedang jalan. Tidak ada perubahan di Wings atau node: panel hanya membaca/menulis berkas di
folder server, seperti File Manager.

Semua jalur di bawah relatif terhadap folder server (`/home/container` di dalam container).

| Jalur | Siapa menulis | Isi |
|---|---|---|
| `.vpslite/run/minta/<id>.minta` | panel / perintah di VPS | satu permintaan (satu baris) |
| `.vpslite/run/minta/<id>.jawab` | pengelola layanan | jawaban: baris 1 = kode, sisanya pesan |
| `.vpslite/run/panel.env` | panel | data paket untuk `vps info` dan `vps` |
| `.vpslite/run/info.env` | `vps-mulai` | fakta VPS untuk panel dan kartu info |
| `.vpslite/run/info.txt` | `vps-mulai` | kartu `vps info` tanpa warna (`!info` konsol) |
| `.vpslite/run/disk-mb` | `vpslite pantau` | disk terpakai (MB), diperbarui tiap 120 detik |
| `.vpslite/run/detak` | pengelola layanan | detik epoch; pengelola hidup bila ≤ 6 detik lalu |
| `.vpslite/run/sandi-dari-panel` | pengelola / pantau | sha256 hash root yang dipasang panel |
| `.vpslite/run/sandi-awal` | `vps-mulai` (hanya bila `AKSES_DI_KONSOL=0`) | sandi root acak pertama untuk diambil panel |
| `.vpslite/run/aplikasi.kunci` | pengelola | ada selama satu pemasangan/penghapusan aplikasi |
| `.vpslite/run/layanan/<unit>.status` | pengelola | status layanan |
| `.vpslite/log/aplikasi-<ID>.log` | pengelola | keluaran pemasangan aplikasi |
| `rootfs/var/log/vpslite/<unit>.log` | pengelola | log satu layanan |
| `rootfs/var/lib/vpslite/aplikasi/<ID>.json` | `vps pasang` | status aplikasi (izin 0600) |

## Permintaan

1. Tulis `minta/<id>.minta.tmp` berisi satu baris, lalu **rename** ke `minta/<id>.minta`
   (pengelola hanya membaca `*.minta`, jadi berkas setengah tertulis tidak pernah terbaca).
   `<id>` bebas, huruf/angka/minus, unik per permintaan.
2. Tunggu `minta/<id>.jawab` (pengelola memeriksa tiap 0,5 detik). Baris 1 = kode, sisanya pesan.
   Hapus berkas jawaban sesudah dibaca.
3. Bila `detak` lebih tua dari 6 detik, server mati atau pengelola belum jalan: jangan menunggu,
   tampilkan "server mati". Permintaan yang tertinggal dibuang saat pengelola mulai.

| Permintaan | Kode | Arti |
|---|---|---|
| `start UNIT`, `stop UNIT`, `restart UNIT`, `reload UNIT` | 0 / 1 | sama dengan `systemctl` di dalam VPS |
| `sandi-hash HASH` | 0 | hash dipasang untuk root, berlaku untuk SSH dalam 2–3 detik |
| | 1 | hash tidak valid (bukan `$6$`/`$5$`/bcrypt, atau berisi `:`/spasi) |
| `aplikasi-pasang ID [PORT]` | 0 | pemasangan dimulai di latar; ikuti `aplikasi/<ID>.json` |
| | 1 | ID atau PORT tidak valid |
| | 2 | sedang ada pemasangan/penghapusan lain (`aplikasi.kunci`) |
| `aplikasi-hapus ID [data]` | 0 / 1 / 2 | seperti di atas; `data` juga menghapus data (mis. database) |

`HASH` adalah hasil `crypt()` dari sandi yang diketik pemilik di panel. Panel tidak pernah
mengirim sandi polos ke VPS. Regex yang diterima:
`^\$(6|5)\$[./A-Za-z0-9$=]{8,200}$` atau `^\$2[aby]\$[0-9]{2}\$[./A-Za-z0-9]{53}$`.

Sesudah `sandi-hash` berhasil, `sandi-dari-panel` berisi sha256 (heksadesimal) dari HASH.
`vpslite pantau` menghapus berkas itu begitu hash root di `/etc/shadow` berubah (`passwd`,
`chpasswd`, `vps sandi`). Panel: bila berkas tidak ada atau isinya tidak sama dengan sha256
hash yang disimpan, tandai sandi tersimpan "mungkin sudah tidak berlaku".

## Akses hanya di panel (`AKSES_DI_KONSOL=0`)

Variabel egg `AKSES_DI_KONSOL` (bawaan egg `1`; Blueprint vpslite mengubah bawaan egg-nya
menjadi `0`). Bila `0`:

- Konsol tidak menampilkan alamat SSH/SFTP, port SSH, sidik jari, atau sandi root.
  `vps info` dan `!info` hanya menunjuk ke menu VPS; `vps sandi` tidak membuat sandi.
- `info.env` berisi `AKSES_KONSOL=0` (`1` bila tampil; tidak ada di versi lama = tampil).
- Sandi root acak pertama ditulis ke `.vpslite/run/sandi-awal` (izin 0600): baris 1 sandi,
  baris 2 tanda (sha256 hash root, sama dengan isi `sandi-dari-panel` yang ikut ditulis).
  Panel mengambilnya bila tanda masih sama dengan `sandi-dari-panel`, menyimpannya
  terenkripsi, lalu menghapus `sandi-awal`. Tanda beda = sandi sudah diganti: hapus saja.

ID aplikasi: `nodejs python php nginx mariadb redis` + `APLIKASI_BARU` di `dalam/aplikasi.sh`
(java golang bun deno rust pm2 composer postgresql adminer phpmyadmin wordpress filebrowser
caddy gitea pocketbase codeserver jupyter n8n nodered ntfy uptimekuma memos minecraft).
`skrip/vps-layanan` membaca daftar itu sendiri, jadi aplikasi baru cukup ditambah di
`aplikasi.sh` (dan di katalog panel). PORT: 1–65535, hanya dipakai aplikasi di `APLIKASI_PORT`
(nginx: `listen` situs bawaan diganti ke PORT). Tanpa PORT, aplikasi web memakai port
tambahan pertama yang belum dipakai (`PORT_TAMBAHAN` di `panel.env`).

## Status aplikasi `rootfs/var/lib/vpslite/aplikasi/<ID>.json`

```json
{"id":"nginx","status":"terpasang","port":"2301","url":"","user":"","sandi":"","pesan":"","waktu":1797415471}
```

`status`: `memasang` → `terpasang` atau `gagal` (alasan di `pesan`, rincian di
`.vpslite/log/aplikasi-<ID>.log`). `user`/`sandi` hanya diisi aplikasi yang membuat akun
(mis. WordPress, Gitea, File Browser, ntfy, phpMyAdmin = root MariaDB; JupyterLab: `sandi`
= token); panel membacanya sekali, menyimpannya terenkripsi, lalu boleh mengosongkan kolom
itu. `url` diisi bila halaman masuknya bukan `/` (mis. PocketBase `http://HOST:PORT/_/`);
kosong = `http://HOST:PORT`. Berkas dihapus oleh `aplikasi-hapus`.

## Status layanan `.vpslite/run/layanan/<unit>.status`

Baris `KUNCI=nilai`:

| Kunci | Nilai |
|---|---|
| `keadaan` | `active`, `activating`, `deactivating`, `inactive`, `failed` |
| `hasil` | `success`, `exit-code`, `signal`, `start-limit-hit` |
| `pid` | PID utama (kosong bila mati) |
| `sejak` | detik epoch perubahan keadaan terakhir |
| `jenis` | `simple`, `forking`, `oneshot`, … |
| `deskripsi` | `Description=` unit |

Log layanan: `rootfs/var/log/vpslite/<unit>.log` (dipotong ke 1 MB bila lewat 5 MB).

## `panel.env` (ditulis panel, opsional)

Baris `KUNCI=nilai`. Hanya kunci berikut yang dipakai; nilai dipotong 200 karakter dan
karakter di luar `A-Za-z0-9 ._:/,@+-` dibuang. Berkas ini tidak pernah dijalankan sebagai skrip.

| Kunci | Contoh | Dipakai untuk |
|---|---|---|
| `PAKET` | `VPS Lite 1 GB` | judul kartu `vps info` |
| `DISK_MB` | `5120` | batas disk di `vps` dan `vps info` |
| `PORT_TAMBAHAN` | `2118,2119` | "Port aplikasi" di `vps info` |
| `LOKASI_NAMA` | `Jakarta, ID` | lokasi di `vps info` |
| `PANDUAN` | `https://contoh.com/panduan` | baris bantuan (`https://` saja) |

## `info.env` (ditulis `vps-mulai`, dibaca panel)

`MEREK DISTRO NAMA_DISTRO HOST IP PORT RAM_MB CPU_N LOKASI SANDI_SSH JUMLAH_KUNCI TEROWONGAN
SIDIK_ED25519 SIDIK_RSA VERSI`. `SANDI_SSH`/`TEROWONGAN`: `1` atau `0`. `SIDIK_*`:
`SHA256:…` seperti `ssh-keygen -lf`.
