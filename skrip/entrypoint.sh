#!/bin/bash
# Entrypoint image VPS Lite (Pterodactyl/Pelican): jalankan perintah startup egg.
cd /home/container 2>/dev/null || cd /
export HOME=/home/container
MULAI=$(printf '%s' "${STARTUP:-vps-mulai}" | sed -e 's/{{/${/g' -e 's/}}/}/g')
eval "exec $MULAI"
