package main

import (
	"reflect"
	"testing"
)

func TestBarisUtuhLangsungKeluar(t *testing.T) {
	var p Perakit
	out := p.Tulis([]byte("satu\r\ndua\n"))
	if !reflect.DeepEqual(out, []string{"satu", "dua"}) {
		t.Fatalf("dapat %q", out)
	}
}

func TestBarisSetengahDitahanSampaiDiam(t *testing.T) {
	var p Perakit
	if out := p.Tulis([]byte("root@vps:~# ")); len(out) != 0 {
		t.Fatalf("harus ditahan, dapat %q", out)
	}
	if out := p.Diam(); !reflect.DeepEqual(out, []string{"root@vps:~# "}) {
		t.Fatalf("diam: %q", out)
	}
	// Diam lagi tanpa perubahan: tidak mengulang.
	if out := p.Diam(); len(out) != 0 {
		t.Fatalf("diam kedua: %q", out)
	}
}

func TestBarisYangSudahTampilDiganti(t *testing.T) {
	var p Perakit
	p.Tulis([]byte("root@vps:~# "))
	p.Diam()
	out := p.Tulis([]byte("ls\r\nberkas\r\n"))
	mau := []string{naik + "root@vps:~# ls", "berkas"}
	if !reflect.DeepEqual(out, mau) {
		t.Fatalf("dapat %q", out)
	}
}

func TestLepasSesudahPesanMembuatBarisBaru(t *testing.T) {
	var p Perakit
	p.Tulis([]byte("root@vps:~# "))
	p.Diam()
	p.Lepas() // ada pesan egg yang dicetak di bawah prompt
	out := p.Tulis([]byte("ls\n"))
	if !reflect.DeepEqual(out, []string{"root@vps:~# ls"}) {
		t.Fatalf("dapat %q", out)
	}
}

func TestLayarAlternatifDibuang(t *testing.T) {
	var p Perakit
	out := p.Tulis([]byte("htop\r\n\x1b[?1049h\x1b[Hsampah layar\r\nlagi"))
	if !reflect.DeepEqual(out, []string{"htop"}) || !p.Alt() {
		t.Fatalf("masuk alt: %q alt=%v", out, p.Alt())
	}
	out = p.Tulis([]byte("\x1b[?1049l\rroot@vps:~# "))
	if p.Alt() || len(out) != 0 {
		t.Fatalf("keluar alt: %q alt=%v", out, p.Alt())
	}
	if out := p.Diam(); !reflect.DeepEqual(out, []string{"\rroot@vps:~# "}) {
		t.Fatalf("prompt sesudah alt: %q", out)
	}
}

func TestPenandaAltTerpotong(t *testing.T) {
	var p Perakit
	p.Tulis([]byte("a\n\x1b[?10"))
	if p.Alt() {
		t.Fatal("belum lengkap")
	}
	p.Tulis([]byte("49hxx"))
	if !p.Alt() {
		t.Fatal("penanda yang terpotong harus dikenali")
	}
}

func TestBarisSangatPanjangDipaksaKeluar(t *testing.T) {
	var p Perakit
	b := make([]byte, maksBaris+10)
	for i := range b {
		b[i] = 'x'
	}
	out := p.Tulis(b)
	if len(out) != 1 || len(out[0]) != maksBaris {
		t.Fatalf("dapat %d baris", len(out))
	}
}
