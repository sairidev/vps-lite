package main

import (
	"crypto/sha256"
	"flag"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"runtime"
	"strconv"
	"strings"
	"sync/atomic"
	"time"
)

func bacaTeks(p string) string {
	b, err := os.ReadFile(p)
	if err != nil {
		return ""
	}
	return strings.TrimSpace(string(b))
}

func bacaAngka(p string) (int64, bool) {
	s := bacaTeks(p)
	if s == "" || s == "max" {
		return 0, false
	}
	v, err := strconv.ParseInt(s, 10, 64)
	return v, err == nil
}

// nilaiKunci membaca berkas "kunci nilai" (memory.stat, cpu.stat).
func nilaiKunci(p string) map[string]int64 {
	m := map[string]int64{}
	for _, l := range strings.Split(bacaTeks(p), "\n") {
		f := strings.Fields(l)
		if len(f) == 2 {
			if v, err := strconv.ParseInt(f[1], 10, 64); err == nil {
				m[f[0]] = v
			}
		}
	}
	return m
}

type cgroup struct {
	akar     string
	v2       bool
	cadangan int64 // batas RAM (byte) bila cgroup tidak membatasi
}

func (c cgroup) memori() Memori {
	var batas, pakai int64
	var ok bool
	var st map[string]int64
	var m Memori
	if c.v2 {
		batas, ok = bacaAngka(filepath.Join(c.akar, "memory.max"))
		pakai, _ = bacaAngka(filepath.Join(c.akar, "memory.current"))
		st = nilaiKunci(filepath.Join(c.akar, "memory.stat"))
		m.AnonKB, m.FileKB, m.ShmemKB = st["anon"]/1024, st["file"]/1024, st["shmem"]/1024
		if sw, ok := bacaAngka(filepath.Join(c.akar, "memory.swap.max")); ok {
			m.SwapTotalKB = sw / 1024
			v, _ := bacaAngka(filepath.Join(c.akar, "memory.swap.current"))
			m.SwapPakaiKB = v / 1024
		}
	} else {
		d := filepath.Join(c.akar, "memory")
		batas, ok = bacaAngka(filepath.Join(d, "memory.limit_in_bytes"))
		if ok && batas > 1<<60 {
			ok = false
		}
		pakai, _ = bacaAngka(filepath.Join(d, "memory.usage_in_bytes"))
		st = nilaiKunci(filepath.Join(d, "memory.stat"))
		m.AnonKB, m.FileKB, m.ShmemKB = st["total_rss"]/1024, st["total_cache"]/1024, st["total_shmem"]/1024
	}
	m.TotalKB = batasTampil(batas, ok, c.cadangan, pakai) / 1024
	m.PakaiKB = pakai / 1024
	if m.PakaiKB > m.TotalKB {
		m.PakaiKB = m.TotalKB
	}
	return m
}

// batasTampil memilih RAM yang ditampilkan (byte). RAM paket (SERVER_MEMORY) menang bila
// cgroup lebih longgar: Wings memberi batas cgroup sedikit di atas paket (overhead), dan
// pelanggan harus melihat angka paketnya, bukan angka itu.
func batasTampil(batas int64, ok bool, paket, pakai int64) int64 {
	if paket > 0 && (!ok || batas > paket) {
		batas = paket
	}
	if batas <= 0 {
		batas = pakai * 2
	}
	return batas
}

// ukuranFolder menjumlah ukuran berkas biasa di bawah akar (byte). Symlink tidak diikuti,
// galat izin dilewati. Dipakai untuk "disk terpakai" (yang dihitung Wings = seluruh folder server).
func ukuranFolder(akar string) int64 {
	var n int64
	filepath.WalkDir(akar, func(_ string, d fs.DirEntry, err error) error {
		if err != nil || !d.Type().IsRegular() {
			return nil
		}
		if fi, e := d.Info(); e == nil {
			n += fi.Size()
		}
		return nil
	})
	return n
}

// buatOnline mengisi /sys/devices/system/cpu/online palsu: dibaca glibc (sysconf
// _SC_NPROCESSORS_ONLN, dipakai Python os.cpu_count, make, dsb).
func buatOnline(n int) string {
	if n <= 1 {
		return "0\n"
	}
	return fmt.Sprintf("0-%d\n", n-1)
}

// cpu mengembalikan jumlah CPU paket dan waktu pakai (mikrodetik) user/sistem.
func (c cgroup) cpu(host int) (n int, user, sistem int64) {
	if c.v2 {
		n = jumlahCPU(bacaTeks(filepath.Join(c.akar, "cpu.max")), host)
		st := nilaiKunci(filepath.Join(c.akar, "cpu.stat"))
		return n, st["user_usec"], st["system_usec"]
	}
	q, ok1 := bacaAngka(filepath.Join(c.akar, "cpu", "cpu.cfs_quota_us"))
	per, ok2 := bacaAngka(filepath.Join(c.akar, "cpu", "cpu.cfs_period_us"))
	n = host
	if ok1 && ok2 && q > 0 {
		n = jumlahCPU(fmt.Sprintf("%d %d", q, per), host)
	}
	st := nilaiKunci(filepath.Join(c.akar, "cpuacct", "cpuacct.stat")) // dalam jiffy
	return n, st["user"] * 10000, st["system"] * 10000
}

// tulisAtomik menulis lewat berkas sementara lalu rename, supaya pembaca tidak melihat setengah isi.
func tulisAtomik(p, isi string, mode os.FileMode) error {
	tmp := p + ".baru"
	if err := os.WriteFile(tmp, []byte(isi), mode); err != nil {
		return err
	}
	return os.Rename(tmp, p)
}

