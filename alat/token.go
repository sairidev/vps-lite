package main

import (
	"strconv"
	"strings"
	"unicode/utf8"
)

// Konsol panel hanya bisa mengirim teks satu baris (Wings menolak karakter kontrol),
// jadi tombol khusus ditulis sebagai teks: "!atas", "!ctrl c", "^C", "!k down*2 enter".

type JenisAksi int

const (
	AksiBaris     JenisAksi = iota // kirim teks lalu Enter
	AksiTombol                     // kirim urutan tombol
	AksiKetik                      // kirim teks tanpa Enter
	AksiLayar                      // tampilkan layar sekarang
	AksiUkuran                     // ubah ukuran layar
	AksiBantuan                    // tampilkan bantuan
	AksiInfo                       // tampilkan info akses
	AksiShellBaru                  // tutup shell dan buka yang baru
	AksiSalah                      // token dikenal tapi isinya salah
)

type Kunci struct {
	Nama    string // nama tombol tmux, atau satu karakter bila Literal
	Literal bool
}

type Aksi struct {
	Jenis  JenisAksi
	Teks   string
	Tombol []Kunci
	Lebar  int
	Tinggi int
}

const maksUlang = 50

var namaTombol = map[string]string{
	"atas": "Up", "up": "Up",
	"bawah": "Down", "down": "Down",
	"kiri": "Left", "left": "Left",
	"kanan": "Right", "right": "Right",
	"enter": "Enter", "return": "Enter",
	"esc": "Escape", "escape": "Escape",
	"tab": "Tab", "stab": "BTab",
	"spasi": "Space", "space": "Space",
	"hapus": "BSpace", "bs": "BSpace", "backspace": "BSpace",
	"del": "DC", "delete": "DC",
	"ins": "IC", "insert": "IC",
	"home": "Home", "end": "End",
	"pgup": "PPage", "pageup": "PPage",
	"pgdn": "NPage", "pagedown": "NPage",
}

func init() {
	for i := 1; i <= 12; i++ {
		n := "f" + strconv.Itoa(i)
		namaTombol[n] = "F" + strconv.Itoa(i)
	}
}

// kunciKontrol mengubah satu karakter menjadi nama tmux "C-x"/"M-x".
func kunciKontrol(awalan, ch string) (Kunci, bool) {
	if utf8.RuneCountInString(ch) != 1 {
		return Kunci{}, false
	}
	c := strings.ToLower(ch)
	r, _ := utf8.DecodeRuneInString(c)
	if !(r >= 'a' && r <= 'z') && !strings.ContainsRune(`[\]^_@ /`, r) && !(awalan == "M-" && r > ' ' && r < 127) {
		return Kunci{}, false
	}
	if awalan == "C-" && c == "[" {
		return Kunci{Nama: "Escape"}, true
	}
	return Kunci{Nama: awalan + c}, true
}

// kunciDari mengenali satu kata di dalam "!k ...".
func kunciDari(kata string) (Kunci, bool) {
	k := strings.ToLower(kata)
	if n, ok := namaTombol[k]; ok {
		return Kunci{Nama: n}, true
	}
	for _, aw := range []string{"ctrl+", "ctrl-", "c-", "^"} {
		if strings.HasPrefix(k, aw) && len(k) > len(aw) {
			return kunciKontrol("C-", kata[len(aw):])
		}
	}
	for _, aw := range []string{"alt+", "alt-", "m-"} {
		if strings.HasPrefix(k, aw) && len(k) > len(aw) {
			return kunciKontrol("M-", kata[len(aw):])
		}
	}
	if utf8.RuneCountInString(kata) == 1 {
		return Kunci{Nama: kata, Literal: true}, true
	}
	return Kunci{}, false
}

func ulang(k Kunci, n int) []Kunci {
	if n < 1 {
		n = 1
	}
	if n > maksUlang {
		n = maksUlang
	}
	out := make([]Kunci, n)
	for i := range out {
		out[i] = k
	}
	return out
}

