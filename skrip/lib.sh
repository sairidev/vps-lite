# Fungsi bersama VPS Lite. Di-source oleh vps-mulai, vps-pasang, vps-layanan dan vps-masuk.
# shellcheck shell=bash

VPS_HOME="${VPS_HOME:-/home/container}"
ROOTFS="$VPS_HOME/rootfs"
DATA="$VPS_HOME/.vpslite"
OPT=/opt/vpslite
TMPV=/tmp/vpslite
if [ -z "${BAHASA:-}" ] && [ -s "$DATA/run/bahasa" ]; then BAHASA=$(cat "$DATA/run/bahasa"); fi
case "${BAHASA:-id}" in en|EN|english|English) BAHASA=en ;; *) BAHASA=id ;; esac

. "$OPT/distro.sh"

# pilih "teks indonesia" "english text"
pilih() { if [ "$BAHASA" = en ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }
info() { printf '\033[36m[vps-lite]\033[0m %s\n' "$(pilih "$1" "$2")"; }
galat() { printf '\033[31m[vps-lite]\033[0m %s\n' "$(pilih "$1" "$2")"; }
nyala() { case "${1:-0}" in 1|true|ya|yes|on) return 0 ;; *) return 1 ;; esac; }

rootfs_ok() { [ -e "$ROOTFS/bin/sh" ] || [ -L "$ROOTFS/bin/sh" ]; }

# Shell root dari /etc/passwd milik VPS.
shell_root() {
  local s
  s=$(awk -F: '$1=="root"{print $7; exit}' "$ROOTFS/etc/passwd" 2>/dev/null)
  case "$s" in ''|*nologin*|*false) s=/bin/sh ;; esac
  if [ ! -e "$ROOTFS$s" ] && [ ! -L "$ROOTFS$s" ]; then
    if [ -e "$ROOTFS/bin/bash" ]; then s=/bin/bash; else s=/bin/sh; fi
  fi
  printf '%s\n' "$s"
}

cari_sftp() {
  local p
  # Utama: sftp-server bawaan image (terikat di /usr/local/lib/vpslite). sftp-server distro gagal di PRoot
  # ("unable to make the process undumpable"), jadi hanya dipakai bila yang bawaan tidak ada.
  if [ -x "$OPT/dalam/sftp-server" ]; then printf '%s\n' /usr/local/lib/vpslite/sftp-server; return 0; fi
  for p in /usr/lib/openssh/sftp-server /usr/lib/ssh/sftp-server /usr/libexec/openssh/sftp-server /usr/libexec/sftp-server /usr/lib/sftp-server; do
    if [ -x "$ROOTFS$p" ]; then printf '%s\n' "$p"; return 0; fi
  done
  return 1
}

# ikat_ganti NAMA: perintah tiruan dari $OPT/dalam/NAMA menimpa perintah asli di dalam VPS.
ikat_ganti() {
  local nama=$1 d p
  PA+=(-b "$OPT/dalam/$nama:/usr/local/bin/$nama")
  for d in /usr/bin /usr/sbin /bin /sbin; do
    [ -L "$ROOTFS$d" ] && continue
    p="$ROOTFS$d/$nama"
    # PRoot mengikat sasaran symlink, bukan symlink-nya. Symlink ke program lain (mis. busybox,
    # yang juga /bin/sh) TIDAK boleh diikat: busybox tertimpa -> "Symbolic link loop".
    if [ -L "$p" ]; then
      case "$(readlink "$p")" in "$nama"|*/"$nama") PA+=(-b "$OPT/dalam/$nama:$d/$nama") ;; esac
    elif [ -e "$p" ]; then
      PA+=(-b "$OPT/dalam/$nama:$d/$nama")
    fi
  done
}

