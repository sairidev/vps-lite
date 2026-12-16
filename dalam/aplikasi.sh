# Resep aplikasi tambahan VPS Lite (tanpa Docker). Di-source oleh /usr/local/bin/vps. POSIX sh.
# Tiap aplikasi ID punya: pasang_ID (0 = berhasil), unit di unit_baru, berkas di hapus_baru.
# Dari vps: MGR PORT_APL TANPA_MULAI DIR_APL VR BAHASA; pasang_pk nyalakan pilih galat baca_env k.
# Hasil untuk status panel: AKUN_USER/AKUN_SANDI (akun aplikasi), PESAN_APL (alasan gagal).

APLIKASI_BARU="java golang bun deno rust pm2 composer postgresql adminer phpmyadmin wordpress filebrowser caddy gitea pocketbase codeserver jupyter n8n nodered ntfy uptimekuma memos minecraft"
# Aplikasi yang membuka halaman/port di port tambahan server.
APLIKASI_PORT="nginx adminer phpmyadmin wordpress filebrowser caddy gitea pocketbase codeserver jupyter n8n nodered ntfy uptimekuma memos minecraft"
UA="vps-lite (https://github.com/sairidev/vps-lite)"

# nama_baru NAMA -> id aplikasi tambahan (nama lain diterima di konsol)
nama_baru() {
  case "$1" in
    openjdk|jdk) echo java ;; go) echo golang ;; cargo) echo rust ;; postgres|pgsql) echo postgresql ;;
    code-server) echo codeserver ;; jupyterlab) echo jupyter ;; node-red) echo nodered ;;
    uptime-kuma) echo uptimekuma ;; paper|papermc) echo minecraft ;;
    *) case " $APLIKASI_BARU " in *" $1 "*) echo "$1" ;; esac ;;
  esac
}

butuh_port() { case " $APLIKASI_PORT " in *" $1 "*) return 0 ;; esac; return 1; }

# ---------- bantuan umum ----------

arsitektur() { case "$(uname -m)" in x86_64|amd64) echo amd64 ;; aarch64|arm64) echo arm64 ;; esac; }
pakai_musl() { ls /lib/ld-musl-* >/dev/null 2>&1; }
sandi_baru() { tr -dc 'A-Za-z0-9' < /dev/urandom 2>/dev/null | head -c "${1:-20}"; }
host_vps() { _hv=$(baca_env "$VR/info.env" HOST); printf '%s\n' "${_hv:-localhost}"; }
gagal_dengan() { PESAN_APL=$1; galat "$1" "${2:-$1}"; return 1; }

siapkan_unduh() {
  command -v curl >/dev/null 2>&1 && return 0
  pasang_pk curl ca-certificates || pasang_pk curl
}
alat_bongkar() { # tar, gzip, unzip
  _ab=""
  command -v tar >/dev/null 2>&1 || _ab="$_ab tar"
  command -v gzip >/dev/null 2>&1 || _ab="$_ab gzip"
  command -v unzip >/dev/null 2>&1 || _ab="$_ab unzip"
  # shellcheck disable=SC2086
  [ -z "$_ab" ] || pasang_pk $_ab
}
unduh() { curl -fsSL --retry 3 --retry-delay 2 --connect-timeout 20 -A "$UA" -o "$2" "$1"; }
ambil() { curl -fsSL --retry 3 --connect-timeout 20 -A "$UA" "$1"; }

