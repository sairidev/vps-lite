package main

import (
	"fmt"
	"strconv"
	"strings"
)

// Fungsi murni untuk berkas /proc palsu (supaya free/htop menampilkan paket, bukan host)
// dan untuk berkas passwd Dropbear (diambil dari /etc/shadow milik VPS).

type Memori struct {
	TotalKB, PakaiKB, AnonKB, FileKB, ShmemKB int64
	SwapTotalKB, SwapPakaiKB                 int64
}

type StatCPU struct {
	UserJ, SistemJ, IdleJ int64 // dalam jiffy (1/100 detik)
}

func jumlahCPU(cpuMax string, host int) int {
	f := strings.Fields(cpuMax)
	if len(f) != 2 || f[0] == "max" {
		return host
	}
	kuota, e1 := strconv.ParseInt(f[0], 10, 64)
	periode, e2 := strconv.ParseInt(f[1], 10, 64)
	if e1 != nil || e2 != nil || periode <= 0 || kuota <= 0 {
		return host
	}
	n := int((kuota + periode - 1) / periode)
	if n < 1 {
		n = 1
	}
	if host > 0 && n > host {
		n = host
	}
	return n
}

func positif(v int64) int64 {
	if v < 0 {
		return 0
	}
	return v
}

func buatMeminfo(m Memori) string {
	bebas := positif(m.TotalKB - m.PakaiKB)
	tersedia := positif(m.TotalKB - m.AnonKB)
	if tersedia > m.TotalKB {
		tersedia = m.TotalKB
	}
	var b strings.Builder
	tulis := func(nama string, v int64) { fmt.Fprintf(&b, "%-16s%8d kB\n", nama+":", v) }
	tulis("MemTotal", m.TotalKB)
	tulis("MemFree", bebas)
	tulis("MemAvailable", tersedia)
	tulis("Buffers", 0)
	tulis("Cached", m.FileKB)
	tulis("SwapCached", 0)
	tulis("Active", m.AnonKB)
	tulis("Inactive", m.FileKB)
	tulis("SwapTotal", m.SwapTotalKB)
	tulis("SwapFree", positif(m.SwapTotalKB-m.SwapPakaiKB))
	tulis("Shmem", m.ShmemKB)
	tulis("SReclaimable", 0)
	return b.String()
}

func barisCPU(nama string, s StatCPU) string {
	return fmt.Sprintf("%s %d 0 %d %d 0 0 0 0 0 0", nama, s.UserJ, s.SistemJ, s.IdleJ)
}

// buatStat mengganti baris cpu di /proc/stat host dengan n CPU milik container.
func buatStat(host string, n int, s StatCPU) string {
	if n < 1 {
		n = 1
	}
	var b strings.Builder
	b.WriteString(barisCPU("cpu ", s) + "\n")
	per := StatCPU{s.UserJ / int64(n), s.SistemJ / int64(n), s.IdleJ / int64(n)}
	for i := 0; i < n; i++ {
		b.WriteString(barisCPU("cpu"+strconv.Itoa(i), per) + "\n")
	}
	for _, l := range strings.Split(host, "\n") {
		if l == "" || strings.HasPrefix(l, "cpu") {
			continue
		}
		b.WriteString(l + "\n")
	}
	return b.String()
}

func buatCpuinfo(host string, n int) string {
	blok := strings.Split(strings.TrimRight(host, "\n"), "\n\n")
	if n < len(blok) {
		blok = blok[:n]
	}
	return strings.Join(blok, "\n\n") + "\n\n"
}

// hashRoot mengambil hash sandi root dari isi /etc/shadow, hanya jenis yang dipahami musl.
func hashRoot(shadow string) (string, bool) {
	for _, l := range strings.Split(shadow, "\n") {
		f := strings.Split(l, ":")
		if len(f) < 2 || f[0] != "root" {
			continue
		}
		h := f[1]
		for _, aw := range []string{"$1$", "$5$", "$6$", "$2a$", "$2b$", "$2y$"} {
			if strings.HasPrefix(h, aw) {
				return h, true
			}
		}
		return "", false
	}
	return "", false
}

// fieldHashRoot: kolom sandi baris root di /etc/shadow apa adanya (jenis apa pun), "" bila tidak ada.
func fieldHashRoot(shadow string) string {
	for _, l := range strings.Split(shadow, "\n") {
		if f := strings.Split(strings.TrimRight(l, "\r"), ":"); len(f) >= 2 && f[0] == "root" {
			return f[1]
		}
	}
	return ""
}

func barisPasswd(hash string, uid, gid int, home, shell string) string {
	return fmt.Sprintf("root:%s:%d:%d:VPS Lite:%s:%s\n", hash, uid, gid, home, shell)
}
