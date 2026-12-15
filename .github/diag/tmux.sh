#!/usr/bin/env bash
# Diagnosa sementara: baris tmux.conf mana yang membuat server tmux 3.6 segfault. Pakai: tmux.sh IMAGE
IMG=${1:?image}
UJI='cd /tmp
printf "%s\n" "$BARIS" > /tmp/c.conf
( tmux -D -S /tmp/s.sock -f /tmp/c.conf 2>/dev/null; echo "server_rc=$?" ) &
sleep 0.5
tmux -S /tmp/s.sock new-session -d -s d -x 80 -y 24 -- sleep 5 2>/dev/null
tmux -S /tmp/s.sock has-session -t d 2>/dev/null && echo SESI_ADA || echo SESI_TIDAK_ADA
tmux -S /tmp/s.sock kill-server 2>/dev/null
sleep 0.5'
coba() {
  printf '%-40s : ' "$1"
  timeout 30 docker run --rm -e BARIS="$1" --entrypoint sh "$IMG" -c "$UJI" 2>&1 | tr -d '\r' | grep -E 'SESI|server_rc' | tr '\n' ' '
  echo
}
coba '# kosong'
grep -v '^#' skrip/tmux.conf | grep -v '^$' | while IFS= read -r b; do coba "$b"; done
echo; echo "--- kombinasi ---"
coba "$(printf 'set -g prefix None\nunbind-key -a')"
coba "$(printf 'unbind-key -a\nset -g window-size manual')"
coba "$(grep -v '^#' skrip/tmux.conf | grep -v 'unbind-key -a')"
coba "$(grep -v '^#' skrip/tmux.conf | grep -v 'window-size')"
coba "$(grep -v '^#' skrip/tmux.conf | grep -v 'prefix')"
exit 0