# rilis_terbaru PEMILIK/REPO -> tag rilis terbaru GitHub (lewat pengalihan, tanpa API)
rilis_terbaru() {
  _ru=$(curl -fsSLI -o /dev/null -w '%{url_effective}' -A "$UA" "https://github.com/$1/releases/latest") || return 1
  _rt=${_ru##*/tag/}
  [ "$_rt" != "$_ru" ] && [ -n "$_rt" ] || return 1
  printf '%s\n' "$_rt"
}

# akun ID USER: AKUN_USER/AKUN_SANDI. Sandi disimpan 0600 dan dipakai lagi saat pasang ulang.
akun() {
  _fa="$DIR_APL/.$1.sandi"
  AKUN_USER=$2
  if [ -s "$_fa" ]; then AKUN_SANDI=$(head -n 1 "$_fa"); return 0; fi
  AKUN_SANDI=$(sandi_baru 20)
  ( umask 077; mkdir -p "$DIR_APL" && printf '%s\n' "$AKUN_SANDI" > "$_fa" )
}

# catat_paket ID PAKET...: paket distro yang dipasang, untuk dihapus nanti.
catat_paket() { _cp=$1; shift; mkdir -p "$DIR_APL" && printf '%s\n' "$*" > "$DIR_APL/.$_cp.paket"; }
# pasang_salah_satu ID "PAKET..." "PAKET..." ...: pasang pilihan pertama yang berhasil.
pasang_salah_satu() {
  _ps=$1; shift
  for _pp in "$@"; do
    # shellcheck disable=SC2086
    if pasang_pk $_pp; then catat_paket "$_ps" "$_pp"; return 0; fi
  done
  return 1
}

# tulis_unit NAMA PERINTAH [Kunci=nilai ...]: unit buatan vps-lite. Unit lain dengan nama sama di
# /etc/systemd/system tidak ditimpa.
tulis_unit() {
  _uf="/etc/systemd/system/$1.service"
  if [ -e "$_uf" ] && ! grep -qs '^# dibuat oleh vps-lite' "$_uf"; then return 0; fi
  _un=$1; _uc=$2; shift 2
  mkdir -p /etc/systemd/system
  {
    echo '# dibuat oleh vps-lite'
    echo '[Unit]'; echo "Description=$_un"
    echo '[Service]'
    for _ux in "$@"; do echo "$_ux"; done
    echo "ExecStart=$_uc"
    echo 'Restart=on-failure'; echo 'RestartSec=5'
    echo '[Install]'; echo 'WantedBy=multi-user.target'
  } > "$_uf"
}
henti_unit() { [ "$TANPA_MULAI" = 1 ] || /usr/local/bin/systemctl stop "$1" >/dev/null 2>&1; return 0; }
# aktif_atau_gagal UNIT: sesudah dinyalakan, unit harus jalan (dilewati saat fase instal).
aktif_atau_gagal() {
  [ "$TANPA_MULAI" = 1 ] && return 0
  _ag=0
  while [ "$_ag" -lt 20 ]; do
    /usr/local/bin/systemctl is-active -q "$1" && return 0
    sleep 1; _ag=$((_ag + 1))
  done
  gagal_dengan "$(k "layanan $1 tidak mau jalan, lihat tab Layanan" "service $1 did not start, see the Services tab")"
}
nyala() { nyalakan "$1" && aktif_atau_gagal "$1"; }

# wajib_port ID: PORT_APL dari panel / --port, atau port tambahan pertama yang belum dipakai.
wajib_port() {
  [ -n "$PORT_APL" ] || PORT_APL=$(port_otomatis)
  [ -n "$PORT_APL" ] && return 0
  gagal_dengan "$(k "$1 butuh port tambahan: tambah di panel › Network, lalu vps pasang --port PORT $1" "$1 needs an extra port: add one in panel › Network, then vps install --port PORT $1")"
}
port_otomatis() {
  _pt=$(baca_env "$VR/panel.env" PORT_TAMBAHAN) || return 0
  for _p in $(printf '%s' "$_pt" | tr ',' ' '); do
    grep -qs "\"port\":\"$_p\"" "$DIR_APL"/*.json && continue
    printf '%s\n' "$_p"; return 0
  done
}
# wajib_ram ID MB TEKS: tolak dengan pesan jelas bila RAM paket (MemTotal versi VPS Lite) kurang dari MB.
wajib_ram() {
  _rm=$(awk '/^MemTotal:/ { print int($2 / 1024); exit }' /proc/meminfo 2>/dev/null)
  [ -z "$_rm" ] || [ "$_rm" -ge "$2" ] && return 0
  gagal_dengan "$(k "$1 butuh RAM minimal ${3:-$2 MB} (paket ini $_rm MB)" "$1 needs at least ${3:-$2 MB} of RAM (this plan has $_rm MB)")"
}
# wajib_jalan ID: aplikasi yang perlu layanan lain (database) tidak bisa di fase instal.
wajib_jalan() {
  [ "$TANPA_MULAI" = 1 ] || return 0
  gagal_dengan "$(k "$1 dipasang sesudah VPS menyala: panel › VPS › Aplikasi" "$1 is installed after the VPS is running: panel › VPS › Apps")"
}

# sebagai PENGGUNA PERINTAH...: jalankan sebagai pengguna lain (setpriv, lalu su).
sebagai() {
  _sp=$1; shift
  _sg=$(awk -F: -v u="$_sp" '$1==u{print $4; exit}' /etc/passwd)
  if command -v setpriv >/dev/null 2>&1 && setpriv --reuid="$_sp" --regid="${_sg:-$_sp}" --init-groups true 2>/dev/null; then
    setpriv --reuid="$_sp" --regid="${_sg:-$_sp}" --init-groups "$@"
  else
    # su busybox mengurai opsi di mana saja (-D milik initdb ikut terbaca),
    # jadi seluruh perintah dikutip menjadi satu string -c.
    _sc="exec"
    for _a in "$@"; do
      _sc="$_sc '$(printf '%s' "$_a" | sed "s/'/'\\\\''/g")'"
    done
    su -s /bin/sh -c "$_sc" "$_sp"
  fi
}

# buat_pengguna NAMA RUMAH: pengguna sistem untuk aplikasi yang menolak jalan sebagai root.
buat_pengguna() {
  grep -q "^$1:" /etc/passwd && return 0
  if command -v useradd >/dev/null 2>&1; then useradd -r -M -d "$2" -s /bin/sh "$1"
  else adduser -S -D -H -h "$2" -s /bin/sh "$1"; fi
}

# Bongkar satu biner dari arsip tar.gz/zip ke /usr/local/bin.
pasang_biner() { # pasang_biner URL NAMA_DI_ARSIP NAMA_BIN
  siapkan_unduh && alat_bongkar || return 1
  _bt=$(mktemp -d) || return 1
  case "$1" in *.zip) _ba="$_bt/a.zip" ;; *.tar.gz|*.tgz) _ba="$_bt/a.tgz" ;; *) _ba="$_bt/$3" ;; esac
  if unduh "$1" "$_ba"; then
    case "$_ba" in
      *.zip) unzip -oq "$_ba" -d "$_bt/x" ;;
      *.tgz) mkdir -p "$_bt/x" && tar -xzf "$_ba" -C "$_bt/x" ;;
      *) mkdir -p "$_bt/x" && mv "$_ba" "$_bt/x/$2" ;;
    esac
    _bb=$(find "$_bt/x" -type f -name "$2" | head -n 1)
    [ -n "$_bb" ] && cp "$_bb" "/usr/local/bin/$3.baru" && chmod 755 "/usr/local/bin/$3.baru" && mv -f "/usr/local/bin/$3.baru" "/usr/local/bin/$3"
  else false; fi
  _br=$?; rm -rf "$_bt"; return $_br
}

# ---------- Node.js / PHP / Java / database bersama ----------

versi_node() { node -v 2>/dev/null | sed 's/^v//; s/\..*//'; }
node_cukup() { _vn=$(versi_node); [ -n "$_vn" ] && [ "$_vn" -ge "$1" ] && command -v npm >/dev/null 2>&1; }
# pastikan_node MAYOR: Node.js >= MAYOR. Distro dulu, lalu rilis resmi nodejs.org (glibc).
pastikan_node() {
  node_cukup "$1" && return 0
  case "$MGR" in
    apk) pasang_pk nodejs npm; node_cukup "$1" || pasang_pk nodejs-current npm ;;
    zypper) pasang_pk nodejs npm || pasang_pk nodejs-default npm-default ;;
    *) pasang_pk nodejs npm ;;
  esac
  node_cukup "$1" && return 0
  pakai_musl && { gagal_dengan "$(k "Node.js $1+ tidak ada di distro ini" "Node.js $1+ is not available on this distro")"; return 1; }
  _na=$(arsitektur); case "$_na" in amd64) _na=x64 ;; arm64) _na=arm64 ;; *) return 1 ;; esac
  siapkan_unduh && alat_bongkar || return 1
  _nv=$(ambil "https://nodejs.org/dist/latest-v$1.x/" | grep -o "node-v$1\.[0-9.]*-linux-$_na\.tar\.gz" | head -n 1)
  [ -n "$_nv" ] || { gagal_dengan "$(k "unduhan Node.js gagal" "Node.js download failed")"; return 1; }
  _nt=$(mktemp -d) || return 1
  unduh "https://nodejs.org/dist/latest-v$1.x/$_nv" "$_nt/n.tgz" && tar -xzf "$_nt/n.tgz" -C /usr/local --strip-components=1 \
    --exclude='*/CHANGELOG.md' --exclude='*/LICENSE' --exclude='*/README.md'
  _nr=$?; rm -rf "$_nt"
  hash -r 2>/dev/null
  [ "$_nr" = 0 ] && node_cukup "$1"
}
# Biner npm global (prefix bisa /usr atau /usr/local).
bin_npm() { _bn=$(npm prefix -g 2>/dev/null)/bin/$1; [ -x "$_bn" ] && printf '%s\n' "$_bn" || command -v "$1"; }

