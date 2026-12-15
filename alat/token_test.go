package main

import (
	"reflect"
	"testing"
)

func tombol(nama ...string) []Kunci {
	k := make([]Kunci, len(nama))
	for i, n := range nama {
		k[i] = Kunci{Nama: n}
	}
	return k
}

func TestBarisBiasaDikirimApaAdanya(t *testing.T) {
	a := Urai("ls -la /root\r\n")
	if a.Jenis != AksiBaris || a.Teks != "ls -la /root" {
		t.Fatalf("dapat %+v", a)
	}
}

func TestBarisKosongTetapEnter(t *testing.T) {
	a := Urai("")
	if a.Jenis != AksiBaris || a.Teks != "" {
		t.Fatalf("dapat %+v", a)
	}
}

func TestTombolPanahIndonesiaDanInggris(t *testing.T) {
	for in, mau := range map[string]string{"!atas": "Up", "!UP": "Up", "!bawah": "Down", "!kiri": "Left", "!right": "Right", "!esc": "Escape", "!tab": "Tab", "!enter": "Enter", "!hapus": "BSpace", "!pgdn": "NPage", "!f10": "F10"} {
		a := Urai(in)
		if a.Jenis != AksiTombol || !reflect.DeepEqual(a.Tombol, tombol(mau)) {
			t.Errorf("%s: dapat %+v", in, a)
		}
	}
}

func TestTombolDiulang(t *testing.T) {
	a := Urai("!bawah 3")
	if !reflect.DeepEqual(a.Tombol, tombol("Down", "Down", "Down")) {
		t.Fatalf("dapat %+v", a)
	}
}

func TestUlangDibatasi(t *testing.T) {
	a := Urai("!atas 9999")
	if len(a.Tombol) != maksUlang {
		t.Fatalf("panjang %d", len(a.Tombol))
	}
}

func TestCtrlDanAlt(t *testing.T) {
	cases := map[string][]Kunci{
		"!ctrl c":   tombol("C-c"),
		"!ctrl x 2": tombol("C-x", "C-x"),
		"^C":        tombol("C-c"),
		"^d":        tombol("C-d"),
		"^[":        tombol("Escape"),
		"!alt f":    tombol("M-f"),
	}
	for in, mau := range cases {
		a := Urai(in)
		if a.Jenis != AksiTombol || !reflect.DeepEqual(a.Tombol, mau) {
			t.Errorf("%s: dapat %+v", in, a)
		}
	}
}

func TestUrutanTombol(t *testing.T) {
	a := Urai("!k down*2 ctrl+o enter y ;")
	mau := []Kunci{{Nama: "Down"}, {Nama: "Down"}, {Nama: "C-o"}, {Nama: "Enter"}, {Nama: "y", Literal: true}, {Nama: ";", Literal: true}}
	if a.Jenis != AksiTombol || !reflect.DeepEqual(a.Tombol, mau) {
		t.Fatalf("dapat %+v", a)
	}
}

func TestUrutanTombolSalah(t *testing.T) {
	a := Urai("!k down tidakada")
	if a.Jenis != AksiSalah {
		t.Fatalf("dapat %+v", a)
	}
}

func TestKetikTanpaEnterJagaSpasi(t *testing.T) {
	a := Urai("!ketik  halo  dunia")
	if a.Jenis != AksiKetik || a.Teks != " halo  dunia" {
		t.Fatalf("dapat %+v", a)
	}
}

func TestPerintahInternal(t *testing.T) {
	if a := Urai("!layar"); a.Jenis != AksiLayar {
		t.Errorf("layar %+v", a)
	}
	if a := Urai("!help"); a.Jenis != AksiBantuan {
		t.Errorf("help %+v", a)
	}
	if a := Urai("!ukuran 100x30"); a.Jenis != AksiUkuran || a.Lebar != 100 || a.Tinggi != 30 {
		t.Errorf("ukuran %+v", a)
	}
	if a := Urai("!size 5x2"); a.Jenis != AksiSalah {
		t.Errorf("ukuran kecil %+v", a)
	}
	if a := Urai("!shellbaru"); a.Jenis != AksiShellBaru {
		t.Errorf("shellbaru %+v", a)
	}
}

func TestSeruTakDikenalDiteruskan(t *testing.T) {
	for _, in := range []string{"!!", "!ls", "!42", "echo hi!"} {
		a := Urai(in)
		if a.Jenis != AksiBaris || a.Teks != in {
			t.Errorf("%q: dapat %+v", in, a)
		}
	}
}