# Susun argumen PRoot ke array PA. Tambahan dari array PROOT_EXTRA.
proot_args() {
  PA=(-0 -r "$ROOTFS" -w /root -b /dev -b /proc -b /sys)
  [ -d "$DATA/tmp" ] && PA+=(-b "$DATA/tmp:/tmp")
  [ -d "$DATA/run" ] && PA+=(-b "$DATA/run:/run/vpslite")
  PA+=(-b "$OPT/dalam:/usr/local/lib/vpslite" -b "$OPT/dalam/vps:/usr/local/bin/vps")
  ikat_ganti systemctl
  ikat_ganti service
  ikat_ganti journalctl
  # nproc busybox mengabaikan OMP_NUM_THREADS; nproc coreutils tidak perlu diganti.
  case "$(readlink "$ROOTFS/usr/bin/nproc" 2>/dev/null)" in *busybox*) ikat_ganti nproc ;; esac
  local f
  for f in meminfo stat cpuinfo; do
    [ -s "$DATA/proc/$f" ] && PA+=(-b "$DATA/proc/$f:/proc/$f")
  done
  [ -s "$DATA/proc/cpu-online" ] && [ -e /sys/devices/system/cpu/online ] &&
    PA+=(-b "$DATA/proc/cpu-online:/sys/devices/system/cpu/online")
  if [ -n "${PROOT_EXTRA+x}" ]; then PA+=("${PROOT_EXTRA[@]}"); fi
}

# Lingkungan bersih untuk proses di dalam VPS.
proot_env() {
  EV=(HOME=/root USER=root LOGNAME=root LANG="${LANG:-C.UTF-8}" TERM="${TERM:-xterm-256color}"
      PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin
      TZ="${TZ:-UTC}" PROOT_TMP_DIR="$TMPV/proot" VPSLITE=1 VPSLITE_BAHASA="$BAHASA")
  # nproc (coreutils) dan program OpenMP membaca OMP_NUM_THREADS. Tanpa ini nproc memakai
  # afinitas CPU host (semua inti node), bukan jumlah CPU paket.
  local v n
  n=$(grep -c '^processor' "$DATA/proc/cpuinfo" 2>/dev/null) || n=0
  [ "$n" -gt 0 ] && EV+=(OMP_NUM_THREADS="$n")
  for v in SSH_CLIENT SSH_CONNECTION SSH_TTY SSH_ORIGINAL_COMMAND LC_ALL COLORTERM DEBIAN_FRONTEND; do
    [ -n "${!v:-}" ] && EV+=("$v=${!v}")
  done
}

# Jalankan perintah di dalam VPS (menggantikan proses ini).
jalan_proot() {
  mkdir -p "$TMPV/proot"
  proot_args; proot_env
  exec env -i "${EV[@]}" proot -v -1 "${PA[@]}" "$@"
}

# Jalankan perintah di dalam VPS sebagai anak proses.
proot_sekali() {
  mkdir -p "$TMPV/proot"
  proot_args; proot_env
  env -i "${EV[@]}" proot -v -1 "${PA[@]}" "$@"
}

arsitektur() {
  case "$(uname -m)" in
    x86_64) echo amd64 ;;
    aarch64|arm64) echo arm64 ;;
    *) uname -m ;;
  esac
}

# Pengelola paket di dalam VPS: apt apk dnf pacman zypper (kosong bila tak dikenal).
pengelola_paket() {
  if   [ -x "$ROOTFS/usr/bin/apt-get" ]; then echo apt
  elif [ -x "$ROOTFS/sbin/apk" ] || [ -x "$ROOTFS/usr/sbin/apk" ]; then echo apk
  elif [ -x "$ROOTFS/usr/bin/dnf" ] || [ -x "$ROOTFS/usr/bin/dnf5" ]; then echo dnf
  elif [ -x "$ROOTFS/usr/bin/pacman" ]; then echo pacman
  elif [ -x "$ROOTFS/usr/bin/zypper" ]; then echo zypper
  fi
}

sandi_acak() { tr -dc 'A-HJ-NP-Za-km-z2-9' < /dev/urandom 2>/dev/null | head -c 14; }
hash_sandi() { printf '%s' "$1" | openssl passwd -6 -stdin; }