php_bin() { command -v php || command -v php84 || command -v php83 || command -v php85 || command -v php82 || command -v php8; }
# php_web: PHP CLI + ekstensi untuk aplikasi web (WordPress, phpMyAdmin, Adminer, Composer).
php_web() {
  case "$MGR" in
    apt) pasang_pk php-cli php-mysql php-pgsql php-sqlite3 php-curl php-mbstring php-xml php-zip php-gd php-intl ;;
    apk)
      for _pv in 84 83 85; do
        _pl="php$_pv"
        for _pe in session mysqli pdo pdo_mysql pdo_pgsql pgsql sqlite3 pdo_sqlite openssl phar ctype xml dom simplexml xmlreader xmlwriter tokenizer fileinfo iconv gd zip intl curl mbstring; do _pl="$_pl php$_pv-$_pe"; done
        # shellcheck disable=SC2086
        pasang_pk $_pl && break
      done ;;
    dnf) pasang_pk php-cli php-mysqlnd php-pgsql php-pdo php-mbstring php-xml php-gd php-intl && { pasang_pk php-pecl-zip || true; } ;;
    pacman)
      pasang_pk php php-gd php-intl php-pgsql php-sqlite &&
        sed -i -E 's/^;(extension=(mysqli|pdo_mysql|gd|intl|iconv|zip|sqlite3|pdo_sqlite|pgsql|pdo_pgsql|exif|bcmath))$/\1/' /etc/php/php.ini ;;
    zypper)
      pasang_pk php8 php8-mysql php8-pgsql php8-sqlite php8-curl php8-mbstring php8-dom php8-xmlreader php8-xmlwriter php8-zip php8-gd php8-intl php8-openssl php8-phar php8-ctype php8-tokenizer php8-fileinfo php8-iconv ||
        pasang_pk php8 php8-mysql php8-mbstring php8-curl ;;
  esac || return 1
  _pb=$(php_bin) || return 1
  [ -n "$_pb" ] || return 1
  command -v php >/dev/null 2>&1 || ln -sf "$_pb" /usr/local/bin/php
  return 0
}
# unit_php NAMA FOLDER: server bawaan PHP (beberapa pekerja) di port aplikasi.
unit_php() {
  tulis_unit "$1" "$(php_bin) -d upload_max_filesize=64M -d post_max_size=64M -d memory_limit=256M -S 0.0.0.0:$PORT_APL -t $2" \
    "WorkingDirectory=$2" "Environment=PHP_CLI_SERVER_WORKERS=4"
}

versi_java() { java -version 2>&1 | head -n 1 | sed -E 's/.*version "([0-9]+).*/\1/; s/[^0-9].*//'; }
java_cukup() { _vj=$(versi_java); [ -n "$_vj" ] && [ "$_vj" -ge "$1" ]; }
# pastikan_java MAYOR: Java >= MAYOR. Distro dulu, lalu Eclipse Temurin (adoptium.net).
pastikan_java() {
  java_cukup "$1" && return 0
  pasang_java >/dev/null 2>&1
  java_cukup "$1" && return 0
  _ja=$(arsitektur); case "$_ja" in amd64) _ja=x64 ;; arm64) _ja=aarch64 ;; *) return 1 ;; esac
  _jo=linux; pakai_musl && _jo=alpine-linux
  siapkan_unduh && alat_bongkar || return 1
  _jt=$(mktemp -d) || return 1
  unduh "https://api.adoptium.net/v3/binary/latest/$1/ga/$_jo/$_ja/jre/hotspot/normal/eclipse" "$_jt/j.tgz" &&
    rm -rf "/opt/java-$1" && mkdir -p "/opt/java-$1" && tar -xzf "$_jt/j.tgz" -C "/opt/java-$1" --strip-components=1 &&
    ln -sf "/opt/java-$1/bin/java" /usr/local/bin/java
  _jr=$?; rm -rf "$_jt"; hash -r 2>/dev/null
  [ "$_jr" = 0 ] && java_cukup "$1"
}

bin_mariadbd() { command -v mariadbd || { [ -x /usr/sbin/mariadbd ] && echo /usr/sbin/mariadbd; } || command -v mysqld; }
# mariadb_siap: MariaDB terpasang, jalan, dan root punya sandi (disimpan di /root/.my.cnf).
# Di PRoot, login root lewat unix_socket tidak dikenali, jadi sandi root dipasang lewat mode bootstrap.
mariadb_siap() {
  if ! bin_mariadbd >/dev/null; then pasang_mariadb || return 1; fi
  /usr/local/bin/systemctl is-active -q mariadb || nyalakan mariadb
  mariadb_sandi_root || { gagal_dengan "$(k "MariaDB tidak bisa dipakai, lihat tab Layanan" "MariaDB is not usable, see the Services tab")"; return 1; }
  ( PORT_APL=""; AKUN_USER=""; AKUN_SANDI=""; akun_mariadb; status_aplikasi mariadb terpasang )
}
# akun_mariadb: AKUN_USER/AKUN_SANDI = root MariaDB (bila sandinya dibuat vps).
akun_mariadb() {
  AKUN_SANDI=$(head -n 1 "$DIR_APL/.mariadb.sandi" 2>/dev/null)
  if [ -n "$AKUN_SANDI" ]; then AKUN_USER=root; else AKUN_USER=""; fi
}
mariadb_hidup() { # tunggu server menjawab (ping berhasil walau akses ditolak)
  _mt=0
  while [ "$_mt" -lt 30 ]; do
    { mariadb-admin ping || mysqladmin ping; } >/dev/null 2>&1 && return 0
    sleep 1; _mt=$((_mt + 1))
  done
  return 1
}
mariadb_sandi_root() {
  [ "$TANPA_MULAI" = 1 ] && return 0
  mariadb_hidup || return 1
  mariadb -e 'SELECT 1' >/dev/null 2>&1 && return 0   # /root/.my.cnf sudah benar, atau root tanpa sandi
  _ms=$(sandi_baru 24)
  /usr/local/bin/systemctl stop mariadb >/dev/null 2>&1
  _mt=0
  while { mariadb-admin ping || mysqladmin ping; } >/dev/null 2>&1 && [ "$_mt" -lt 20 ]; do sleep 1; _mt=$((_mt + 1)); done
  printf "FLUSH PRIVILEGES;\nALTER USER 'root'@'localhost' IDENTIFIED VIA mysql_native_password USING PASSWORD('%s') OR unix_socket;\n" "$_ms" |
    "$(bin_mariadbd)" --bootstrap --user=mysql --datadir=/var/lib/mysql >/dev/null 2>&1
  _mr=$?
  /usr/local/bin/systemctl start mariadb >/dev/null 2>&1
  [ "$_mr" = 0 ] || return 1
  ( umask 077; printf '[client]\nuser=root\npassword=%s\n' "$_ms" > /root/.my.cnf )
  ( umask 077; mkdir -p "$DIR_APL" && printf '%s\n' "$_ms" > "$DIR_APL/.mariadb.sandi" )
  mariadb_hidup && mariadb -e 'SELECT 1' >/dev/null 2>&1
}

# ---------- resep ----------

pasang_java() {
  case "$MGR" in
    apt) pasang_salah_satu java openjdk-21-jdk-headless openjdk-25-jdk-headless default-jdk-headless ;;
    apk) pasang_salah_satu java openjdk21-jdk openjdk25-jdk openjdk17-jdk ;;
    dnf) pasang_salah_satu java java-21-openjdk-devel java-25-openjdk-devel java-latest-openjdk-devel ;;
    pacman) pasang_salah_satu java jdk-openjdk ;;
    zypper) pasang_salah_satu java java-21-openjdk-devel java-25-openjdk-devel java-17-openjdk-devel ;;
  esac && hash -r 2>/dev/null && command -v java >/dev/null 2>&1
}

