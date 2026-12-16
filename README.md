# VPS Lite

Egg Pterodactyl/Pelican yang memberi **sistem Linux lengkap dengan akses root**: Debian, Ubuntu, Alpine, AlmaLinux, Rocky, Fedora, Arch, Kali, atau openSUSE.

Cukup impor egg dan pakai image-nya. **Wings, node, dan panel tidak perlu diubah.**

*English summary at the bottom.*

## Fitur

| | |
|---|---|
| **Root + pengelola paket** | `apt`, `apk`, `dnf`, `pacman`, `zypper` jalan normal (root tiruan lewat PRoot). |
| **SSH, SFTP, scp, VS Code Remote** | Lewat port utama server: `ssh root@alamat -p PORT`. Masuk pakai sandi atau kunci SSH. |
| **Konsol panel = terminal** | Shell tetap hidup, jadi `cd`, variabel, dan riwayat tidak hilang. Program layar penuh (nano, htop, vim) tampil di konsol. |
| **Tombol lewat teks** | `!atas` `!bawah 5` `!enter` `!esc` `!tab` `^C` `!ctrl x` `!k down*3 enter`. Ketik `!bantuan` untuk daftar lengkap. |
| **Layanan nyala sendiri** | `systemctl start/stop/enable/status`, `service`, dan `journalctl -u` versi VPS Lite. Membaca unit systemd asli bawaan paket (nginx, mariadb, redis, php-fpm, dll). Layanan yang mati dinyalakan lagi sesuai `Restart=`. |
| **Program sendiri jadi layanan** | `vps layanan tambah bot --dir /root/bot -- node index.js` |
| **RAM/CPU sesuai paket** | `free`, `htop`, dan `/proc/meminfo` menampilkan jatah server, bukan angka mesin node. |
| **Aplikasi sekali pasang** | 29 aplikasi tanpa Docker: bahasa (Node.js, Python, PHP, Java, Go, Bun, Deno, Rust), database (MariaDB, Redis, PostgreSQL, phpMyAdmin, Adminer), web (Nginx, Caddy, WordPress, PocketBase), alat (PM2, Composer, File Browser, Gitea, code-server, JupyterLab, n8n, Node-RED, ntfy, Uptime Kuma, Memos), dan server Minecraft Paper. Dari panel (tab VPS › Aplikasi) atau `vps pasang [--port N] <aplikasi>`. Aplikasi web memakai port tambahan server. |
| **Pasang ulang yang aman** | Tombol Reinstall di panel, atau `vps pasang-ulang <distro>`. Sistem lama dipindah ke cadangan dulu (`vps cadangan`). |
| **Backup panel = snapshot VPS** | Seluruh sistem ada di folder server, jadi backup Wings mencadangkan semuanya. |
| **Bahasa Indonesia / English** | Variabel *Bahasa*. |
| **Mirror distro** | Unduhan dari rilis GitHub repo ini. Kalau gagal, otomatis pindah ke images.linuxcontainers.org. |

## Yang tidak bisa

Ini container, bukan VPS dengan kernel sendiri. Yang tidak bisa:

- systemd asli
- Docker di dalamnya
- VPN kernel (WireGuard/OpenVPN TUN)
- iptables
- mount dan swap
- modul kernel
- IP sendiri
- SSH tanpa port

Hanya port yang dialokasikan ke server di panel yang bisa diakses dari luar. Pasang paket dan compile juga sedikit lebih lambat dibanding VPS asli.

## Pasang di panel

1. Admin → Nests → Import Egg → `egg-vps-lite.json`.
2. Buat server dengan egg **VPS Lite**. Minimal 512 MB RAM dan 3 GB disk; 1 GB RAM disarankan.
3. Server terpasang saat dibuat (1–3 menit). Begitu nyala, konsol menampilkan alamat SSH dan sandi root awal.

