package main

import (
	"bufio"
	"flag"
	"fmt"
	"io"
	"os"
	"os/exec"
	"os/signal"
	"strconv"
	"strings"
	"syscall"
	"time"
)

type Tmux struct {
	socket, conf, sesi string
}

func (t Tmux) jalan(args ...string) (string, error) {
	semua := append([]string{"-S", t.socket, "-f", t.conf}, args...)
	c := exec.Command("tmux", semua...)
	// Shell login uid server = vps-masuk; tmux butuh shell biasa untuk "-c PERINTAH".
	c.Env = append(os.Environ(), "SHELL=/bin/sh")
	b, err := c.CombinedOutput()
	return string(b), err
}

func (t Tmux) ada() bool {
	_, err := t.jalan("has-session", "-t", t.sesi)
	return err == nil
}

func (t Tmux) buat(w, h int, perintah []string, fifo string) error {
	args := []string{"new-session", "-d", "-s", t.sesi, "-x", strconv.Itoa(w), "-y", strconv.Itoa(h), "--"}
	if out, err := t.jalan(append(args, perintah...)...); err != nil {
		return fmt.Errorf("%v: %s", err, strings.TrimSpace(out))
	}
	if out, err := t.jalan("pipe-pane", "-O", "-t", t.sesi, "exec cat >> '"+fifo+"'"); err != nil {
		return fmt.Errorf("pipe-pane: %v: %s", err, strings.TrimSpace(out))
	}
	return nil
}

func (t Tmux) kirimTeks(s string) error {
	if s == "" {
		return nil
	}
	_, err := t.jalan("send-keys", "-t", t.sesi, "-l", "--", s)
	return err
}

func (t Tmux) kirimTombol(ks []Kunci) error {
	var nama []string
	kirimNama := func() error {
		if len(nama) == 0 {
			return nil
		}
		_, err := t.jalan(append([]string{"send-keys", "-t", t.sesi}, nama...)...)
		nama = nama[:0]
		return err
	}
	for _, k := range ks {
		if k.Literal {
			if err := kirimNama(); err != nil {
				return err
			}
			if err := t.kirimTeks(k.Nama); err != nil {
				return err
			}
			continue
		}
		nama = append(nama, k.Nama)
	}
	return kirimNama()
}

func (t Tmux) tangkap() (string, error) {
	return t.jalan("capture-pane", "-p", "-e", "-t", t.sesi)
}

func (t Tmux) ubahUkuran(w, h int) error {
	_, err := t.jalan("resize-window", "-t", t.sesi, "-x", strconv.Itoa(w), "-y", strconv.Itoa(h))
	return err
}

func (t Tmux) tutup() { t.jalan("kill-session", "-t", t.sesi) }