pasang_golang() {
  case "$MGR" in
    apt) pasang_salah_satu golang golang-go ;; *) pasang_salah_satu golang go golang ;;
  esac && command -v go >/dev/null 2>&1
}

pasang_rust() {
  case "$MGR" in
    apt|dnf|zypper) pasang_salah_satu rust "rustc cargo" "rust cargo" ;;
    apk|pacman) pasang_salah_satu rust "rust cargo" rust ;;
  esac && command -v cargo >/dev/null 2>&1
}

pasang_bun() {
  _xa=$(arsitektur); case "$_xa" in amd64) _xa=x64 ;; arm64) _xa=aarch64 ;; *) return 1 ;; esac
  _xv=""; pakai_musl && { _xv="-musl"; pasang_pk libstdc++ libgcc; }
  [ "$_xa" = x64 ] && ! grep -qs avx2 /proc/cpuinfo && _xv="$_xv-baseline"
  pasang_biner "https://github.com/oven-sh/bun/releases/latest/download/bun-linux-$_xa$_xv.zip" bun bun &&
    ln -sf bun /usr/local/bin/bunx && /usr/local/bin/bun --version >/dev/null 2>&1
}

pasang_deno() {
  if pakai_musl; then pasang_salah_satu deno deno && command -v deno >/dev/null 2>&1; return; fi
  _xa=$(arsitektur); case "$_xa" in amd64) _xa=x86_64 ;; arm64) _xa=aarch64 ;; *) return 1 ;; esac
  pasang_biner "https://github.com/denoland/deno/releases/latest/download/deno-$_xa-unknown-linux-gnu.zip" deno deno &&
    /usr/local/bin/deno --version >/dev/null 2>&1
}

pasang_pm2() {
  pastikan_node 18 || return 1
  npm install -g --no-audit --no-fund pm2 || return 1
  _p2=$(bin_npm pm2)
  tulis_unit pm2 "$_p2 resurrect" "Type=forking" "Environment=PM2_HOME=/root/.pm2" "Environment=HOME=/root" \
    "PIDFile=/root/.pm2/pm2.pid" "ExecReload=$_p2 reload all" "ExecStop=$_p2 kill"
  nyala pm2
}

pasang_composer() {
  php_web || return 1
  if siapkan_unduh && unduh https://getcomposer.org/download/latest-stable/composer.phar /usr/local/bin/composer.baru; then
    chmod 755 /usr/local/bin/composer.baru && mv -f /usr/local/bin/composer.baru /usr/local/bin/composer &&
      COMPOSER_ALLOW_SUPERUSER=1 /usr/local/bin/composer --version >/dev/null 2>&1 && return 0
  fi
  rm -f /usr/local/bin/composer.baru /usr/local/bin/composer
  pasang_salah_satu composer composer && command -v composer >/dev/null 2>&1
}