Catatan untuk admin:
- **`check_permissions_on_boot`** di Wings harus aktif (bawaan: aktif). Skrip instal berjalan sebagai root, lalu Wings mengubah pemilik file ke pengguna container sebelum server menyala.
- **Alamat SSH (admin):** isi domain node, misalnya `kc=kc.contoh.com,jkt=jkt.contoh.com`. Kuncinya adalah kode lokasi node di panel (`P_SERVER_LOCATION`). Kalau kosong, IP publik dicari otomatis.
- **Mirror distro (admin):** kosongkan untuk langsung memakai images.linuxcontainers.org.

## Perintah di dalam VPS

```
vps info | status | sandi | distro
vps pasang-ulang [distro]        vps cadangan [hapus|pulihkan NAMA]
vps pasang [--port N] APLIKASI...  vps hapus-aplikasi APLIKASI [data]
vps layanan tambah NAMA [--dir FOLDER] -- PERINTAH
vps layanan hapus NAMA | daftar | log NAMA [-f]
systemctl start|stop|restart|enable|disable|status NAMA
journalctl -u NAMA [-f]
```

**Jangan mengetik sandi di konsol panel.** Semua yang diketik di konsol tercatat di Activity panel. Ganti sandi lewat SSH dengan `passwd`, atau buat sandi acak dengan `vps sandi`.

## Cara kerja

- **Image:** Alpine kecil berisi PRoot, Dropbear (statis), `sftp-server` statis, tmux, dan alat `vpslite` (Go).
- **Instal:** skrip instal egg memakai image ini juga. Distro diunduh, checksum dicek, lalu dibongkar ke `rootfs/` di folder server. Paket awal dan aplikasi dipasang di fase ini, karena fase instal mendapat RAM minimal 1 GB.
- **SSH:**
  - Dropbear jalan di luar PRoot sebagai pengguna container.
  - Akun `root` untuk SSH ditulis oleh `vpslite pantau` dari `/etc/shadow` milik VPS. Jadi `passwd` di dalam VPS langsung berlaku untuk SSH.
  - Shell masuk (`vps-masuk`) membuka shell di dalam PRoot.
- **Konsol:** `vpslite konsol` menjalankan shell di tmux, lalu meneruskan keluarannya per baris, sesuai cara Wings membaca konsol. Kode tombol dari panel diubah menjadi tombol sungguhan.
- **Layanan:**
  - `vps-layanan` membaca unit systemd di dalam VPS dan menjalankan tiap layanan di PRoot-nya sendiri.
  - Proses milik layanan dikenali lewat `TracerPid`.
  - `systemctl` di dalam VPS mengirim permintaan lewat `/run/vpslite/minta`.
- **Folder server:**
  - `rootfs/` berisi sistem VPS.
  - `.vpslite/` berisi data egg: kunci host SSH, log, dan cadangan.

## Build dan uji

`.github/workflows/bangun.yml`:
1. Cek sintaks skrip.
2. Build image. Tes Go ikut jalan di dalam build.
3. Uji asap untuk 16 distro (`uji/asap.sh`). Uji ini meniru Wings: instal sebagai root, lalu server berjalan sebagai uid 988 dengan rootfs read-only dan capability yang dibuang seperti di Wings.
4. Push ke `ghcr.io/<owner>/vps-lite:latest`.

`cermin.yml` mengisi mirror distro di rilis `rootfs`.

## Lisensi

MIT. Proyek ini berawal dari [PterokuDesu/egg-vps](https://github.com/PterokuDesu/egg-vps) (MIT). Lihat `LICENSE` dan `NOTICE`, termasuk lisensi PRoot (GPL-2.0), Dropbear, dan OpenSSH yang ikut di dalam image.

---

### English

VPS Lite is a Pterodactyl/Pelican egg that gives a full Linux system with root access (PRoot). It needs no changes to Wings or the node. It provides:

- SSH, SFTP, scp and VS Code Remote on the server's main port
- a persistent terminal in the panel console, with text key tokens (`!up`, `^C`, `!help`)
- auto-starting services through a VPS Lite `systemctl`/`journalctl` that reads the real systemd unit files
- RAM/CPU numbers that match the plan
- one-step apps
- safe reinstalls, with the old system kept as a backup
- English text (`BAHASA=en`)

It cannot run real systemd, Docker, kernel VPNs, iptables, mount/swap or kernel modules, and it has no own IP.