# atur_hash_root HASH: tulis hash sandi root ke /etc/shadow milik VPS.
atur_hash_root() {
  local h=$1 sh="$ROOTFS/etc/shadow" tmp
  [ -f "$sh" ] || : > "$sh"
  chmod u+rw "$sh" 2>/dev/null
  tmp="$sh.vpslite"
  if grep -q '^root:' "$sh"; then
    awk -F: -v OFS=: -v h="$h" '$1=="root"{$2=h} {print}' "$sh" > "$tmp"
  else
    { cat "$sh"; printf 'root:%s:19000:0:99999:7:::\n' "$h"; } > "$tmp"
  fi
  chmod --reference="$sh" "$tmp" 2>/dev/null || chmod 640 "$tmp"
  mv -f "$tmp" "$sh"
}

# Hash sandi root di VPS masih kosong/terkunci?
root_terkunci() {
  local h
  h=$(awk -F: '$1=="root"{print $2; exit}' "$ROOTFS/etc/shadow" 2>/dev/null)
  case "$h" in ''|'*'|'!'*|'x') return 0 ;; esac
  return 1
}

# Pastikan pemilik bisa membaca/menulis semua berkas sistem (tanpa dac_override).
perbaiki_izin() {
  find "$ROOTFS" -xdev \( -type d ! -perm -u=rwx -exec chmod u+rwx {} + \) -o \
       \( -type f ! -perm -u=rw -exec chmod u+rw {} + \) 2>/dev/null
  return 0
}

# Penyesuaian sistem VPS supaya jalan baik di dalam PRoot. Aman diulang setiap kali menyala.
siapkan_rootfs() {
  perbaiki_izin
  mkdir -p "$ROOTFS/tmp" "$ROOTFS/root/.ssh" "$ROOTFS/run/systemd/system" "$ROOTFS/run/lock" \
           "$ROOTFS/var/log/vpslite" "$ROOTFS/etc/systemd/system/multi-user.target.wants" "$ROOTFS/usr/local/bin"
  chmod 1777 "$ROOTFS/tmp" 2>/dev/null
  chmod 700 "$ROOTFS/root/.ssh" 2>/dev/null
  chmod go-w "$ROOTFS/root" 2>/dev/null
  rm -f "$ROOTFS"/run/*.pid "$ROOTFS"/run/*/*.pid 2>/dev/null

  rm -f "$ROOTFS/etc/resolv.conf"
  if [ -s /etc/resolv.conf ]; then cp /etc/resolv.conf "$ROOTFS/etc/resolv.conf"
  else printf 'nameserver 1.1.1.1\nnameserver 8.8.8.8\n' > "$ROOTFS/etc/resolv.conf"; fi
  local hn; hn=$(cat /proc/sys/kernel/hostname 2>/dev/null || echo vps-lite)
  printf '%s\n' "$hn" > "$ROOTFS/etc/hostname" 2>/dev/null
  if ! grep -qs "[[:space:]]$hn\$" "$ROOTFS/etc/hosts"; then
    { grep -qs localhost "$ROOTFS/etc/hosts" || printf '127.0.0.1 localhost\n::1 localhost\n'
      printf '127.0.1.1 %s\n' "$hn"; } >> "$ROOTFS/etc/hosts"
  fi

  # apt: sandbox _apt tidak bisa di PRoot.
  [ -d "$ROOTFS/etc/apt/apt.conf.d" ] && echo 'APT::Sandbox::User "root";' > "$ROOTFS/etc/apt/apt.conf.d/99-vpslite"
  # pacman: sandbox dan cek ruang disk tidak bisa di PRoot.
  if [ -f "$ROOTFS/etc/pacman.conf" ] && ! grep -q '^DisableSandbox' "$ROOTFS/etc/pacman.conf"; then
    sed -i 's/^\[options\]/[options]\nDisableSandbox/; s/^CheckSpace/#CheckSpace/' "$ROOTFS/etc/pacman.conf"
  fi
  # Sandi baru memakai SHA-512 (yescrypt tidak dipahami server SSH).
  local f
  for f in "$ROOTFS"/etc/pam.d/*; do
    [ -f "$f" ] && grep -q 'yescrypt' "$f" && sed -i 's/\byescrypt\b/sha512/g' "$f"
  done
  [ -f "$ROOTFS/etc/login.defs" ] && sed -i 's/^\(ENCRYPT_METHOD[[:space:]]\+\)YESCRYPT/\1SHA512/' "$ROOTFS/etc/login.defs"
  return 0
}