PG_DATA=/var/lib/postgresql/vpslite
cari_pg() { # cari_pg BIN -> jalur biner PostgreSQL (versi terbaru)
  for _pd in $(ls -d /usr/lib/postgresql/*/bin 2>/dev/null | tail -n 1) $(ls -d /usr/libexec/postgresql[0-9]* 2>/dev/null | tail -n 1) /usr/bin /usr/local/bin; do
    [ -x "$_pd/$1" ] && { printf '%s\n' "$_pd/$1"; return 0; }
  done
  return 1
}
pasang_postgresql() {
  case "$MGR" in
    apt) pasang_salah_satu postgresql postgresql ;;
    apk) pasang_salah_satu postgresql "postgresql18 postgresql18-client" "postgresql17 postgresql17-client" "postgresql16 postgresql16-client" ;;
    dnf|zypper) pasang_salah_satu postgresql "postgresql-server postgresql" ;;
    pacman) pasang_salah_satu postgresql postgresql ;;
  esac || return 1
  _pi=$(cari_pg initdb) && _pg=$(cari_pg postgres) || return 1
  grep -q '^postgres:' /etc/passwd || return 1
  akun postgresql postgres
  mkdir -p "$PG_DATA" && chown postgres "$PG_DATA" && chmod 700 "$PG_DATA"
  if [ ! -f "$PG_DATA/PG_VERSION" ]; then
    # initdb menolak folder data yang tidak kosong: sisa percobaan gagal dibuang, sandi ditaruh di luar.
    find "$PG_DATA" -mindepth 1 -delete 2>/dev/null
    _pt=$(mktemp -d) || return 1
    _pw="$_pt/sandi"
    ( umask 077; printf '%s\n' "$AKUN_SANDI" > "$_pw" ) && chown -R postgres "$_pt"
    ( cd /tmp && sebagai postgres "$_pi" -D "$PG_DATA" -U postgres --pwfile="$_pw" -E UTF8 \
      --auth-local=scram-sha-256 --auth-host=scram-sha-256 ) || { rm -rf "$_pt"; return 1; }
    rm -rf "$_pt"
    {
      echo "# vps-lite: hanya dari dalam VPS"
      echo "listen_addresses = '127.0.0.1'"
      echo "unix_socket_directories = '/tmp'"
    } >> "$PG_DATA/postgresql.conf"
  fi
  ( umask 077; printf '127.0.0.1:5432:*:postgres:%s\n' "$AKUN_SANDI" > /root/.pgpass )
  printf 'export PGHOST=127.0.0.1 PGUSER=postgres\n' > /etc/profile.d/postgresql-vpslite.sh
  tulis_unit postgresql "$_pg -D $PG_DATA" "User=postgres"
  nyala postgresql
}

pasang_adminer() {
  wajib_port adminer && php_web && siapkan_unduh || return 1
  mkdir -p /var/www/adminer && unduh https://www.adminer.org/latest.php /var/www/adminer/index.php.baru &&
    mv -f /var/www/adminer/index.php.baru /var/www/adminer/index.php || return 1
  unit_php adminer /var/www/adminer && nyala adminer
}

pasang_phpmyadmin() {
  wajib_port phpmyadmin && wajib_jalan phpmyadmin && php_web && siapkan_unduh && alat_bongkar || return 1
  mariadb_siap || return 1
  _pt=$(mktemp -d) || return 1
  unduh https://www.phpmyadmin.net/downloads/phpMyAdmin-latest-all-languages.tar.gz "$_pt/p.tgz" &&
    mkdir -p "$_pt/x" && tar -xzf "$_pt/p.tgz" -C "$_pt/x" --strip-components=1 || { rm -rf "$_pt"; return 1; }
  mkdir -p /var/lib/phpmyadmin/tmp
  _rahasia=$(sandi_baru 32)
  cat > "$_pt/x/config.inc.php" <<EOF
<?php
// dibuat oleh vps-lite
\$cfg['blowfish_secret'] = '$_rahasia';
\$cfg['Servers'][1]['auth_type'] = 'cookie';
\$cfg['Servers'][1]['host'] = 'localhost';
\$cfg['TempDir'] = '/var/lib/phpmyadmin/tmp';
\$cfg['DefaultLang'] = '$( [ "$BAHASA" = en ] && echo en || echo id )';
EOF
  rm -rf /var/www/phpmyadmin && mkdir -p /var/www && mv "$_pt/x" /var/www/phpmyadmin
  rm -rf "$_pt"
  akun_mariadb
  unit_php phpmyadmin /var/www/phpmyadmin && nyala phpmyadmin
}

WP=/var/www/wordpress
pasang_wordpress() {
  wajib_port wordpress && wajib_jalan wordpress && php_web && siapkan_unduh && alat_bongkar || return 1
  mariadb_siap || return 1
  if [ ! -f "$WP/wp-includes/version.php" ]; then
    _wt=$(mktemp -d) || return 1
    unduh https://wordpress.org/latest.tar.gz "$_wt/w.tgz" && mkdir -p /var/www && tar -xzf "$_wt/w.tgz" -C /var/www
    _wr=$?; rm -rf "$_wt"; [ "$_wr" = 0 ] || return 1
  fi
  if [ ! -f "$WP/wp-config.php" ]; then
    _wd=$(sandi_baru 24)
    _sock=$(mariadb -N -e 'SELECT @@socket' 2>/dev/null)
    mariadb -e "CREATE DATABASE IF NOT EXISTS wordpress CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
      CREATE USER IF NOT EXISTS 'wordpress'@'localhost' IDENTIFIED BY '$_wd';
      ALTER USER 'wordpress'@'localhost' IDENTIFIED BY '$_wd';
      GRANT ALL PRIVILEGES ON wordpress.* TO 'wordpress'@'localhost'; FLUSH PRIVILEGES;" || return 1
    # Kunci/garam: 8 x 64 karakter acak dari /dev/urandom.
    awk -v db=wordpress -v u=wordpress -v p="$_wd" -v h="localhost${_sock:+:$_sock}" -v garam="$(sandi_baru 512)" '
      /database_name_here/ { sub(/database_name_here/, db) }
      /username_here/ { sub(/username_here/, u) }
      /password_here/ { sub(/password_here/, p) }
      /DB_HOST/ { sub(/localhost/, h) }
      /put your unique phrase here/ { sub(/put your unique phrase here/, substr(garam, n * 64 + 1, 64)); n++ }
      { print }' "$WP/wp-config-sample.php" > "$WP/wp-config.php" || return 1
    chmod 640 "$WP/wp-config.php"
  fi
  unit_php wordpress "$WP" && nyala wordpress || return 1
  # Situs langsung jadi: WP-CLI memasang WordPress dengan akun admin (bila gagal, pasang lewat browser).
  _wc=/usr/local/bin/wp
  [ -x "$_wc" ] || { unduh https://raw.githubusercontent.com/wp-cli/builds/gh-pages/phar/wp-cli.phar "$_wc.baru" && chmod 755 "$_wc.baru" && mv -f "$_wc.baru" "$_wc"; }
  if [ -x "$_wc" ] && ! "$_wc" core is-installed --allow-root --path="$WP" >/dev/null 2>&1; then
    akun wordpress admin
    "$_wc" core install --allow-root --path="$WP" --url="http://$(host_vps):$PORT_APL" --title="WordPress" \
      --admin_user=admin --admin_password="$AKUN_SANDI" --admin_email=admin@example.com --skip-email >/dev/null 2>&1 || { AKUN_USER=""; AKUN_SANDI=""; }
    [ "$BAHASA" = id ] && [ -n "$AKUN_USER" ] && "$_wc" language core install id_ID --activate --allow-root --path="$WP" >/dev/null 2>&1
  elif [ -s "$DIR_APL/.wordpress.sandi" ]; then
    akun wordpress admin
  fi
  return 0
}

pasang_filebrowser() {
  wajib_port filebrowser || return 1
  _xa=$(arsitektur); [ -n "$_xa" ] || return 1
  pasang_biner "https://github.com/filebrowser/filebrowser/releases/latest/download/linux-$_xa-filebrowser.tar.gz" filebrowser filebrowser || return 1
  henti_unit filebrowser
  mkdir -p /var/lib/filebrowser
  _fb="/usr/local/bin/filebrowser -d /var/lib/filebrowser/filebrowser.db"
  akun filebrowser admin
  [ -f /var/lib/filebrowser/filebrowser.db ] || $_fb config init >/dev/null || return 1
  $_fb config set --address 0.0.0.0 --port "$PORT_APL" --root / >/dev/null || return 1
  if $_fb users ls 2>/dev/null | awk '{print $2}' | grep -qx admin; then
    $_fb users update admin --password "$AKUN_SANDI" >/dev/null
  else
    $_fb users add admin "$AKUN_SANDI" --perm.admin >/dev/null
  fi || return 1
  tulis_unit filebrowser "$_fb" && nyala filebrowser
}

pasang_caddy() {
  wajib_port caddy || return 1
  _xa=$(arsitektur); [ -n "$_xa" ] || return 1
  pasang_biner "https://caddyserver.com/api/download?os=linux&arch=$_xa" caddy caddy || return 1
  mkdir -p /etc/caddy /var/www/situs
  [ -f /var/www/situs/index.html ] || printf '<!doctype html><meta charset="utf-8"><title>Caddy</title><h1>Caddy jalan di VPS Lite</h1><p>Isi folder /var/www/situs.</p>\n' > /var/www/situs/index.html
  printf '# dibuat oleh vps-lite\n:%s {\n\troot * /var/www/situs\n\tfile_server\n}\n' "$PORT_APL" > /etc/caddy/Caddyfile
  tulis_unit caddy "/usr/local/bin/caddy run --config /etc/caddy/Caddyfile --adapter caddyfile" "Environment=HOME=/root" \
    "ExecReload=/usr/local/bin/caddy reload --config /etc/caddy/Caddyfile --adapter caddyfile"
  nyala caddy
}

GT=/var/lib/gitea
pasang_gitea() {
  wajib_port gitea || return 1
  command -v git >/dev/null 2>&1 || pasang_pk git || return 1
  _xa=$(arsitektur); [ -n "$_xa" ] || return 1
  siapkan_unduh || return 1
  _tg=$(rilis_terbaru go-gitea/gitea) || return 1
  pasang_biner "https://github.com/go-gitea/gitea/releases/download/$_tg/gitea-${_tg#v}-linux-$_xa" gitea gitea || return 1
  henti_unit gitea
  mkdir -p "$GT/custom/conf" "$GT/data" "$GT/log"
  _ini="$GT/custom/conf/app.ini"
  _url="http://$(host_vps):$PORT_APL/"
  if [ ! -f "$_ini" ]; then
    cat > "$_ini" <<EOF
; dibuat oleh vps-lite
APP_NAME = Gitea
RUN_MODE = prod
WORK_PATH = $GT
[server]
HTTP_ADDR = 0.0.0.0
HTTP_PORT = $PORT_APL
ROOT_URL = $_url
DISABLE_SSH = true
[database]
DB_TYPE = sqlite3
PATH = $GT/data/gitea.db
[repository]
ROOT = $GT/data/repos
[security]
INSTALL_LOCK = true
SECRET_KEY = $(sandi_baru 48)
[service]
DISABLE_REGISTRATION = true
[log]
ROOT_PATH = $GT/log
EOF
  else
    sed -i -E "s|^HTTP_PORT *=.*|HTTP_PORT = $PORT_APL|; s|^ROOT_URL *=.*|ROOT_URL = $_url|" "$_ini"
  fi
  # Gitea menolak jalan sebagai root: pakai pengguna git.
  buat_pengguna git "$GT" || return 1
  chown -R git "$GT"
  _gt() { sebagai git env HOME="$GT" GITEA_WORK_DIR="$GT" /usr/local/bin/gitea "$@"; }
  ( cd "$GT" && _gt migrate -c "$_ini" ) >/dev/null || return 1
  akun gitea vpsadmin
  if ( cd "$GT" && _gt admin user list -c "$_ini" ) 2>/dev/null | awk '{print $2}' | grep -qx vpsadmin; then
    ( cd "$GT" && _gt admin user change-password -c "$_ini" --username vpsadmin --password "$AKUN_SANDI" --must-change-password=false ) >/dev/null
  else
    ( cd "$GT" && _gt admin user create -c "$_ini" --admin --username vpsadmin --password "$AKUN_SANDI" \
      --email vpsadmin@example.com --must-change-password=false ) >/dev/null
  fi || return 1
  tulis_unit gitea "/usr/local/bin/gitea web -c $_ini" "User=git" "WorkingDirectory=$GT" "Environment=GITEA_WORK_DIR=$GT" \
    "Environment=HOME=$GT"
  nyala gitea
}

pasang_pocketbase() {
  wajib_port pocketbase || return 1
  _xa=$(arsitektur); [ -n "$_xa" ] || return 1
  siapkan_unduh || return 1
  _tg=$(rilis_terbaru pocketbase/pocketbase) || return 1
  pasang_biner "https://github.com/pocketbase/pocketbase/releases/download/$_tg/pocketbase_${_tg#v}_linux_$_xa.zip" pocketbase pocketbase || return 1
  henti_unit pocketbase
  mkdir -p /var/lib/pocketbase/pb_data /var/lib/pocketbase/pb_public
  akun pocketbase admin@example.com
  /usr/local/bin/pocketbase superuser upsert admin@example.com "$AKUN_SANDI" --dir /var/lib/pocketbase/pb_data >/dev/null || return 1
  tulis_unit pocketbase "/usr/local/bin/pocketbase serve --http=0.0.0.0:$PORT_APL --dir /var/lib/pocketbase/pb_data --publicDir /var/lib/pocketbase/pb_public" \
    "WorkingDirectory=/var/lib/pocketbase"
  JALUR_APL=/_/
  nyala pocketbase
}

pasang_codeserver() {
  wajib_port codeserver || return 1
  pakai_musl && { gagal_dengan "$(k "code-server butuh glibc: pasang ulang VPS ke Debian atau Ubuntu" "code-server needs glibc: reinstall the VPS with Debian or Ubuntu")"; return 1; }
  _xa=$(arsitektur); [ -n "$_xa" ] || return 1
  siapkan_unduh && alat_bongkar || return 1
  _tg=$(rilis_terbaru coder/code-server) || return 1
  _cv=${_tg#v}
  _ct=$(mktemp -d) || return 1
  unduh "https://github.com/coder/code-server/releases/download/$_tg/code-server-$_cv-linux-$_xa.tar.gz" "$_ct/c.tgz" &&
    rm -rf "/usr/local/lib/code-server-$_cv" && mkdir -p "/usr/local/lib/code-server-$_cv" &&
    tar -xzf "$_ct/c.tgz" -C "/usr/local/lib/code-server-$_cv" --strip-components=1
  _cr=$?; rm -rf "$_ct"; [ "$_cr" = 0 ] || return 1
  ln -sfn "/usr/local/lib/code-server-$_cv" /usr/local/lib/code-server
  ln -sf /usr/local/lib/code-server/bin/code-server /usr/local/bin/code-server
  for _lama in /usr/local/lib/code-server-*; do [ "$_lama" = "/usr/local/lib/code-server-$_cv" ] || rm -rf "$_lama"; done
  akun codeserver ""
  mkdir -p /root/.config/code-server
  ( umask 077; printf 'bind-addr: 0.0.0.0:%s\nauth: password\npassword: %s\ncert: false\n' "$PORT_APL" "$AKUN_SANDI" > /root/.config/code-server/config.yaml )
  tulis_unit codeserver "/usr/local/bin/code-server --config /root/.config/code-server/config.yaml /root" \
    "WorkingDirectory=/root" "Environment=HOME=/root"
  nyala codeserver
}

pasang_jupyter() {
  wajib_port jupyter || return 1
  case "$MGR" in
    apt) pasang_pk python3 python3-venv python3-pip ;; apk) pasang_pk python3 py3-pip ;;
    pacman) pasang_pk python python-pip ;; *) pasang_pk python3 python3-pip ;;
  esac || return 1
  [ -x /opt/jupyter/bin/pip ] || python3 -m venv /opt/jupyter || return 1
  /opt/jupyter/bin/pip install --no-cache-dir -q --upgrade pip >/dev/null 2>&1
  /opt/jupyter/bin/pip install --no-cache-dir jupyterlab || return 1
  akun jupyter token
  mkdir -p /root/.jupyter
  ( umask 077; cat > /root/.jupyter/jupyter_server_config.py <<EOF
# dibuat oleh vps-lite
c.ServerApp.ip = '0.0.0.0'
c.ServerApp.port = $PORT_APL
c.ServerApp.open_browser = False
c.ServerApp.allow_root = True
c.ServerApp.root_dir = '/root'
c.IdentityProvider.token = '$AKUN_SANDI'
EOF
  )
  tulis_unit jupyter "/opt/jupyter/bin/jupyter lab --config=/root/.jupyter/jupyter_server_config.py" \
    "WorkingDirectory=/root" "Environment=HOME=/root"
  nyala jupyter
}

# Modul npm dengan bagian native: di musl sering harus dibangun, siapkan alatnya.
alat_bangun_musl() { pakai_musl || return 0; pasang_pk python3 make g++ >/dev/null 2>&1 || true; }

pasang_n8n() {
  # npm memasang ~2000 paket n8n: di RAM 1 GB prosesnya dibunuh (diuji 2026-12-16).
  wajib_port n8n && wajib_ram n8n 1900 "2 GB" && pastikan_node 24 || return 1
  alat_bangun_musl
  npm install -g --no-audit --no-fund n8n || return 1
  mkdir -p /var/lib/n8n
  _h=$(host_vps)
  tulis_unit n8n "$(bin_npm n8n) start" "WorkingDirectory=/var/lib/n8n" "Environment=HOME=/root" \
    "Environment=N8N_USER_FOLDER=/var/lib/n8n" "Environment=N8N_PORT=$PORT_APL" "Environment=N8N_LISTEN_ADDRESS=0.0.0.0" \
    "Environment=N8N_HOST=$_h" "Environment=N8N_PROTOCOL=http" "Environment=WEBHOOK_URL=http://$_h:$PORT_APL/" \
    "Environment=N8N_SECURE_COOKIE=false" "Environment=N8N_DIAGNOSTICS_ENABLED=false"
  nyala n8n
}

pasang_nodered() {
  wajib_port nodered && pastikan_node 22 || return 1
  alat_bangun_musl
  npm install -g --unsafe-perm --no-audit --no-fund node-red || return 1
  henti_unit nodered
  mkdir -p /var/lib/node-red
  akun nodered admin
  _hash=$(node -e 'const r=require("module").createRequire(process.argv[1]+"/node-red/package.json");console.log(r("bcryptjs").hashSync(process.argv[2],8))' "$(npm root -g)" "$AKUN_SANDI") || return 1
  [ -f /var/lib/node-red/.rahasia ] || ( umask 077; sandi_baru 32 > /var/lib/node-red/.rahasia )
  {
    echo '// dibuat oleh vps-lite'
    echo 'module.exports = {'
    printf '  uiHost: "0.0.0.0", uiPort: %s,\n' "$PORT_APL"
    echo '  flowFile: "flows.json",'
    printf '  credentialSecret: "%s",\n' "$(cat /var/lib/node-red/.rahasia)"
    printf '  adminAuth: { type: "credentials", users: [{ username: "admin", password: "%s", permissions: "*" }] },\n' "$_hash"
    echo '  editorTheme: { projects: { enabled: false } },'
    echo '  logging: { console: { level: "info", metrics: false, audit: false } }'
    echo '};'
  } > /var/lib/node-red/settings.js
  tulis_unit nodered "$(bin_npm node-red) --settings /var/lib/node-red/settings.js --userDir /var/lib/node-red" \
    "WorkingDirectory=/var/lib/node-red" "Environment=HOME=/root"
  nyala nodered
}

pasang_ntfy() {
  wajib_port ntfy || return 1
  _xa=$(arsitektur); [ -n "$_xa" ] || return 1
  siapkan_unduh || return 1
  _tg=$(rilis_terbaru binwiederhier/ntfy) || return 1
  pasang_biner "https://github.com/binwiederhier/ntfy/releases/download/$_tg/ntfy_${_tg#v}_linux_$_xa.tar.gz" ntfy ntfy || return 1
  henti_unit ntfy
  mkdir -p /etc/ntfy /var/lib/ntfy/lampiran
  cat > /etc/ntfy/server.yml <<EOF
# dibuat oleh vps-lite
base-url: "http://$(host_vps):$PORT_APL"
listen-http: ":$PORT_APL"
cache-file: "/var/lib/ntfy/cache.db"
auth-file: "/var/lib/ntfy/user.db"
auth-default-access: "deny-all"
attachment-cache-dir: "/var/lib/ntfy/lampiran"
EOF
  tulis_unit ntfy "/usr/local/bin/ntfy serve --config /etc/ntfy/server.yml"
  nyala ntfy || return 1
  # Berkas pengguna baru dibuat server saat pertama jalan.
  _i=0
  while [ ! -s /var/lib/ntfy/user.db ] && [ "$_i" -lt 30 ]; do sleep 1; _i=$((_i + 1)); done
  akun ntfy admin
  if /usr/local/bin/ntfy user --config /etc/ntfy/server.yml list 2>&1 | grep -q 'user admin'; then
    NTFY_PASSWORD="$AKUN_SANDI" /usr/local/bin/ntfy user --config /etc/ntfy/server.yml change-pass admin
  else
    NTFY_PASSWORD="$AKUN_SANDI" /usr/local/bin/ntfy user --config /etc/ntfy/server.yml add --role=admin admin
  fi >/dev/null || return 1
}

UK=/opt/uptime-kuma
pasang_uptimekuma() {
  wajib_port uptimekuma && pastikan_node 20 || return 1
  command -v git >/dev/null 2>&1 || pasang_pk git || return 1
  alat_bangun_musl
  siapkan_unduh || return 1
  _tg=$(rilis_terbaru louislam/uptime-kuma) || return 1
  henti_unit uptimekuma
  rm -rf "$UK.baru"
  git clone -q --depth 1 -b "$_tg" https://github.com/louislam/uptime-kuma.git "$UK.baru" || return 1
  ( cd "$UK.baru" && npm ci --omit dev --no-audit --no-fund && npm run download-dist ) || { rm -rf "$UK.baru"; return 1; }
  rm -rf "$UK" && mv "$UK.baru" "$UK" || return 1
  mkdir -p /var/lib/uptime-kuma
  tulis_unit uptimekuma "$(command -v node) server/server.js" "WorkingDirectory=$UK" "Environment=HOME=/root" \
    "Environment=UPTIME_KUMA_PORT=$PORT_APL" "Environment=UPTIME_KUMA_HOST=0.0.0.0" "Environment=DATA_DIR=/var/lib/uptime-kuma/"
  nyala uptimekuma
}

pasang_memos() {
  wajib_port memos || return 1
  _xa=$(arsitektur); [ -n "$_xa" ] || return 1
  siapkan_unduh || return 1
  _tg=$(rilis_terbaru usememos/memos) || return 1
  pasang_biner "https://github.com/usememos/memos/releases/download/$_tg/memos_${_tg#v}_linux_$_xa.tar.gz" memos memos || return 1
  mkdir -p /var/lib/memos
  tulis_unit memos "/usr/local/bin/memos" "WorkingDirectory=/var/lib/memos" "Environment=MEMOS_MODE=prod" \
    "Environment=MEMOS_PORT=$PORT_APL" "Environment=MEMOS_DATA=/var/lib/memos"
  nyala memos
}

MC=/opt/minecraft
pasang_minecraft() {
  wajib_port minecraft || return 1
  siapkan_unduh || return 1
  command -v jq >/dev/null 2>&1 || pasang_pk jq || return 1
  # Versi Paper terbaru yang build terakhirnya STABLE.
  _vs=$(ambil https://fill.papermc.io/v3/projects/paper/versions) || return 1
  _mv=""; _mu=""; _mj=21
  for _v in $(printf '%s' "$_vs" | jq -r '.versions[].version.id' | head -n 8); do
    _b=$(ambil "https://fill.papermc.io/v3/projects/paper/versions/$_v/builds/latest") || continue
    [ "$(printf '%s' "$_b" | jq -r '.channel')" = STABLE ] || continue
    _mu=$(printf '%s' "$_b" | jq -r '.downloads."server:default".url')
    _mj=$(printf '%s' "$_vs" | jq -r --arg v "$_v" '.versions[] | select(.version.id == $v) | .version.java.version.minimum // 21')
    _mv=$_v; break
  done
  [ -n "$_mu" ] && [ "$_mu" != null ] || { gagal_dengan "$(k "versi Paper stabil tidak ditemukan" "no stable Paper version found")"; return 1; }
  pastikan_java "$_mj" || { gagal_dengan "$(k "Java $_mj tidak bisa dipasang" "Java $_mj could not be installed")"; return 1; }
  henti_unit minecraft
  mkdir -p "$MC"
  unduh "$_mu" "$MC/paper.jar.baru" && mv -f "$MC/paper.jar.baru" "$MC/paper.jar" || return 1
  [ -f "$MC/eula.txt" ] || printf '# Disetujui saat dipasang dari VPS Lite: https://aka.ms/MinecraftEULA\neula=true\n' > "$MC/eula.txt"
  if [ -f "$MC/server.properties" ]; then
    sed -i -E "s/^server-port=.*/server-port=$PORT_APL/" "$MC/server.properties"
  else
    printf 'server-port=%s\nmotd=Minecraft di VPS Lite\nmax-players=10\n' "$PORT_APL" > "$MC/server.properties"
  fi
  _ram=$(baca_env "$VR/info.env" RAM_MB); _ram=${_ram:-1024}
  _xmx=$((_ram * 3 / 4)); [ "$_xmx" -lt 512 ] && _xmx=512
  tulis_unit minecraft "$(command -v java) -Xms256M -Xmx${_xmx}M -jar paper.jar --nogui" "WorkingDirectory=$MC" "Environment=HOME=/root"
  printf '%s\n' "$_mv" > "$MC/.versi"
  nyala minecraft
}

# pasang_baru ID: jalankan resep (dipanggil cmd_pasang).
pasang_baru() {
  case "$1" in
    java) pasang_java ;; golang) pasang_golang ;; bun) pasang_bun ;; deno) pasang_deno ;; rust) pasang_rust ;;
    pm2) pasang_pm2 ;; composer) pasang_composer ;; postgresql) pasang_postgresql ;; adminer) pasang_adminer ;;
    phpmyadmin) pasang_phpmyadmin ;; wordpress) pasang_wordpress ;; filebrowser) pasang_filebrowser ;; caddy) pasang_caddy ;;
    gitea) pasang_gitea ;; pocketbase) pasang_pocketbase ;; codeserver) pasang_codeserver ;; jupyter) pasang_jupyter ;;
    n8n) pasang_n8n ;; nodered) pasang_nodered ;; ntfy) pasang_ntfy ;; uptimekuma) pasang_uptimekuma ;;
    memos) pasang_memos ;; minecraft) pasang_minecraft ;;
    *) return 1 ;;
  esac
}