func jalankanKonsol(args []string) int {
	fs := flag.NewFlagSet("konsol", flag.ExitOnError)
	socket := fs.String("socket", "/tmp/vpslite/tmux.sock", "soket tmux")
	conf := fs.String("conf", "/opt/vpslite/tmux.conf", "konfigurasi tmux")
	fifo := fs.String("fifo", "/tmp/vpslite/layar.fifo", "FIFO keluaran shell")
	info := fs.String("info", "", "berkas info akses")
	bahasa := fs.String("bahasa", "id", "id|en")
	lebar := fs.Int("lebar", 80, "lebar layar")
	tinggi := fs.Int("tinggi", 24, "tinggi layar")
	fs.Parse(args)
	perintah := fs.Args()
	if len(perintah) == 0 {
		fmt.Fprintln(os.Stderr, "konsol: perintah shell kosong")
		return 2
	}
	tm := Tmux{socket: *socket, conf: *conf, sesi: "vps"}
	w, h := *lebar, *tinggi
	keluar := bufio.NewWriterSize(os.Stdout, 64<<10)
	var p Perakit
	cetak := func(baris ...string) {
		for _, b := range baris {
			keluar.WriteString(b)
			keluar.WriteString("\n")
		}
		keluar.Flush()
	}
	pesan := func(s string) {
		cetak("\x1b[36m" + s + "\x1b[0m")
		p.Lepas()
	}

	fd, err := os.OpenFile(*fifo, os.O_RDWR, 0)
	if err != nil {
		fmt.Fprintln(os.Stderr, "konsol:", err)
		return 1
	}
	buka := func() {
		if err := tm.buat(w, h, perintah, *fifo); err != nil {
			pesan(tr(*bahasa, "gagal-shell") + err.Error())
		}
	}
	buka()

	chMasuk := make(chan string, 16)
	go func() {
		sc := bufio.NewScanner(os.Stdin)
		sc.Buffer(make([]byte, 64<<10), 64<<10)
		for sc.Scan() {
			chMasuk <- sc.Text()
		}
		// stdin tertutup: jangan keluar, shell tetap jalan.
	}()
	chData := make(chan []byte, 64)
	go func() {
		buf := make([]byte, 32<<10)
		for {
			n, err := fd.Read(buf)
			if n > 0 {
				chData <- append([]byte(nil), buf[:n]...)
			}
			if err != nil && err != io.EOF {
				time.Sleep(200 * time.Millisecond)
			}
		}
	}()
	sig := make(chan os.Signal, 1)
	signal.Notify(sig, syscall.SIGINT, syscall.SIGTERM)

	diam := time.NewTimer(time.Hour)
	gambarT := time.NewTimer(time.Hour)
	cek := time.NewTicker(2 * time.Second)
	defer cek.Stop()
	var gambarTertunda bool
	var gambarTerakhir time.Time
	var layarTerakhir string

	gambar := func() {
		s, err := tm.tangkap()
		if err != nil || s == layarTerakhir {
			return
		}
		layarTerakhir = s
		gambarTerakhir = time.Now()
		rows := strings.Split(strings.TrimRight(s, "\n"), "\n")
		for len(rows) < h {
			rows = append(rows, "")
		}
		if len(rows) > h {
			rows = rows[:h]
		}
		out := make([]string, len(rows))
		for i, r := range rows {
			out[i] = r + "\x1b[0m\x1b[K"
		}
		out[0] = "\x1b[H" + out[0]
		out[len(out)-1] += "\x1b[J"
		cetak(out...)
	}
	jadwalGambar := func() {
		if gambarTertunda {
			return
		}
		gambarTertunda = true
		tunda := 120 * time.Millisecond
		if sisa := 300*time.Millisecond - time.Since(gambarTerakhir); sisa > tunda {
			tunda = sisa
		}
		gambarT.Reset(tunda)
	}

	for {
		select {
		case <-sig:
			keluar.Flush()
			return 0
		case l := <-chMasuk:
			a := Urai(l)
			switch a.Jenis {
			case AksiBaris:
				tm.kirimTeks(a.Teks)
				tm.kirimTombol([]Kunci{{Nama: "Enter"}})
			case AksiKetik:
				tm.kirimTeks(a.Teks)
			case AksiTombol:
				tm.kirimTombol(a.Tombol)
			case AksiLayar:
				s, _ := tm.tangkap()
				rows := strings.Split(strings.TrimRight(s, "\n"), "\n")
				for len(rows) > 0 && strings.TrimSpace(rows[len(rows)-1]) == "" {
					rows = rows[:len(rows)-1]
				}
				pesan(fmt.Sprintf(tr(*bahasa, "layar"), w, h))
				cetak(rows...)
				pesan(tr(*bahasa, "layar-akhir"))
			case AksiUkuran:
				w, h = a.Lebar, a.Tinggi
				tm.ubahUkuran(w, h)
				layarTerakhir = ""
				pesan(fmt.Sprintf(tr(*bahasa, "ukuran"), w, h))
			case AksiBantuan:
				for _, b := range strings.Split(tr(*bahasa, "bantuan"), "\n") {
					pesan(b)
				}
			case AksiInfo:
				isi, err := os.ReadFile(*info)
				if err != nil || *info == "" {
					pesan(tr(*bahasa, "tanpa-info"))
					break
				}
				for _, b := range strings.Split(strings.TrimRight(string(isi), "\n"), "\n") {
					pesan(b)
				}
			case AksiShellBaru:
				tm.tutup()
			case AksiSalah:
				pesan(fmt.Sprintf(tr(*bahasa, "salah"), a.Teks))
			}
		case d := <-chData:
			cetak(p.Tulis(d)...)
			if p.Alt() {
				jadwalGambar()
			} else {
				diam.Reset(250 * time.Millisecond)
			}
		case <-diam.C:
			cetak(p.Diam()...)
		case <-gambarT.C:
			gambarTertunda = false
			if p.Alt() {
				gambar()
			}
		case <-cek.C:
			if !tm.ada() {
				p = Perakit{}
				layarTerakhir = ""
				pesan(tr(*bahasa, "shell-baru"))
				buka()
			}
		}
	}
}
