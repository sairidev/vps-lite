package main

import (
	"crypto/sha256"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestJumlahCPU(t *testing.T) {
	cases := []struct {
		max  string
		host int
		mau  int
	}{
		{"max 100000", 16, 16},
		{"200000 100000", 16, 2},
		{"150000 100000", 16, 2},
		{"50000 100000", 16, 1},
		{"900000 100000", 4, 4},
		{"", 8, 8},
	}
	for _, c := range cases {
		if d := jumlahCPU(c.max, c.host); d != c.mau {
			t.Errorf("%q host %d: dapat %d mau %d", c.max, c.host, d, c.mau)
		}
	}
}

func TestMeminfoMengikutiBatasPaket(t *testing.T) {
	m := Memori{TotalKB: 1048576, PakaiKB: 300000, AnonKB: 200000, FileKB: 90000, ShmemKB: 1000}
	s := buatMeminfo(m)
	for _, mau := range []string{"MemTotal:        1048576 kB", "MemFree:          748576 kB", "MemAvailable:     848576 kB", "Cached:            90000 kB", "SwapTotal:             0 kB"} {
		if !strings.Contains(s, mau+"\n") {
			t.Errorf("tidak ada %q di\n%s", mau, s)
		}
	}
}

func TestMeminfoTidakNegatif(t *testing.T) {
	s := buatMeminfo(Memori{TotalKB: 1000, PakaiKB: 5000, AnonKB: 4000})
	if !strings.Contains(s, "MemFree:               0 kB") || !strings.Contains(s, "MemAvailable:          0 kB") {
		t.Fatalf("%s", s)
	}
}

func TestBatasTampilPakaiPaket(t *testing.T) {
	const mb = 1 << 20
	cases := []struct {
		batas        int64
		ok           bool
		paket, pakai int64
		mau          int64
	}{
		{1178 * mb, true, 1024 * mb, 0, 1024 * mb}, // overhead Wings: tampil angka paket
		{512 * mb, true, 1024 * mb, 0, 512 * mb},   // cgroup lebih ketat: ikut cgroup
		{0, false, 1024 * mb, 0, 1024 * mb},        // tanpa batas cgroup
		{1178 * mb, true, 0, 0, 1178 * mb},         // tanpa SERVER_MEMORY
		{0, false, 0, 100 * mb, 200 * mb},
	}
	for _, c := range cases {
		if d := batasTampil(c.batas, c.ok, c.paket, c.pakai); d != c.mau {
			t.Errorf("%+v: dapat %d", c, d/mb)
		}
	}
}

func TestUkuranFolder(t *testing.T) {
	d := t.TempDir()
	luar := t.TempDir()
	os.WriteFile(filepath.Join(d, "a"), make([]byte, 1000), 0o644)
	os.MkdirAll(filepath.Join(d, "sub"), 0o755)
	os.WriteFile(filepath.Join(d, "sub", "b"), make([]byte, 2000), 0o644)
	os.WriteFile(filepath.Join(luar, "besar"), make([]byte, 5000), 0o644)
	if err := os.Symlink(filepath.Join(luar, "besar"), filepath.Join(d, "tautan")); err != nil {
		t.Skip("symlink tidak didukung di sini:", err)
	}
	if n := ukuranFolder(d); n != 3000 {
		t.Fatalf("dapat %d mau 3000", n)
	}
}

func TestDiskKeluarDitulis(t *testing.T) {
	d := t.TempDir()
	os.WriteFile(filepath.Join(d, "isi"), make([]byte, 3<<20), 0o644)
	keluar := filepath.Join(d, "run", "disk-mb")
	rc := jalankanPantau([]string{"--sekali", "--rootfs", filepath.Join(d, "rootfs"), "--keluar", filepath.Join(d, "proc"),
		"--passwd", filepath.Join(d, "akun", "passwd"), "--status", filepath.Join(d, "run", "st"),
		"--cgroup", filepath.Join(d, "cg"), "--disk-akar", d, "--disk-keluar", keluar})
	if rc != 0 {
		t.Fatalf("rc %d", rc)
	}
	b, err := os.ReadFile(keluar)
	if err != nil {
		t.Fatal(err)
	}
	if strings.TrimSpace(string(b)) != "3" {
		t.Fatalf("isi %q mau 3", b)
	}
}

// sandi-dari-panel berisi sha256 hash root yang dipasang panel; bila hash root berubah
// (passwd, chpasswd, vps sandi) berkas itu harus hilang supaya panel tahu sandinya kedaluwarsa.
func TestSandiDariPanelDihapusBilaBerubah(t *testing.T) {
	d := t.TempDir()
	os.MkdirAll(filepath.Join(d, "rootfs", "etc"), 0o755)
	os.MkdirAll(filepath.Join(d, "run"), 0o755)
	shadow := filepath.Join(d, "rootfs", "etc", "shadow")
	tanda := filepath.Join(d, "run", "sandi-dari-panel")
	jalan := func() {
		rc := jalankanPantau([]string{"--sekali", "--rootfs", filepath.Join(d, "rootfs"), "--keluar", filepath.Join(d, "proc"),
			"--passwd", filepath.Join(d, "akun", "passwd"), "--status", filepath.Join(d, "run", "st"),
			"--cgroup", filepath.Join(d, "cg"), "--sandi-panel", tanda})
		if rc != 0 {
			t.Fatalf("rc %d", rc)
		}
	}
	hashA := "$6$garamA$hashsatu"
	os.WriteFile(shadow, []byte("root:"+hashA+":19000:0:99999:7:::\nbin:*:19000::::::\n"), 0o640)
	os.WriteFile(tanda, []byte(fmt.Sprintf("%x\n", sha256.Sum256([]byte(hashA)))), 0o644)
	jalan()
	if _, err := os.Stat(tanda); err != nil {
		t.Fatalf("hash sama, tanda tidak boleh hilang: %v", err)
	}
	os.WriteFile(shadow, []byte("root:$y$j9T$garamB$hashdua:19001:0:99999:7:::\n"), 0o640)
	jalan()
	if _, err := os.Stat(tanda); !os.IsNotExist(err) {
		t.Fatalf("hash berubah, tanda harus hilang (err %v)", err)
	}
}

func TestBuatOnline(t *testing.T) {
	if buatOnline(1) != "0\n" || buatOnline(4) != "0-3\n" || buatOnline(0) != "0\n" {
		t.Fatal(buatOnline(1), buatOnline(4))
	}
}

func TestStatHanyaNCPU(t *testing.T) {
	host := "cpu  1 2 3 4 5 6 7 8 0 0\ncpu0 1 1 1 1 1 1 1 1 0 0\ncpu1 1 1 1 1 1 1 1 1 0 0\ncpu2 1 1 1 1 1 1 1 1 0 0\nintr 5\nbtime 1700000000\nprocesses 9\n"
	s := buatStat(host, 2, StatCPU{UserJ: 100, SistemJ: 50, IdleJ: 1000})
	baris := strings.Split(strings.TrimSpace(s), "\n")
	if baris[0] != "cpu  100 0 50 1000 0 0 0 0 0 0" {
		t.Errorf("baris cpu: %q", baris[0])
	}
	if baris[1] != "cpu0 50 0 25 500 0 0 0 0 0 0" || baris[2] != "cpu1 50 0 25 500 0 0 0 0 0 0" {
		t.Errorf("per cpu: %q %q", baris[1], baris[2])
	}
	if strings.Contains(s, "cpu2") || !strings.Contains(s, "btime 1700000000\n") || !strings.Contains(s, "intr 5\n") {
		t.Errorf("sisa salah:\n%s", s)
	}
}

func TestCpuinfoDipotong(t *testing.T) {
	host := "processor\t: 0\nmodel name\t: X\n\nprocessor\t: 1\nmodel name\t: X\n\nprocessor\t: 2\nmodel name\t: X\n\n"
	s := buatCpuinfo(host, 2)
	if strings.Count(s, "processor") != 2 || strings.Contains(s, ": 2\n") {
		t.Fatalf("%q", s)
	}
}

func TestHashRootDariShadow(t *testing.T) {
	cases := []struct {
		shadow string
		hash   string
		ok     bool
	}{
		{"root:$6$abc$def:19000:0:99999:7:::\nbin:*:1::::::\n", "$6$abc$def", true},
		{"root:$y$j9T$abc$def:19000::::::\n", "", false},
		{"root:*:19000::::::\n", "", false},
		{"root::19000::::::\n", "", false},
		{"daemon:*:1::::::\n", "", false},
		{"root:$2b$10$abcdefghijklmnopqrstuu:1::::::\n", "$2b$10$abcdefghijklmnopqrstuu", true},
	}
	for _, c := range cases {
		h, ok := hashRoot(c.shadow)
		if h != c.hash || ok != c.ok {
			t.Errorf("%q: dapat %q %v", c.shadow, h, ok)
		}
	}
}

func TestBarisPasswd(t *testing.T) {
	s := barisPasswd("$6$a$b", 988, 988, "/home/container/rootfs/root", "/usr/local/bin/vps-masuk")
	if s != "root:$6$a$b:988:988:VPS Lite:/home/container/rootfs/root:/usr/local/bin/vps-masuk\n" {
		t.Fatalf("%q", s)
	}
}