func jalankanPantau(args []string) int {
	fl := flag.NewFlagSet("pantau", flag.ExitOnError)
	rootfs := fl.String("rootfs", "/home/container/rootfs", "akar sistem VPS")
	keluar := fl.String("keluar", "/home/container/.vpslite/proc", "folder berkas /proc palsu")
	passwd := fl.String("passwd", "/home/container/.vpslite/akun/passwd", "berkas passwd untuk Dropbear")
	status := fl.String("status", "/home/container/.vpslite/run/sandi-status", "status sinkron sandi")
	cg := fl.String("cgroup", "/sys/fs/cgroup", "akar cgroup")
	memMB := fl.Int64("memori-mb", 0, "RAM paket (MB) bila cgroup tak membatasi")
	sandi := fl.Bool("sandi", true, "izinkan masuk SSH dengan sandi")
	shell := fl.String("shell", "/usr/local/bin/vps-masuk", "shell masuk")
	sekali := fl.Bool("sekali", false, "jalan sekali lalu keluar")
	diskAkar := fl.String("disk-akar", "/home/container", "folder yang dihitung sebagai disk terpakai")
	diskKeluar := fl.String("disk-keluar", "", "berkas angka MB disk terpakai (kosong = mati)")
	sandiPanel := fl.String("sandi-panel", "/home/container/.vpslite/run/sandi-dari-panel", "tanda sandi root dari panel (sha256 hash), dihapus bila hash root berubah")
	fl.Parse(args)

	if err := os.MkdirAll(*keluar, 0o755); err != nil {
		fmt.Fprintln(os.Stderr, "pantau:", err)
		return 1
	}
	os.MkdirAll(filepath.Dir(*passwd), 0o755)
	os.MkdirAll(filepath.Dir(*status), 0o755)
	c := cgroup{akar: *cg, cadangan: *memMB << 20}
	_, err := os.Stat(filepath.Join(*cg, "cgroup.controllers"))
	c.v2 = err == nil
	host := runtime.NumCPU()
	uid, gid := os.Getuid(), os.Getgid()
	home := filepath.Join(*rootfs, "root")
	shadow := filepath.Join(*rootfs, "etc", "shadow")

	n, u0, s0 := c.cpu(host)
	t0 := time.Now()
	var idleTerakhir int64
	cpuinfoDitulis := false
	var shadowWaktu time.Time
	var shadowUkuran int64 = -1
	passwdTerakhir := bacaTeks(*passwd)

	sinkronSandi := func() {
		fi, err := os.Stat(shadow)
		if err == nil && fi.ModTime().Equal(shadowWaktu) && fi.Size() == shadowUkuran && passwdTerakhir != "" {
			return
		}
		if err == nil {
			shadowWaktu, shadowUkuran = fi.ModTime(), fi.Size()
		}
		isiShadow := bacaTeks(shadow) + "\n"
		if t := strings.TrimSpace(bacaTeks(*sandiPanel)); t != "" && t != fmt.Sprintf("%x", sha256.Sum256([]byte(fieldHashRoot(isiShadow)))) {
			os.Remove(*sandiPanel)
		}
		hash, ok := hashRoot(isiShadow)
		st := "ok"
		switch {
		case !*sandi:
			hash, st = "*", "mati"
		case !ok:
			st = "tidak-didukung"
			if passwdTerakhir != "" {
				tulisAtomik(*status, st+"\n", 0o644)
				return // pertahankan sandi lama
			}
			hash = "*"
		}
		isi := barisPasswd(hash, uid, gid, home, *shell)
		if strings.TrimSpace(isi) != passwdTerakhir {
			if tulisAtomik(*passwd, isi, 0o644) == nil {
				passwdTerakhir = strings.TrimSpace(isi)
			}
		}
		tulisAtomik(*status, st+"\n", 0o644)
	}

	hitungDisk := func() {
		if *diskKeluar == "" {
			return
		}
		os.MkdirAll(filepath.Dir(*diskKeluar), 0o755)
		tulisAtomik(*diskKeluar, fmt.Sprintf("%d\n", ukuranFolder(*diskAkar)>>20), 0o644)
	}
	if *sekali {
		hitungDisk()
	}
	var diskJalan atomic.Bool

	putaran := 0
	for {
		// Disk dihitung di latar tiap 120 detik (putaran pertama langsung) supaya /proc palsu tetap segar.
		if !*sekali && putaran%120 == 0 && diskJalan.CompareAndSwap(false, true) {
			go func() { defer diskJalan.Store(false); hitungDisk() }()
		}
		tulisAtomik(filepath.Join(*keluar, "meminfo"), buatMeminfo(c.memori()), 0o644)
		nn, u, s := c.cpu(host)
		if nn > 0 {
			n = nn
		}
		uJ, sJ := u/10000, s/10000
		pakaiJ := (u - u0 + s - s0) / 10000
		idle := int64(n)*int64(time.Since(t0)/(10*time.Millisecond)) - pakaiJ
		if idle < idleTerakhir {
			idle = idleTerakhir
		}
		idleTerakhir = idle
		tulisAtomik(filepath.Join(*keluar, "stat"), buatStat(bacaTeks("/proc/stat"), n, StatCPU{uJ, sJ, idle}), 0o644)
		if !cpuinfoDitulis {
			if h := bacaTeks("/proc/cpuinfo"); h != "" {
				tulisAtomik(filepath.Join(*keluar, "cpuinfo"), buatCpuinfo(h, n), 0o644)
				tulisAtomik(filepath.Join(*keluar, "cpu-online"), buatOnline(n), 0o644)
				cpuinfoDitulis = true
			}
		}
		if putaran%2 == 0 {
			sinkronSandi()
		}
		if *sekali {
			return 0
		}
		putaran++
		time.Sleep(time.Second)
	}
}