func angkaUlang(args []string) (int, bool) {
	if len(args) == 0 {
		return 1, true
	}
	if len(args) > 1 {
		return 0, false
	}
	n, err := strconv.Atoi(args[0])
	if err != nil || n < 1 {
		return 0, false
	}
	return n, true
}

// sisaSesudahKata mengembalikan teks asli sesudah kata pertama dan satu spasi.
func sisaSesudahKata(s string) string {
	i := strings.IndexAny(s, " \t")
	if i < 0 {
		return ""
	}
	return s[i+1:]
}

func Urai(baris string) Aksi {
	asli := strings.TrimRight(baris, "\r\n")
	t := strings.TrimSpace(asli)
	biasa := Aksi{Jenis: AksiBaris, Teks: asli}

	// "^C", "^d", "^[" sendirian.
	if len(t) == 2 && t[0] == '^' {
		if k, ok := kunciKontrol("C-", t[1:]); ok {
			return Aksi{Jenis: AksiTombol, Tombol: []Kunci{k}}
		}
		return biasa
	}
	if len(t) < 2 || t[0] != '!' {
		return biasa
	}
	isi := t[1:]
	f := strings.Fields(isi)
	if len(f) == 0 {
		return biasa
	}
	kata := strings.ToLower(f[0])
	args := f[1:]

	switch kata {
	case "k", "key", "keys", "tombol":
		if len(args) == 0 {
			return Aksi{Jenis: AksiSalah, Teks: "k"}
		}
		var semua []Kunci
		for _, a := range args {
			n := 1
			if i := strings.LastIndex(a, "*"); i > 0 && i < len(a)-1 {
				if v, err := strconv.Atoi(a[i+1:]); err == nil && v > 0 {
					n, a = v, a[:i]
				}
			}
			k, ok := kunciDari(a)
			if !ok {
				return Aksi{Jenis: AksiSalah, Teks: a}
			}
			semua = append(semua, ulang(k, n)...)
			if len(semua) > maksUlang {
				semua = semua[:maksUlang]
			}
		}
		return Aksi{Jenis: AksiTombol, Tombol: semua}
	case "ketik", "type":
		return Aksi{Jenis: AksiKetik, Teks: sisaSesudahKata(isi)}
	case "layar", "screen":
		return Aksi{Jenis: AksiLayar}
	case "bantuan", "help":
		return Aksi{Jenis: AksiBantuan}
	case "info":
		return Aksi{Jenis: AksiInfo}
	case "shellbaru", "newshell":
		return Aksi{Jenis: AksiShellBaru}
	case "ukuran", "size":
		if len(args) == 1 {
			p := strings.SplitN(strings.ToLower(args[0]), "x", 2)
			if len(p) == 2 {
				w, e1 := strconv.Atoi(p[0])
				h, e2 := strconv.Atoi(p[1])
				if e1 == nil && e2 == nil && w >= 20 && w <= 300 && h >= 5 && h <= 100 {
					return Aksi{Jenis: AksiUkuran, Lebar: w, Tinggi: h}
				}
			}
		}
		return Aksi{Jenis: AksiSalah, Teks: "ukuran"}
	case "ctrl", "alt":
		if len(args) == 0 {
			return Aksi{Jenis: AksiSalah, Teks: kata}
		}
		aw := "C-"
		if kata == "alt" {
			aw = "M-"
		}
		k, ok := kunciKontrol(aw, args[0])
		n, ok2 := angkaUlang(args[1:])
		if !ok || !ok2 {
			return Aksi{Jenis: AksiSalah, Teks: kata}
		}
		return Aksi{Jenis: AksiTombol, Tombol: ulang(k, n)}
	}
	if nama, ok := namaTombol[kata]; ok {
		n, ok := angkaUlang(args)
		if !ok {
			return Aksi{Jenis: AksiSalah, Teks: kata}
		}
		return Aksi{Jenis: AksiTombol, Tombol: ulang(Kunci{Nama: nama}, n)}
	}
	return biasa
}
