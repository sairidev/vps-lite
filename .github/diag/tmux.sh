#!/usr/bin/env bash
# Diagnosa sementara: kenapa server tmux mati di container gaya Wings. Pakai: tmux.sh IMAGE
IMG=${1:?image}
CAP=(--cap-drop setpcap --cap-drop mknod --cap-drop audit_write --cap-drop net_raw --cap-drop dac_override
     --cap-drop fowner --cap-drop fsetid --cap-drop net_bind_service --cap-drop sys_chroot --cap-drop setfcap)
RO=(--read-only --tmpfs /tmp:rw,exec,nosuid,size=100M)
RUMAH=$(mktemp -d); mkdir -p "$RUMAH/.vpslite/akun"
echo 'root:x:988:988:root:/root:/usr/local/bin/vps-masuk' > "$RUMAH/.vpslite/akun/passwd"
sudo chown -R 988:988 "$RUMAH"

UJI='cd /tmp
tmux -V; id
( tmux -D -vv -S /tmp/s.sock -f "$CONF"; echo "server_rc=$?" ) &
sleep 1
tmux -S /tmp/s.sock new-session -d -s d -x 80 -y 24 -- sleep 5; echo "client_rc=$?"
sleep 1
tmux -S /tmp/s.sock has-session -t d 2>/dev/null && echo SESI_ADA || echo SESI_TIDAK_ADA
tmux -S /tmp/s.sock kill-server 2>/dev/null
sleep 1
for f in tmux-server-*.log; do echo "## $f"; tail -n 6 "$f"; done'

coba() {
  local judul=$1; shift
  echo; echo "########## $judul"
  timeout 60 docker run --rm -t "$@" 2>&1 | tr -d '\r' | tail -n 20
}
coba "1 root, bebas, conf kosong"            -e CONF=/dev/null --entrypoint sh "$IMG" -c "$UJI"
coba "2 root, bebas, conf vps-lite"          -e CONF=/opt/vpslite/tmux.conf --entrypoint sh "$IMG" -c "$UJI"
coba "3 uid988 + Wings, tanpa passwd"        -e CONF=/dev/null --user 988:988 "${RO[@]}" "${CAP[@]}" --security-opt no-new-privileges --entrypoint sh "$IMG" -c "$UJI"
coba "4 uid988 + Wings, passwd, conf kosong" -e CONF=/dev/null --user 988:988 "${RO[@]}" "${CAP[@]}" --security-opt no-new-privileges -v "$RUMAH":/home/container --entrypoint sh "$IMG" -c "$UJI"
coba "5 uid988 + Wings, passwd, conf vps"    -e CONF=/opt/vpslite/tmux.conf --user 988:988 "${RO[@]}" "${CAP[@]}" --security-opt no-new-privileges -v "$RUMAH":/home/container --entrypoint sh "$IMG" -c "$UJI"
coba "6 uid988 saja, passwd"                 -e CONF=/dev/null --user 988:988 -v "$RUMAH":/home/container --entrypoint sh "$IMG" -c "$UJI"
coba "7 uid988 + read-only saja, passwd"     -e CONF=/dev/null --user 988:988 "${RO[@]}" -v "$RUMAH":/home/container --entrypoint sh "$IMG" -c "$UJI"
coba "8 uid988 + cap Wings saja, passwd"     -e CONF=/dev/null --user 988:988 "${CAP[@]}" -v "$RUMAH":/home/container --entrypoint sh "$IMG" -c "$UJI"
coba "9 alpine:3.23 polos, root"             -e CONF=/dev/null --entrypoint sh alpine:3.23 -c "apk add -q tmux >/dev/null; $UJI"
coba "10 alpine:3.22 polos, root"            -e CONF=/dev/null --entrypoint sh alpine:3.22 -c "apk add -q tmux >/dev/null; $UJI"
exit 0