# unit_baru ID -> unit layanan aplikasi tambahan (kosong bila tidak punya layanan)
unit_baru() {
  case "$1" in
    java|golang|bun|deno|rust|composer) ;;
    *) case " $APLIKASI_BARU " in *" $1 "*) echo "$1" ;; esac ;;
  esac
}

# terpasang_baru ID: aplikasi tambahan ada di sistem (dipasang di luar panel juga dihitung untuk runtime).
terpasang_baru() {
  grep -qs '"status":"terpasang"' "$DIR_APL/$1.json" && return 0
  case "$1" in
    java) command -v java ;; golang) command -v go ;; bun) command -v bun ;; deno) command -v deno ;;
    rust) command -v cargo ;; composer) command -v composer ;; pm2) command -v pm2 ;;
    *) false ;;
  esac >/dev/null 2>&1
}

hapus_paket_tercatat() {
  _hp=$(cat "$DIR_APL/.$1.paket" 2>/dev/null)
  [ -n "$_hp" ] || return 0
  # shellcheck disable=SC2086
  case "$MGR" in
    apt) DEBIAN_FRONTEND=noninteractive apt-get remove -y $_hp && DEBIAN_FRONTEND=noninteractive apt-get autoremove -y ;;
    apk) apk del $_hp ;;
    dnf) dnf remove -y $_hp ;;
    pacman) pacman -R --noconfirm $_hp ;;
    zypper) zypper -n rm $_hp ;;
  esac
  rm -f "$DIR_APL/.$1.paket"
}

