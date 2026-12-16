#!/bin/sh
# Uji resep aplikasi di dalam VPS Lite yang sedang jalan (bukan CI): pasang, periksa, hapus.
# Pakai: VPSLITE_LIB=/root/vpslite-uji sh aplikasi-dalam.sh PORT ID...
# Setiap aplikasi: status terpasang, layanan aktif, halaman web menjawab (bila punya port),
# akun tersimpan bila aplikasi membuat akun, lalu dihapus beserta datanya.
LIB=${VPSLITE_LIB:-/usr/local/lib/vpslite}
VPS="sh $LIB/vps"
PORT=${1:?port}; shift
DIR=/var/lib/vpslite/aplikasi
gagal=0
lapor() { printf '%s %s\n' "$1" "$2"; [ "$1" = LULUS ] || gagal=$((gagal + 1)); }

for a in "$@"; do
  mulai=$(date +%s)
  echo "=== $a ==="
  VPSLITE_LIB=$LIB $VPS pasang --port "$PORT" "$a" > "/tmp/uji-$a.log" 2>&1
  rc=$?
  lama=$(( $(date +%s) - mulai ))
  j=$(cat "$DIR/$a.json" 2>/dev/null)
  if [ "$rc" = 0 ] && printf '%s' "$j" | grep -q '"status":"terpasang"'; then
    lapor LULUS "$a terpasang (${lama}s)"
  else
    lapor GAGAL "$a pasang rc=$rc ($j)"; tail -n 25 "/tmp/uji-$a.log"
    continue
  fi
  unit=$(VPSLITE_LIB=$LIB sh -c ". $LIB/umum.sh; . $LIB/aplikasi.sh; unit_baru $a")
  if [ -n "$unit" ]; then
    if systemctl is-active -q "$unit"; then lapor LULUS "$a layanan $unit aktif"; else lapor GAGAL "$a layanan $unit tidak aktif"; journalctl -u "$unit" -n 15 2>/dev/null; fi
  fi
  if VPSLITE_LIB=$LIB sh -c ". $LIB/umum.sh; . $LIB/aplikasi.sh; butuh_port $a"; then
    kode=000; i=0
    jalur=$(printf '%s' "$j" | sed -n 's|.*"url":"http://[^/"]*\(/[^"]*\)".*|\1|p'); jalur=${jalur:-/}
    while [ "$i" -lt 90 ]; do
      kode=$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 "http://127.0.0.1:$PORT$jalur" 2>/dev/null)
      case "$kode" in 2??|3??|401) break ;; esac
      [ "$a" = minecraft ] && break
      sleep 2; i=$((i + 1))
    done
    if [ "$a" = minecraft ]; then
      i=0; while [ "$i" -lt 120 ] && ! grep -qs 'Done (' /opt/minecraft/logs/latest.log; do sleep 2; i=$((i + 1)); done
      if grep -qs 'Done (' /opt/minecraft/logs/latest.log; then lapor LULUS "$a server siap"; else lapor GAGAL "$a server belum siap"; tail -n 10 /opt/minecraft/logs/latest.log 2>/dev/null; fi
    else
      case "$kode" in 2??|3??|401) lapor LULUS "$a web menjawab $kode" ;; *) lapor GAGAL "$a web tidak menjawab ($kode)" ;; esac
    fi
  fi
  if printf '%s' "$j" | grep -q '"sandi":"[A-Za-z0-9]'; then lapor LULUS "$a akun tersimpan"; fi
  # Database: klien langsung masuk tanpa mengetik sandi (/root/.pgpass, /root/.my.cnf).
  case "$a" in
    postgresql) [ "$(sh -lc 'psql -tAc "select 1"' 2>/dev/null)" = 1 ] && lapor LULUS "$a psql langsung masuk" || lapor GAGAL "$a psql tidak bisa masuk" ;;
    mariadb|phpmyadmin|wordpress) [ "$(mariadb -N -e 'select 1' 2>/dev/null)" = 1 ] && lapor LULUS "$a mariadb langsung masuk" || lapor GAGAL "$a mariadb tidak bisa masuk" ;;
  esac
  VPSLITE_LIB=$LIB $VPS hapus-aplikasi "$a" data > "/tmp/uji-$a-hapus.log" 2>&1
  if [ ! -e "$DIR/$a.json" ] && { [ -z "$unit" ] || ! systemctl is-active -q "$unit"; }; then lapor LULUS "$a dihapus"
  else lapor GAGAL "$a tidak terhapus bersih"; tail -n 10 "/tmp/uji-$a-hapus.log"; fi
done
[ "$gagal" = 0 ] && echo "UJI-APLIKASI LULUS" || echo "UJI-APLIKASI GAGAL ($gagal)"
exit "$gagal"
