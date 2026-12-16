# syntax=docker/dockerfile:1
# VPS Lite: sistem Linux lengkap untuk egg Pterodactyl/Pelican (PRoot + Dropbear).

# --- alat Go: jembatan konsol dan pemantau ---
FROM golang:1.25-alpine AS alat
WORKDIR /src
COPY alat/ ./
ARG VERSI=dev
RUN go vet ./... && go test ./... \
 && CGO_ENABLED=0 go build -trimpath -ldflags "-s -w -X main.versi=${VERSI}" -o /out/vpslite .

# --- PRoot, Dropbear, sftp-server ---
FROM alpine:3.23 AS bangun
RUN apk add --no-cache build-base git linux-headers bsd-compat-headers talloc-dev libarchive-dev pkgconf \
        autoconf automake zlib-dev zlib-static

ARG PROOT_REF=25dc6a3134891f98a79f57ce1c2c1b23ff15cad1
ARG DROPBEAR_REF=28216cd9af822732a1549b78621c2ea9a76a0fe5
ARG OPENSSH_REF=V_10_0_P1

RUN git clone --recurse-submodules https://github.com/proot-me/proot /src/proot \
 && cd /src/proot && git checkout "$PROOT_REF" && git submodule update --init --recursive \
 && CFLAGS="-std=gnu17" make -C src proot WITHOUT_PYTHON=1 HAS_LOADER_32BIT= \
 && install -D src/proot /out/proot \
 && /out/proot --version

RUN git clone https://github.com/mkj/dropbear /src/dropbear \
 && cd /src/dropbear && git checkout "$DROPBEAR_REF" \
 && printf '%s\n' \
        '#define DROPBEAR_SVR_PAM_AUTH 0' \
        '#define DROPBEAR_SVR_PASSWORD_AUTH 1' \
        '#define DROPBEAR_DSS 0' \
        '#define DEFAULT_ROOT_PATH "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"' \
        '#define DEFAULT_PATH "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin"' \
        > localoptions.h \
 && autoconf && autoheader \
 && ./configure --enable-static --disable-zlib --disable-pam --disable-lastlog \
        --disable-utmp --disable-utmpx --disable-wtmp --disable-wtmpx --disable-pututline --disable-pututxline \
 && make PROGRAMS="dropbear dropbearkey" -j"$(nproc)" \
 && install -D dropbear /out/dropbear/dropbear \
 && install -D dropbearkey /out/dropbear/dropbearkey \
 && test "$(readelf -d /out/dropbear/dropbear | grep -c NEEDED)" = "0"

# sftp-server statis untuk SFTP/scp/VS Code Remote. PRoot menolak prctl(PR_SET_DUMPABLE) (supaya proses
# tetap bisa di-trace), dan sftp-server asli menganggap itu fatal; versi ini dibuat tidak fatal.
RUN git clone --depth 1 --branch "$OPENSSH_REF" https://github.com/openssh/openssh-portable /src/openssh \
 && cd /src/openssh \
 && grep -q 'platform_disable_tracing(1)' sftp-server.c \
 && sed -i 's/platform_disable_tracing(1)/platform_disable_tracing(0)/' sftp-server.c \
 && autoreconf -fi \
 && LDFLAGS=-static ./configure --without-openssl --disable-lastlog --disable-utmp --disable-utmpx \
        --disable-wtmp --disable-wtmpx --without-pam \
 && make -j"$(nproc)" sftp-server \
 && install -D sftp-server /out/sftp-server \
 && test "$(readelf -d /out/sftp-server | grep -c NEEDED)" = "0"

# --- image akhir ---
FROM alpine:3.23
RUN apk add --no-cache bash curl ca-certificates tar xz coreutils findutils sed grep gawk openssl tini tzdata \
        talloc libarchive procps tmux ncurses-terminfo-base

COPY --from=bangun /out/proot /usr/local/bin/proot
COPY --from=bangun /out/dropbear/ /opt/vpslite/dropbear/
COPY --from=alat /out/vpslite /usr/local/bin/vpslite
COPY skrip/lib.sh skrip/distro.sh skrip/tmux.conf /opt/vpslite/
COPY dalam/ /opt/vpslite/dalam/
COPY --from=bangun /out/sftp-server /opt/vpslite/dalam/sftp-server
COPY skrip/vps-mulai skrip/vps-pasang skrip/vps-masuk skrip/vps-layanan /usr/local/bin/
COPY skrip/entrypoint.sh /entrypoint.sh
COPY LICENSE NOTICE /opt/vpslite/

# Dropbear jalan sebagai pengguna container (uid dari Wings). Akun "root" untuk SSH ditulis
# oleh "vpslite pantau" ke .vpslite/akun/passwd (hash diambil dari /etc/shadow milik VPS).
RUN set -e; \
    sed -i 's/\r$//' /opt/vpslite/*.sh /opt/vpslite/tmux.conf /opt/vpslite/dalam/umum.sh /opt/vpslite/dalam/aplikasi.sh \
        /opt/vpslite/dalam/systemctl /opt/vpslite/dalam/service /opt/vpslite/dalam/journalctl /opt/vpslite/dalam/vps \
        /opt/vpslite/dalam/nproc /usr/local/bin/vps-* /entrypoint.sh; \
    chmod 755 /usr/local/bin/vps-* /usr/local/bin/vpslite /usr/local/bin/proot /entrypoint.sh \
        /opt/vpslite/dalam/systemctl /opt/vpslite/dalam/service /opt/vpslite/dalam/journalctl /opt/vpslite/dalam/vps \
        /opt/vpslite/dalam/nproc /opt/vpslite/dalam/sftp-server; \
    chmod 644 /opt/vpslite/*.sh /opt/vpslite/dalam/umum.sh /opt/vpslite/dalam/aplikasi.sh; \
    echo /usr/local/bin/vps-masuk >> /etc/shells; \
    mkdir -p /home/container; \
    rm -f /etc/shadow /etc/shadow-; \
    ln -sf /home/container/.vpslite/akun/passwd /etc/passwd

ENV HOME=/home/container LANG=C.UTF-8 TERM=xterm-256color

LABEL org.opencontainers.image.source="https://github.com/sairidev/vps-lite" \
      org.opencontainers.image.description="VPS Lite: sistem Linux lengkap (SSH, layanan, konsol terminal) untuk egg Pterodactyl/Pelican" \
      org.opencontainers.image.licenses="MIT"

WORKDIR /home/container
ENTRYPOINT ["/sbin/tini", "--"]
CMD ["/bin/bash", "/entrypoint.sh"]
