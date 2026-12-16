# Fungsi bersama perintah di dalam VPS (systemctl, service, journalctl, vps). POSIX sh.
# VPSLITE_RUN: vps-mulai memakai berkas ini dari luar PRoot (folder run asli).
VR=${VPSLITE_RUN:-/run/vpslite}
LOGV=/var/log/vpslite
DIR_UNIT="/etc/systemd/system /run/systemd/system /usr/local/lib/systemd/system /lib/systemd/system /usr/lib/systemd/system"
case "${VPSLITE_BAHASA:-id}" in en) BAHASA=en ;; *) BAHASA=id ;; esac

pilih() { if [ "$BAHASA" = en ]; then printf '%s\n' "$2"; else printf '%s\n' "$1"; fi; }
galat() { pilih "$1" "$2" >&2; }

# Warna: mati bila NO_COLOR, atau keluaran bukan terminal (kecuali VPSLITE_WARNA=1).
if [ -z "${NO_COLOR:-}" ] && { [ -t 1 ] || [ "${VPSLITE_WARNA:-}" = 1 ]; }; then
  W_C=$(printf '\033[36m'); W_Y=$(printf '\033[1;33m'); W_G=$(printf '\033[32m'); W_D=$(printf '\033[2;37m')
  W_R=$(printf '\033[1;31m'); W_B=$(printf '\033[1;37m'); W_N=$(printf '\033[0m')
else
  W_C=""; W_Y=""; W_G=""; W_D=""; W_R=""; W_B=""; W_N=""
fi

# Kotak bergaya banner, lebar 50 kolom. Judul ASCII saja (dash menghitung panjang per byte).
garis() { _g=""; _i=0; while [ "$_i" -lt "$1" ]; do _g="$_g─"; _i=$((_i + 1)); done; printf '%s' "$_g"; }
kotak_atas() { printf '%s╭─ %s %s╮%s\n' "$W_C" "$1" "$(garis $((45 - ${#1})))" "$W_N"; }
kotak_baris() { printf '%s│%s %s\n' "$W_C" "$W_N" "$1"; }
kotak_bawah() { printf '%s╰%s╯%s\n' "$W_C" "$(garis 48)" "$W_N"; }
kelompok() { printf '%s%s%s\n' "$W_Y" "$1" "$W_N"; }
baris_cmd() { printf '  %-22s %s%s%s\n' "$1" "$W_D" "$2" "$W_N"; }
abu() { printf '%s%s%s\n' "$W_D" "$1" "$W_N"; }

# batang PAKAI TOTAL LEBAR -> ██░░ (hijau terisi, abu sisa)
batang() {
  _l=${3:-18}; _isi=0
  [ "${2:-0}" -gt 0 ] 2>/dev/null && _isi=$(( ${1:-0} * _l / $2 ))
  [ "$_isi" -gt "$_l" ] && _isi=$_l
  [ "$_isi" -lt 1 ] && [ "${1:-0}" -gt 0 ] && _isi=1
  _a=""; _i=0; while [ "$_i" -lt "$_isi" ]; do _a="$_a█"; _i=$((_i + 1)); done
  _b=""; while [ "$_i" -lt "$_l" ]; do _b="$_b░"; _i=$((_i + 1)); done
  printf '%s%s%s%s%s' "$W_G" "$_a" "$W_D" "$_b" "$W_N"
}

# lama_waktu DETIK -> "2j 14m" / "2h 14m"
lama_waktu() {
  _s=${1:-0}; _h=$((_s / 86400)); _j=$((_s % 86400 / 3600)); _m=$((_s % 3600 / 60))
  _sj=j; [ "$BAHASA" = en ] && _sj=h
  if [ "$_h" -gt 0 ]; then printf '%sd %s%s' "$_h" "$_j" "$_sj"
  elif [ "$_j" -gt 0 ]; then printf '%s%s %sm' "$_j" "$_sj" "$_m"
  else printf '%sm' "$_m"; fi
}

# baca_env BERKAS KUNCI: nilai dari berkas KUNCI=nilai yang ditulis pihak lain (panel).
# Tidak pernah di-source/eval; nilai dipotong 200 karakter dan dibersihkan.
baca_env() {
  [ -r "$1" ] || return 1
  _v=$(grep -m 1 "^$2=" "$1" 2>/dev/null) || return 1
  _v=${_v#*=}
  printf '%s' "$_v" | tr -cd 'A-Za-z0-9 ._:/,@+-' | cut -c1-200
}

# persen_cpu: pemakaian CPU paket (0-100) dari /proc/stat palsu, cuplikan 0,5 detik.
persen_cpu() {
  _a=$(awk '/^cpu /{t=0; for(i=2;i<=NF;i++) t+=$i; print t, $5}' /proc/stat 2>/dev/null)
  sleep 0.5 2>/dev/null || sleep 1
  _b=$(awk '/^cpu /{t=0; for(i=2;i<=NF;i++) t+=$i; print t, $5}' /proc/stat 2>/dev/null)
  printf '%s %s\n' "$_a" "$_b" | awk '{ dt=$3-$1; di=$4-$2; if (dt <= 0) { print 0; exit } p=int((dt-di)*100/dt+0.5); if (p<0) p=0; if (p>100) p=100; print p }'
}

normal() {
  case "$1" in
    *.service|*.target|*.socket|*.timer|*.mount|*.path|*.slice|*.scope|*.device|*.swap) printf '%s\n' "$1" ;;
    *) printf '%s.service\n' "$1" ;;
  esac
}