# hapus_baru ID [data]: buang berkas aplikasi tambahan (unit sudah dimatikan oleh cmd_hapus_aplikasi).
hapus_baru() {
  _hd=${2:-}
  case "$1" in
    java|golang|rust|postgresql) hapus_paket_tercatat "$1" ;;
    bun) rm -f /usr/local/bin/bun /usr/local/bin/bunx ;;
    deno) hapus_paket_tercatat deno; rm -f /usr/local/bin/deno ;;
    composer) hapus_paket_tercatat composer; rm -f /usr/local/bin/composer ;;
    pm2) npm rm -g pm2 >/dev/null 2>&1 ;;
    n8n) npm rm -g n8n >/dev/null 2>&1 ;;
    nodered) npm rm -g node-red >/dev/null 2>&1 ;;
    filebrowser|caddy|gitea|pocketbase|ntfy|memos) rm -f "/usr/local/bin/$1" ;;
    codeserver) rm -rf /usr/local/lib/code-server /usr/local/lib/code-server-* /usr/local/bin/code-server ;;
    jupyter) rm -rf /opt/jupyter ;;
    uptimekuma) rm -rf "$UK" ;;
    adminer) rm -rf /var/www/adminer ;;
    phpmyadmin) rm -rf /var/www/phpmyadmin ;;
  esac
  [ "$_hd" = data ] || return 0
  case "$1" in
    pm2) rm -rf /root/.pm2 ;;
    postgresql) rm -rf "$PG_DATA" /root/.pgpass /etc/profile.d/postgresql-vpslite.sh ;;
    phpmyadmin) rm -rf /var/lib/phpmyadmin ;;
    wordpress)
      mariadb -e "DROP DATABASE IF EXISTS wordpress; DROP USER IF EXISTS 'wordpress'@'localhost';" >/dev/null 2>&1
      rm -rf "$WP" ;;
    filebrowser) rm -rf /var/lib/filebrowser ;;
    caddy) rm -rf /etc/caddy /var/www/situs ;;
    gitea) rm -rf "$GT" ;;
    pocketbase) rm -rf /var/lib/pocketbase ;;
    codeserver) rm -rf /root/.config/code-server /root/.local/share/code-server ;;
    jupyter) rm -rf /root/.jupyter ;;
    n8n) rm -rf /var/lib/n8n ;;
    nodered) rm -rf /var/lib/node-red ;;
    ntfy) rm -rf /var/lib/ntfy /etc/ntfy ;;
    uptimekuma) rm -rf /var/lib/uptime-kuma ;;
    memos) rm -rf /var/lib/memos ;;
    minecraft) rm -rf "$MC" ;;
  esac
  rm -f "$DIR_APL/.$1.sandi"
}
