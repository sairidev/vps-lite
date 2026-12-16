#!/usr/bin/env bash
# Uji asap VPS Lite, meniru Wings v1.13.x:
#   instal  : image sendiri sebagai root, folder server di /mnt/server, cap installer dibuang
#   jalan   : uid 988, rootfs read-only, /tmp tmpfs 100 MB, cap Wings dibuang, TTY + stdin
# Pakai: uji/asap.sh IMAGE DISTRO [lengkap]
set -euo pipefail
IMG=${1:?image}
DISTRO=${2:?distro}
LENGKAP=${3:-}
AKAR=$(cd "$(dirname "$0")/.." && pwd)
KERJA=$(mktemp -d)
DIR="$KERJA/server"
mkdir -p "$DIR" "$KERJA/instal"
NAMA="vpslite-uji-$$"
PORT=22222
UIDW=988

akhir() {
  local rc=$?
  if [ "$rc" != 0 ]; then
    echo "--- konsol (60 baris terakhir) ---"; docker logs "$NAMA" 2>&1 | sed 's/\x1b\[[0-9;?]*[A-Za-z]//g' | tail -n 60 || true
    echo "--- pengelola layanan ---"; sudo tail -n 40 "$DIR/.vpslite/log/layanan.log" 2>/dev/null || true
    echo "--- ssh ---"; sudo tail -n 20 "$DIR/.vpslite/log/ssh.log" 2>/dev/null || true
    for f in "$DIR"/rootfs/var/log/vpslite/*.log; do [ -f "$f" ] && { echo "--- $f ---"; sudo tail -n 20 "$f"; }; done 2>/dev/null || true
    echo "--- diagnosa tmux (sleep) ---"
    docker exec "$NAMA" sh -c 'cd /tmp && rm -f tmux-*.log; tmux -vv -S /tmp/d1.sock -f /opt/vpslite/tmux.conf new-session -d -s d -x 80 -y 24 -- sleep 20; echo rc=$?; tmux -S /tmp/d1.sock has-session -t d; echo ada=$?; for f in tmux-*.log; do echo "## $f"; tail -n 25 "$f"; done' 2>&1 || true
    echo "--- diagnosa tmux (vps-masuk) ---"
    docker exec "$NAMA" sh -c 'cd /tmp && TERM=xterm-256color tmux -S /tmp/d2.sock -f /opt/vpslite/tmux.conf new-session -d -s d -x 100 -y 30 "/usr/local/bin/vps-masuk; echo KELUAR=\$?; sleep 30"; echo rc=$?; sleep 3; tmux -S /tmp/d2.sock capture-pane -p -t d | grep -v "^$" | tail -n 20' 2>&1 || true
    echo "--- diagnosa vps-masuk tanpa tmux ---"
    docker exec "$NAMA" sh -c 'echo "echo DALAM=\$(id -u)" | timeout 20 /usr/local/bin/vps-masuk; echo rc=$?' 2>&1 | tail -n 10 || true
  fi
  docker rm -f "$NAMA" >/dev/null 2>&1 || true
  sudo rm -rf "$KERJA" || true
}
trap akhir EXIT
gagal() { echo "GAGAL: $*"; exit 1; }
peringatan() { echo "PERINGATAN: $*"; }
langkah() { echo; echo "== $* =="; }
polos() { sed 's/\x1b\[[0-9;?]*[A-Za-z]//g'; }
# tulis_panel BERKAS < isi: tulis seperti panel/Wings (berkas milik uid Wings). $KERJA 0700, jadi lewat root lalu chown.
tulis_panel() { sudo tee "$1" >/dev/null && sudo chown "$UIDW:$UIDW" "$1"; }

jq -r .scripts.installation.script "$AKAR/egg-vps-lite.json" > "$KERJA/instal/install.sh"

CAP_INSTAL=(--cap-drop setpcap --cap-drop mknod --cap-drop audit_write --cap-drop net_raw --cap-drop sys_chroot)
CAP_JALAN=(--cap-drop setpcap --cap-drop mknod --cap-drop audit_write --cap-drop net_raw --cap-drop dac_override
           --cap-drop fowner --cap-drop fsetid --cap-drop net_bind_service --cap-drop sys_chroot --cap-drop setfcap)

instal() {
  docker run --rm -t --memory 1g --tmpfs /tmp:rw,exec,nosuid,size=100M "${CAP_INSTAL[@]}" --security-opt no-new-privileges \
    -v "$DIR":/mnt/server -v "$KERJA/instal":/mnt/install:ro \
    -e DISTRO="$DISTRO" -e BAHASA=id -e PAKET_AWAL="${PAKET_AWAL_UJI:-minimal}" -e APLIKASI="${APLIKASI_UJI:-}" \
    -e CERMIN="${CERMIN_UJI:-}" -e CADANGAN_PASANG_ULANG=1 -e SERVER_MEMORY=1024 "$@" \
    "$IMG" bash /mnt/install/install.sh
  sudo chown -R "$UIDW:$UIDW" "$DIR"   # Wings: check_permissions_on_boot
}

jalan() {
  docker rm -f "$NAMA" >/dev/null 2>&1 || true
  docker run -d -i -t --name "$NAMA" --user "$UIDW:$UIDW" --read-only --tmpfs /tmp:rw,exec,nosuid,size=100M \
    "${CAP_JALAN[@]}" --security-opt no-new-privileges --pids-limit 512 --memory 1178m --cpus 1 --hostname uji-vps \
    -v "$DIR":/home/container -p "$PORT:2222" \
    -e STARTUP=vps-mulai -e SERVER_PORT=2222 -e SERVER_MEMORY=1024 -e SERVER_IP=0.0.0.0 -e P_SERVER_LOCATION=uji \
    -e ALAMAT_SSH="uji=vps.contoh.test,lain=x.test" -e BAHASA=id -e SANDI_SSH=1 -e IZIN_TEROWONGAN=0 -e UKURAN_KONSOL=100x30 -e NAMA_LAYANAN=UjiHost \
    "$@" "$IMG" >/dev/null
  tunggu_siap 1
}

# tunggu_siap N: tunggu sampai "VPS Lite online" muncul N kali.
tunggu_siap() {
  local i
  for i in $(seq 1 600); do
    [ "$(docker logs "$NAMA" 2>&1 | grep -c 'VPS Lite online')" -ge "$1" ] && { sleep 2; return 0; }
    [ "$(docker inspect -f '{{.State.Running}}' "$NAMA")" = true ] || gagal "container berhenti sebelum siap"
    sleep 1
  done
  gagal "tidak siap dalam 10 menit"
}

sandi_banner() { docker logs "$NAMA" 2>&1 | polos | grep -o 'Sandi root: [A-Za-z0-9]*' | tail -n 1 | cut -d' ' -f3; }
SSHO=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=20)
s() { sshpass -p "$PW" ssh "${SSHO[@]}" -p "$PORT" root@127.0.0.1 "$@"; }
konsol() { python3 "$AKAR/uji/konsol.py" "$NAMA" "$@"; }

case "$DISTRO" in
  debian-*|ubuntu-*|kali) ID=$(echo "$DISTRO" | cut -d- -f1); PKG='apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nano' ;;
  alpine-*) ID=alpine; PKG='apk add --no-cache nano' ;;
  almalinux-*) ID=almalinux; PKG='dnf install -y -q nano' ;;
  rocky-*) ID=rocky; PKG='dnf install -y -q nano' ;;
  fedora-*) ID=fedora; PKG='dnf install -y -q nano' ;;
  arch) ID=arch; PKG='timeout 600 pacman -Sy --noconfirm nano || { timeout 300 pacman-key --init && timeout 300 pacman-key --populate archlinux && timeout 600 pacman -Sy --noconfirm nano; }' ;;
  opensuse-tumbleweed) ID=opensuse-tumbleweed; PKG='zypper -n -q in nano' ;;
  *) gagal "distro tidak dikenal" ;;
esac

langkah "1. instal (skrip egg) lalu nyala"
instal
[ -s "$DIR/.vpslite/distro" ] || gagal "penanda distro tidak ada sesudah instal"
jalan
PW=$(sandi_banner)
[ -n "$PW" ] || gagal "sandi awal tidak tampil di konsol"
out=$(s '. /etc/os-release; id -u; echo $ID; echo $((6*7))')
echo "$out"
[ "$(sed -n 1p <<<"$out")" = 0 ] || gagal "bukan root"
[ "$(sed -n 2p <<<"$out")" = "$ID" ] || gagal "sistem bukan $ID"
[ "$(sed -n 3p <<<"$out")" = 42 ] || gagal "perintah tidak jalan"
grep -q 'ssh root@vps.contoh.test -p 2222' <<<"$(docker logs "$NAMA" 2>&1 | polos)" || gagal "alamat SSH dari peta lokasi tidak tampil"
# Layar nyala: layar dibersihkan dulu, lalu daftar langkah dan sapaan nyala pertama.
# Tanpa pipa ke grep -q: dengan pipefail, grep -q yang berhenti duluan membuat docker logs kena SIGPIPE.
mentah=$(docker logs "$NAMA" 2>&1)
grep -q $'\033\\[3J' <<<"$mentah" || gagal "layar tidak dibersihkan sebelum kartu"
nyala=$(polos <<<"$mentah")
if grep -q 'No such file' <<<"$nyala"; then gagal "galat berkas tampil di konsol saat nyala"; fi
for t in 'VPS sedang menyala' 'Server SSH aktif di port 2222' 'nyala ke-1' 'Selamat datang'; do
  grep -q "$t" <<<"$nyala" || gagal "layar nyala tanpa '$t'"
done

langkah "2. RAM dan CPU sesuai paket"
# Container diberi 1178 MB seperti Wings (paket 1024 MB + overhead 15%): yang tampil harus angka paket.
mem=$(s "awk '/^MemTotal:/{print \$2}' /proc/meminfo")
cpu=$(s "grep -c '^processor' /proc/cpuinfo")
np=$(s "nproc 2>/dev/null || echo -")
onl=$(s "cat /sys/devices/system/cpu/online 2>/dev/null || echo -")
echo "MemTotal=$mem kB, CPU=$cpu, nproc=$np, online=$onl"
[ "$mem" = 1048576 ] || gagal "MemTotal bukan 1024 MB (angka paket)"
[ "$cpu" = 1 ] || gagal "jumlah CPU bukan 1"
[ "$onl" = 0 ] || gagal "/sys/devices/system/cpu/online bukan 0"
[ "$np" = 1 ] || gagal "nproc bukan 1"
# runlevel = symlink ke systemctl di distro systemd; invoke-rc.d (apt) butuh jawaban "N 3".
rl=$(s 'if readlink -f /sbin/runlevel 2>/dev/null | grep -q systemctl; then runlevel; else echo "N 3"; fi')
echo "runlevel=$rl"
[ "$rl" = "N 3" ] || gagal "runlevel bukan 'N 3'"

langkah "3. pasang paket"
s "( $PKG ) > /root/paket.log 2>&1 && nano --version | head -n 1" || { s 'tail -n 30 /root/paket.log' || true; gagal "pasang paket gagal"; }

langkah "4. sandi salah ditolak, ganti sandi dari dalam VPS"
if sshpass -p salah-sekali ssh "${SSHO[@]}" -o NumberOfPasswordPrompts=1 -p "$PORT" root@127.0.0.1 true 2>/dev/null; then gagal "sandi salah diterima"; fi
baru=$(s 'vps sandi' | grep -o 'Sandi root baru: [A-Za-z0-9]*' | cut -d' ' -f4)
[ -n "$baru" ] || gagal "vps sandi tidak memberi sandi"
sleep 4; PW=$baru
s true || gagal "sandi dari vps sandi tidak berlaku"
if s 'command -v chpasswd' >/dev/null && [ "$ID" != alpine ]; then
  s "echo 'root:Sandi-Baru-789' | chpasswd"
  sleep 4; PW='Sandi-Baru-789'
  s true || gagal "sandi dari chpasswd tidak berlaku (yescrypt?)"
fi

langkah "5. layanan: tambah, nyala sendiri, hidup lagi bila mati"
s "vps layanan tambah detak --dir /root -- /bin/sh -c 'while :; do date +%s > /root/detak.t && mv -f /root/detak.t /root/detak; sleep 1; done'"
sleep 3
[ "$(s 'systemctl is-active detak')" = active ] || gagal "layanan detak tidak aktif"
a=$(s 'cat /root/detak'); sleep 3; b=$(s 'cat /root/detak')
[ "$b" -gt "$a" ] || gagal "layanan detak tidak jalan"
p1=$(s 'systemctl show -p MainPID --value detak')
[ -n "$p1" ] && [ "$p1" != 0 ] || gagal "MainPID kosong"
s "kill -9 $p1"
sleep 8
p2=$(s 'systemctl show -p MainPID --value detak')
[ "$(s 'systemctl is-active detak')" = active ] && [ "$p2" != "$p1" ] || gagal "layanan tidak hidup lagi sesudah dimatikan (pid $p1 -> $p2)"
s 'systemctl status detak' || true
s "printf '[Service]\nUser=nobody\nExecStart=/bin/sh -c \"id -u > /tmp/uid-nobody; exec sleep 1000\"\n' > /etc/systemd/system/sebagai-nobody.service && systemctl start sebagai-nobody" || true
sleep 3
u=$(s 'cat /tmp/uid-nobody 2>/dev/null' || true)
if [ "$u" = 65534 ]; then echo "User= berhasil (uid $u)"; else peringatan "User=nobody menghasilkan uid '${u:-kosong}'"; fi

langkah "6. konsol panel: shell tetap dan tombol"
konsol 'cd /etc' 'pwd > /root/konsol-pwd' '!ketik echo tombol-ok > /root/tombol' '!enter' '!info'
sleep 2
[ "$(s 'cat /root/konsol-pwd')" = /etc ] || gagal "shell konsol tidak tetap (cd hilang)"
[ "$(s 'cat /root/tombol')" = tombol-ok ] || gagal "token tombol tidak jalan"
[ "$(docker logs "$NAMA" 2>&1 | polos | grep -c 'ssh root@vps.contoh.test')" -ge 2 ] || gagal "!info tidak tampil"
konsol '!ukuran 120x40' 'stty size > /root/konsol-ukuran'
sleep 2
[ "$(s 'cat /root/konsol-ukuran')" = "40 120" ] || gagal "!ukuran tidak jalan ($(s 'cat /root/konsol-ukuran' 2>&1))"
docker exec "$NAMA" tmux -S /tmp/vpslite/tmux.sock has-session -t vps || gagal "tmux mati sesudah !ukuran"

langkah "6b. tampilan perintah vps"
hash_root() { s 'sed -n "s/^root:\([^:]*\):.*/\1/p" /etc/shadow'; }
s 'NO_COLOR=1 vps sandi --help' > "$KERJA/bantuan-sandi" || true
grep -q 'vps sandi' "$KERJA/bantuan-sandi" || { cat "$KERJA/bantuan-sandi"; gagal "vps sandi --help tidak menampilkan bantuan"; }
sebelum=$(hash_root)
for c in "sandi -h" "pasang-ulang --help" "cadangan bantuan" "layanan --help" "pasang --help" "aplikasi --help" "info --help" "distro --help"; do
  s "NO_COLOR=1 vps $c" >/dev/null || gagal "vps $c keluar dengan galat"
done
[ "$sebelum" = "$(hash_root)" ] || gagal "perintah --help mengubah sandi root"
s 'NO_COLOR=1 vps bantuan layanan' | grep -q 'vps layanan tambah' || gagal "vps bantuan layanan"
lebar=$(s 'NO_COLOR=1 vps bantuan; for c in info sandi distro pasang-ulang cadangan pasang aplikasi layanan; do NO_COLOR=1 vps bantuan $c; done' | LC_ALL=C.UTF-8 wc -L)
[ "$lebar" -le 80 ] || gagal "bantuan lebih dari 80 kolom ($lebar)"
out=$(s 'NO_COLOR=1 vps')
echo "$out"
grep -q 'RAM' <<<"$out" && grep -q 'layanan jalan' <<<"$out" || gagal "vps tidak menampilkan status"
if grep -q 'ssh root@' <<<"$out"; then gagal "vps masih menampilkan baris SSH"; fi
grep -q 'vps aplikasi' <<<"$out" || gagal "petunjuk vps aplikasi tidak ada"
t0=$(date +%s); s 'vps >/dev/null'; [ $(( $(date +%s) - t0 )) -le 4 ] || gagal "vps lebih dari 4 detik"
s 'NO_COLOR=1 vps layanan' | grep -qE 'Belum ada layanan|●' || gagal "vps layanan tidak menampilkan daftar"
s 'NO_COLOR=1 vps aplikasi' | grep -q 'vps pasang' || gagal "vps aplikasi tidak menampilkan cara pasang"
s 'test -s /run/vpslite/disk-mb' || gagal "disk-mb tidak ditulis pantau"
[ "$(s 'NO_COLOR=1 vps' | LC_ALL=C.UTF-8 wc -L)" -le 80 ] || gagal "tampilan vps lebih dari 80 kolom"
# Kartu vps info: merek dari NAMA_LAYANAN, data paket dari panel.env (ditulis panel sebagai uid Wings).
printf 'PORT_TAMBAHAN=2301,2302\nDISK_MB=5120\nPAKET=$(touch /tmp/kena)\nLOKASI_NAMA=Uji Kota\n' | tulis_panel "$DIR/.vpslite/run/panel.env"
out=$(s 'NO_COLOR=1 vps info')
echo "$out"
grep -q 'UjiHost' <<<"$out" || gagal "merek tidak tampil"
grep -q '2301' <<<"$out" || gagal "port tambahan dari panel.env tidak tampil"
grep -q 'Uji Kota' <<<"$out" || gagal "lokasi dari panel.env"
grep -q 'ssh root@vps.contoh.test -p 2222' <<<"$out" || gagal "vps info tanpa baris SSH"
if s 'test -e /tmp/kena' || docker exec "$NAMA" test -e /tmp/kena; then gagal "panel.env dieksekusi"; fi
if grep -q 'SHA256' <<<"$out"; then gagal "sidik jari harus hanya di --lengkap"; fi
s 'NO_COLOR=1 vps info --lengkap' | grep -q 'SHA256' || gagal "--lengkap tanpa sidik jari"
[ "$(LC_ALL=C.UTF-8 wc -L <<<"$out")" -le 80 ] || gagal "vps info lebih dari 80 kolom"
grep -q 'UjiHost' <<<"$(docker logs "$NAMA" 2>&1 | polos)" || gagal "banner tidak memakai kartu"

langkah "7. SFTP"
echo halo-sftp > "$KERJA/kirim.txt"
printf 'put %s /root/sftp.txt\nls /root\n' "$KERJA/kirim.txt" > "$KERJA/sftp.batch"
# sftp -b memaksa BatchMode=yes (tanpa sandi); sshpass butuh BatchMode=no.
if ! sshpass -p "$PW" sftp "${SSHO[@]}" -o BatchMode=no -P "$PORT" -b "$KERJA/sftp.batch" root@127.0.0.1 >/dev/null; then
  echo "--- diagnosa sftp ---"
  sshpass -p "$PW" sftp -vv "${SSHO[@]}" -o BatchMode=no -P "$PORT" -b "$KERJA/sftp.batch" root@127.0.0.1 2>&1 | grep -iE 'subsystem|exit|sftp|channel .*(close|open|request)|debug1: Sending' | tail -n 25 || true
  s 'ls -l /usr/lib/openssh/ /usr/libexec/openssh/ /usr/local/lib/vpslite/ 2>&1 | grep -i sftp; f=/usr/local/lib/vpslite/sftp-serve; "${f}r" -e -l DEBUG3 </dev/null; echo rc=$?' 2>&1 || true
  docker exec "$NAMA" sh -c 'timeout 10 /usr/local/bin/vps-masuk -c /usr/libexec/sftp-server </dev/null >/tmp/o 2>&1; echo rc=$?; head -c 400 /tmp/o' || true
  docker exec "$NAMA" sh -c 'env -i PATH=/usr/bin:/bin HOME=/home/container/rootfs/root timeout 10 /usr/local/bin/vps-masuk -c /usr/libexec/sftp-server </dev/null >/tmp/o 2>&1; echo rc_envbersih=$?; head -c 400 /tmp/o' || true
  gagal "sftp gagal"
fi
[ "$(s 'cat /root/sftp.txt')" = halo-sftp ] || gagal "berkas sftp tidak sampai"

langkah "8. tunnel SSH mati secara bawaan"
s 'echo tetap > /root/penanda'
ssh-keygen -q -t ed25519 -N '' -f "$KERJA/kunci" <<<y >/dev/null
sshpass -p "$PW" ssh "${SSHO[@]}" -p "$PORT" -f -N -o ExitOnForwardFailure=yes -L 28080:127.0.0.1:2222 root@127.0.0.1 || true
sleep 1
banner=$(timeout 8 bash -c 'exec 3<>/dev/tcp/127.0.0.1/28080; head -c 4 <&3' 2>/dev/null || true)
pkill -f '28080:127.0.0.1:2222' || true
[ "$banner" != SSH- ] || gagal "tunnel seharusnya ditolak"

langkah "9. Stop dari panel (SIGINT) lalu Start: data dan layanan bertahan"
docker kill --signal=SIGINT "$NAMA" >/dev/null
for _ in $(seq 1 60); do [ "$(docker inspect -f '{{.State.Running}}' "$NAMA")" = false ] && break; sleep 1; done
[ "$(docker inspect -f '{{.State.Running}}' "$NAMA")" = false ] || gagal "tidak berhenti 60 detik sesudah SIGINT"
[ "$(docker inspect -f '{{.State.ExitCode}}' "$NAMA")" = 0 ] || gagal "kode keluar bukan 0"
docker start "$NAMA" >/dev/null
tunggu_siap 2
[ "$(s 'cat /root/penanda')" = tetap ] || gagal "data hilang sesudah restart"
grep -q 'nyala ke-2' <<<"$(docker logs "$NAMA" 2>&1 | polos)" || gagal "layar nyala restart tanpa 'nyala ke-2'"
sleep 3
[ "$(s 'systemctl is-active detak')" = active ] || gagal "layanan enable tidak nyala sendiri sesudah restart"

langkah "10. sandi dan kunci dari variabel panel"
jalan -e ROOT_PASSWORD='Sandi-Panel-456' -e SSH_PUBLIC_KEY="$(cat "$KERJA/kunci.pub")"
PW='Sandi-Panel-456'
s true || gagal "ROOT_PASSWORD tidak berlaku"
[ "$(ssh "${SSHO[@]}" -p "$PORT" -i "$KERJA/kunci" -o PasswordAuthentication=no root@127.0.0.1 'echo kunci-ok')" = kunci-ok ] || gagal "masuk dengan kunci gagal"

langkah "10b. protokol panel: sandi-hash"
# Panel menulis <id>.minta.tmp lalu rename ke <id>.minta; jawaban <id>.jawab (baris 1 = kode).
M="$DIR/.vpslite/run/minta"
minta_panel() {
  local id="uji$RANDOM"
  printf '%s\n' "$1" | tulis_panel "$M/$id.minta.tmp" && sudo mv "$M/$id.minta.tmp" "$M/$id.minta"
  for _ in $(seq 1 60); do
    if sudo test -f "$M/$id.jawab"; then sudo cat "$M/$id.jawab"; sudo rm -f "$M/$id.jawab"; return 0; fi
    sleep 0.5
  done
  return 1
}
H=$(openssl passwd -6 'Sandi-Panel-123')
minta_panel "sandi-hash $H" | head -n 1 | grep -qx 0 || gagal "sandi-hash ditolak"
sleep 4; PW='Sandi-Panel-123'
s true || gagal "sandi dari panel tidak berlaku"
sudo test -s "$DIR/.vpslite/run/sandi-dari-panel" || gagal "tanda sandi-dari-panel tidak ditulis"
minta_panel 'sandi-hash bukan:hash' | head -n 1 | grep -qx 1 || gagal "hash rusak diterima"
minta_panel 'sandi-hash $6$a$b:0:0' | head -n 1 | grep -qx 1 || gagal "hash dengan titik dua diterima"
s true || gagal "hash rusak mengubah sandi"
# Kembalikan sandi variabel panel (langkah 12 memasang ulang dengan ROOT_PASSWORD).
minta_panel "sandi-hash $(openssl passwd -6 'Sandi-Panel-456')" | head -n 1 | grep -qx 0 || gagal "sandi-hash kedua ditolak"
sleep 4; PW='Sandi-Panel-456'
s true || gagal "sandi kedua dari panel tidak berlaku"

langkah "10c. AKSES_DI_KONSOL=0: akses SSH dan sandi hanya untuk panel"
docker rm -f "$NAMA" >/dev/null
sudo sed -i 's/^root:[^:]*:/root:!:/' "$DIR/rootfs/etc/shadow" && sudo chown "$UIDW:$UIDW" "$DIR/rootfs/etc/shadow"
jalan -e AKSES_DI_KONSOL=0
log=$(docker logs "$NAMA" 2>&1 | polos)
if grep -qE 'ssh root@|user root|Sandi root:' <<<"$log"; then gagal "akses SSH atau sandi tampil di konsol"; fi
grep -q 'Sandi root dibuat' <<<"$log" || gagal "konsol tanpa petunjuk sandi di menu VPS"
grep -q 'Server SSH aktif' <<<"$log" && ! grep -q 'SSH aktif di port' <<<"$log" || gagal "layar nyala masih menampilkan port SSH"
SA="$DIR/.vpslite/run/sandi-awal"
[ "$(sudo stat -c %a "$SA")" = 600 ] || gagal "sandi-awal tidak ada atau bukan 0600"
PW=$(sudo sed -n 1p "$SA")
[ "$(sudo sed -n 2p "$SA")" = "$(sudo cat "$DIR/.vpslite/run/sandi-dari-panel")" ] || gagal "tanda sandi-awal beda dengan sandi-dari-panel"
[ "$(sudo sed -n 2p "$SA")" = "$(sudo awk -F: '$1=="root"{printf "%s", $2}' "$DIR/rootfs/etc/shadow" | sha256sum | cut -d' ' -f1)" ] || gagal "tanda bukan sha256 hash root"
sleep 4
s true || gagal "sandi dari sandi-awal tidak berlaku"
sudo test -s "$DIR/.vpslite/run/sandi-dari-panel" || gagal "pantau menghapus tanda sandi panel"
out=$(s 'NO_COLOR=1 vps info')
echo "$out"
if grep -qE 'ssh root@|user root' <<<"$out"; then gagal "vps info masih menampilkan akses SSH"; fi
grep -q 'menu VPS' <<<"$out" || gagal "vps info tanpa petunjuk menu VPS"
sebelum=$(hash_root)
s 'NO_COLOR=1 vps sandi' | grep -q 'menu VPS' || gagal "vps sandi tanpa petunjuk menu VPS"
[ "$sebelum" = "$(hash_root)" ] || gagal "vps sandi mengubah sandi saat akses disembunyikan"
konsol '!info'
sleep 2
log=$(docker logs "$NAMA" 2>&1 | polos)
if grep -q 'ssh root@' <<<"$log"; then gagal "!info menampilkan akses SSH"; fi
# Kembali seperti langkah 10 (langkah 12 memakai ROOT_PASSWORD).
minta_panel "sandi-hash $(openssl passwd -6 'Sandi-Panel-456')" | head -n 1 | grep -qx 0 || gagal "sandi-hash pemulihan ditolak"
jalan -e ROOT_PASSWORD='Sandi-Panel-456' -e SSH_PUBLIC_KEY="$(cat "$KERJA/kunci.pub")"
PW='Sandi-Panel-456'
s true || gagal "sandi tidak pulih sesudah 10c"

if [ "$DISTRO" = debian-13 ]; then
  langkah "11. nginx lewat apt: systemctl dari skrip paket"
  s 'DEBIAN_FRONTEND=noninteractive apt-get install -y -qq nginx curl > /root/nginx.log 2>&1' || { s 'tail -n 30 /root/nginx.log'; gagal "pasang nginx gagal"; }
  sleep 3
  s 'systemctl is-active nginx' || s 'systemctl start nginx' || true
  sleep 2
  [ "$(s 'systemctl is-active nginx')" = active ] || { s 'systemctl status nginx' || true; gagal "nginx tidak aktif"; }
  s 'curl -fsS -o /dev/null -w "%{http_code}\n" http://127.0.0.1/' | grep -q 200 || gagal "nginx tidak menjawab"
  s 'systemctl stop nginx'; sleep 1
  [ "$(s 'systemctl is-active nginx' || true)" = inactive ] || gagal "nginx tidak berhenti"

  langkah "11b. protokol panel: aplikasi-pasang dengan port"
  minta_panel 'aplikasi-pasang nginx 2301' | head -n 1 | grep -qx 0 || gagal "aplikasi-pasang ditolak"
  minta_panel 'aplikasi-pasang redis' | head -n 1 | grep -qx 2 || gagal "pasang kedua bersamaan tidak ditolak"
  J="$DIR/rootfs/var/lib/vpslite/aplikasi/nginx.json"
  for _ in $(seq 1 120); do sudo grep -qs '"status":"terpasang"' "$J" && break; sleep 2; done
  sudo cat "$J" || true
  sudo grep -q '"status":"terpasang"' "$J" || { sudo tail -n 30 "$DIR/.vpslite/log/aplikasi-nginx.log" || true; gagal "aplikasi nginx tidak terpasang"; }
  sudo grep -q '"port":"2301"' "$J" || gagal "status aplikasi nginx tanpa port"
  [ "$(sudo stat -c %a "$J")" = 600 ] || gagal "status aplikasi bukan 0600"
  for _ in $(seq 1 20); do sudo test -e "$DIR/.vpslite/run/aplikasi.kunci" || break; sleep 0.5; done
  if sudo test -e "$DIR/.vpslite/run/aplikasi.kunci"; then gagal "kunci aplikasi tidak dilepas"; fi
  s 'curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:2301/' | grep -qx 200 || gagal "nginx tidak di port 2301"
  s 'NO_COLOR=1 vps aplikasi' | grep -q 'Terpasang:.*nginx' || gagal "vps aplikasi tidak menampilkan nginx terpasang"
  minta_panel 'aplikasi-hapus nginx' | head -n 1 | grep -qx 0 || gagal "aplikasi-hapus ditolak"
  for _ in $(seq 1 30); do sudo test -e "$J" || break; sleep 2; done
  sudo test -e "$J" && gagal "status aplikasi tidak dihapus"
  [ "$(s 'systemctl is-active nginx' || true)" != active ] || gagal "nginx masih jalan sesudah aplikasi-hapus"

  langkah "11c. aplikasi baru dari panel: File Browser dengan akun"
  minta_panel 'aplikasi-pasang docker' | head -n 1 | grep -qx 1 || gagal "aplikasi tak dikenal diterima"
  minta_panel 'aplikasi-pasang filebrowser 2302' | head -n 1 | grep -qx 0 || gagal "aplikasi-pasang filebrowser ditolak"
  J="$DIR/rootfs/var/lib/vpslite/aplikasi/filebrowser.json"
  for _ in $(seq 1 150); do sudo grep -qsE '"status":"(terpasang|gagal)"' "$J" && break; sleep 2; done
  sudo grep -q '"status":"terpasang"' "$J" || { sudo cat "$J" || true; sudo tail -n 30 "$DIR/.vpslite/log/aplikasi-filebrowser.log" || true; gagal "filebrowser tidak terpasang"; }
  sudo grep -q '"user":"admin"' "$J" && ! sudo grep -q '"sandi":""' "$J" || gagal "akun filebrowser tidak dicatat"
  s 'curl -s -o /dev/null -w "%{http_code}" http://127.0.0.1:2302/' | grep -qx 200 || gagal "filebrowser tidak di port 2302"
  for _ in $(seq 1 20); do sudo test -e "$DIR/.vpslite/run/aplikasi.kunci" || break; sleep 0.5; done
  minta_panel 'aplikasi-hapus filebrowser data' | head -n 1 | grep -qx 0 || gagal "aplikasi-hapus filebrowser ditolak"
  for _ in $(seq 1 30); do sudo test -e "$J" || break; sleep 2; done
  sudo test -e "$J" && gagal "status filebrowser tidak dihapus"
  s 'test ! -e /var/lib/filebrowser && test ! -e /usr/local/bin/filebrowser' || gagal "data filebrowser tidak dihapus"
fi

if [ "$LENGKAP" = lengkap ]; then
  langkah "12. pasang ulang dari dalam VPS (sistem lama dicadangkan)"
  s "printf 'YA\n' | vps pasang-ulang alpine-3.22" || true
  tunggu_siap 2
  for _ in $(seq 1 60); do s true 2>/dev/null && break; sleep 3; done
  [ "$(s '. /etc/os-release; echo $ID')" = alpine ] || gagal "pasang ulang tidak menghasilkan Alpine"
  daftar=$(s 'vps cadangan')
  echo "$daftar"
  nama=$(echo "$daftar" | awk '/^rootfs-/{print $1; exit}')
  [ -n "$nama" ] || gagal "cadangan tidak ada"
  s "vps cadangan hapus $nama" | grep -q dihapus || gagal "hapus cadangan gagal"
fi

echo
echo "SEMUA UJI LULUS"