pengelola_hidup() {
  [ -r "$VR/detak" ] || return 1
  _d=$(cat "$VR/detak" 2>/dev/null)
  _n=$(date +%s)
  [ -n "$_d" ] && [ $((_n - _d)) -le 6 ]
}

# minta AKSI [NAMA] -> cetak pesan jawaban, kode keluar = kode jawaban. 99 = pengelola tidak jalan.
minta() {
  pengelola_hidup || return 99
  _id="$$-$(date +%s)-$(od -An -N2 -tu2 /dev/urandom 2>/dev/null | tr -dc 0-9)"
  printf '%s\n' "$*" > "$VR/minta/$_id.tmp" || return 98
  mv -f "$VR/minta/$_id.tmp" "$VR/minta/$_id.minta"
  _i=0
  while [ ! -f "$VR/minta/$_id.jawab" ]; do
    sleep 0.2 2>/dev/null || sleep 1
    _i=$((_i + 1))
    if [ "$_i" -gt 900 ]; then rm -f "$VR/minta/$_id.minta"; galat "Pengelola layanan tidak menjawab." "The service manager did not answer."; return 97; fi
  done
  _mrc=$(head -n 1 "$VR/minta/$_id.jawab")
  _mmsg=$(tail -n +2 "$VR/minta/$_id.jawab")
  rm -f "$VR/minta/$_id.jawab"
  [ -n "$_mmsg" ] && printf '%s\n' "$_mmsg"
  return "${_mrc:-1}"
}

# Ikuti symlink (jalur di dalam VPS). "MASK" bila ke /dev/null.
jalur_nyata() {
  _p=$1; _k=0
  while [ -L "$_p" ] && [ "$_k" -lt 12 ]; do
    _t=$(readlink "$_p")
    case "$_t" in /dev/null) echo MASK; return ;; /*) _p=$_t ;; *) _p="$(dirname "$_p")/$_t" ;; esac
    _k=$((_k + 1))
  done
  printf '%s\n' "$_p"
}

# cari_unit NAMA -> cetak berkas unit. 1 = tidak ada, 2 = mask.
cari_unit() {
  _n=$1; _tp=""
  case "$_n" in *@?*.service) _tp="${_n%%@*}@.service" ;; esac
  for _b in "$_n" $_tp; do
    for _d in $DIR_UNIT; do
      if [ -e "$_d/$_b" ] || [ -L "$_d/$_b" ]; then
        _f=$(jalur_nyata "$_d/$_b")
        [ "$_f" = MASK ] && return 2
        [ -f "$_f" ] && { printf '%s\n' "$_d/$_b"; return 0; }
      fi
    done
  done
  return 1
}

# Nilai kunci dari bagian unit: nilai_unit BERKAS BAGIAN KUNCI (semua nilai, dipisah spasi)
nilai_unit() {
  awk -v b="[$2]" -v k="$3" '
    { sub(/\r$/, "") }
    /^[ \t]*\[/ { s = $0; gsub(/[ \t]/, "", s); bag = s; next }
    bag == b {
      i = index($0, "="); if (i == 0) next
      kk = substr($0, 1, i - 1); gsub(/[ \t]/, "", kk)
      if (kk == k) { v = substr($0, i + 1); sub(/^[ \t]+/, "", v); out = (v == "" ? "" : (out == "" ? v : out " " v)) }
    }
    END { print out }' "$(jalur_nyata "$1")"
}

status_unit() { # status_unit NAMA KUNCI
  [ -r "$VR/layanan/$1.status" ] || return 1
  sed -n "s/^$2=//p" "$VR/layanan/$1.status" | head -n 1
}

keadaan() { _k=$(status_unit "$1" keadaan); printf '%s\n' "${_k:-inactive}"; }

di_enable() { # di_enable NAMA -> 0 bila ada di *.wants
  for _w in /etc/systemd/system/*.wants/"$1"; do
    [ -e "$_w" ] || [ -L "$_w" ] && return 0
  done
  return 1
}
