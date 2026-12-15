#!/usr/bin/env python3
"""Kirim baris ke konsol container seperti panel: lewat attach stdin Docker.
Pakai: konsol.py NAMA_CONTAINER "baris 1" "baris 2" ...
Jeda 1,2 detik per baris (Wings membatasi 1 perintah per detik)."""
import socket
import sys
import time

nama = sys.argv[1]
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.connect("/var/run/docker.sock")
s.sendall(
    (
        f"POST /containers/{nama}/attach?stream=1&stdin=1 HTTP/1.1\r\n"
        "Host: docker\r\nUpgrade: tcp\r\nConnection: Upgrade\r\nContent-Length: 0\r\n\r\n"
    ).encode()
)
buf = b""
while b"\r\n\r\n" not in buf:
    data = s.recv(4096)
    if not data:
        sys.exit("attach gagal")
    buf += data
kepala = buf.split(b"\r\n", 1)[0]
if b" 101 " not in kepala and b" 200 " not in kepala:
    sys.exit("attach ditolak: " + kepala.decode(errors="replace"))
for baris in sys.argv[2:]:
    s.sendall((baris + "\n").encode())
    time.sleep(1.2)
time.sleep(1)
s.close()
