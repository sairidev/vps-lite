# Daftar distro VPS Lite. Di-source oleh lib.sh.
# shellcheck shell=bash

DISTRO_SEMUA=(debian-13 debian-12 ubuntu-26.04 ubuntu-24.04 ubuntu-22.04 alpine-3.23 alpine-3.22
              almalinux-10 almalinux-9 rocky-10 rocky-9 fedora-44 fedora-43 arch kali opensuse-tumbleweed)

# kenali_distro KUNCI -> LXC_DIST LXC_REL NAMA_DISTRO
kenali_distro() {
  case "$1" in
    debian-13)           LXC_DIST=debian;     LXC_REL=trixie;     NAMA_DISTRO="Debian 13" ;;
    debian-12)           LXC_DIST=debian;     LXC_REL=bookworm;   NAMA_DISTRO="Debian 12" ;;
    ubuntu-26.04)        LXC_DIST=ubuntu;     LXC_REL=resolute;   NAMA_DISTRO="Ubuntu 26.04" ;;
    ubuntu-24.04)        LXC_DIST=ubuntu;     LXC_REL=noble;      NAMA_DISTRO="Ubuntu 24.04" ;;
    ubuntu-22.04)        LXC_DIST=ubuntu;     LXC_REL=jammy;      NAMA_DISTRO="Ubuntu 22.04" ;;
    alpine-3.23)         LXC_DIST=alpine;     LXC_REL=3.23;       NAMA_DISTRO="Alpine 3.23" ;;
    alpine-3.22)         LXC_DIST=alpine;     LXC_REL=3.22;       NAMA_DISTRO="Alpine 3.22" ;;
    almalinux-10)        LXC_DIST=almalinux;  LXC_REL=10;         NAMA_DISTRO="AlmaLinux 10" ;;
    almalinux-9)         LXC_DIST=almalinux;  LXC_REL=9;          NAMA_DISTRO="AlmaLinux 9" ;;
    rocky-10)            LXC_DIST=rockylinux; LXC_REL=10;         NAMA_DISTRO="Rocky Linux 10" ;;
    rocky-9)             LXC_DIST=rockylinux; LXC_REL=9;          NAMA_DISTRO="Rocky Linux 9" ;;
    fedora-44)           LXC_DIST=fedora;     LXC_REL=44;         NAMA_DISTRO="Fedora 44" ;;
    fedora-43)           LXC_DIST=fedora;     LXC_REL=43;         NAMA_DISTRO="Fedora 43" ;;
    arch)                LXC_DIST=archlinux;  LXC_REL=current;    NAMA_DISTRO="Arch Linux" ;;
    kali)                LXC_DIST=kali;       LXC_REL=current;    NAMA_DISTRO="Kali Linux" ;;
    opensuse-tumbleweed) LXC_DIST=opensuse;   LXC_REL=tumbleweed; NAMA_DISTRO="openSUSE Tumbleweed" ;;
    *) return 1 ;;
  esac
}
