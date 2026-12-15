package main

import "bytes"

// Wings meneruskan keluaran konsol per baris: baris yang belum diakhiri "\n" ditahan.
// Perakit memecah keluaran shell menjadi baris. Baris setengah jadi (mis. prompt)
// ditampilkan saat shell diam, lalu diganti di tempat ("naik") bila baris itu bertambah.
// Keluaran program layar penuh (layar alternatif) dibuang: layarnya digambar terpisah.

const (
	naik      = "\x1b[1A\r\x1b[2K"
	maksBaris = 4096
)

var (
	altMasuk  = [][]byte{[]byte("\x1b[?1049h"), []byte("\x1b[?1047h"), []byte("\x1b[?47h")}
	altKeluar = [][]byte{[]byte("\x1b[?1049l"), []byte("\x1b[?1047l"), []byte("\x1b[?47l")}
)

type Perakit struct {
	buf       []byte
	tampil    bool   // baris setengah jadi sudah ditampilkan
	terakhir  string // isi yang terakhir ditampilkan
	alt       bool
	sisa      []byte // ekor yang mungkin awal penanda layar alternatif
}

func (p *Perakit) Alt() bool { return p.alt }

func (p *Perakit) baris(isi []byte) string {
	s := string(bytes.TrimRight(isi, "\r"))
	if p.tampil {
		s = naik + s
	}
	p.buf = p.buf[:0]
	p.tampil = false
	p.terakhir = ""
	return s
}

func (p *Perakit) isi(seg []byte, out []string) []string {
	for len(seg) > 0 {
		i := bytes.IndexByte(seg, '\n')
		if i < 0 {
			p.buf = append(p.buf, seg...)
			for len(p.buf) >= maksBaris {
				potong := append([]byte(nil), p.buf[maksBaris:]...)
				out = append(out, p.baris(p.buf[:maksBaris]))
				p.buf = append(p.buf[:0], potong...)
			}
			return out
		}
		p.buf = append(p.buf, seg[:i]...)
		out = append(out, p.baris(p.buf))
		seg = seg[i+1:]
	}
	return out
}

// cariPenanda mencari penanda layar alternatif paling awal di data.
func cariPenanda(data []byte) (pos, panjang int, masuk bool) {
	pos = -1
	for _, daftar := range []struct {
		p [][]byte
		m bool
	}{{altMasuk, true}, {altKeluar, false}} {
		for _, pen := range daftar.p {
			if i := bytes.Index(data, pen); i >= 0 && (pos < 0 || i < pos) {
				pos, panjang, masuk = i, len(pen), daftar.m
			}
		}
	}
	return
}

// ekorPenanda: berapa byte di ujung data yang bisa jadi awal penanda yang terpotong.
func ekorPenanda(data []byte) int {
	terbaik := 0
	for _, daftar := range [][][]byte{altMasuk, altKeluar} {
		for _, pen := range daftar {
			for n := len(pen) - 1; n > terbaik; n-- {
				if n <= len(data) && bytes.Equal(data[len(data)-n:], pen[:n]) {
					terbaik = n
					break
				}
			}
		}
	}
	return terbaik
}

func (p *Perakit) Tulis(masuk []byte) []string {
	data := append(p.sisa, masuk...)
	p.sisa = nil
	var out []string
	for {
		pos, pj, msk := cariPenanda(data)
		if pos < 0 {
			break
		}
		if !p.alt {
			out = p.isi(data[:pos], out)
		}
		if msk && !p.alt {
			out = append(out, p.Diam()...)
			p.buf, p.tampil, p.terakhir = p.buf[:0], false, ""
		}
		if !msk && p.alt {
			p.buf, p.tampil, p.terakhir = p.buf[:0], false, ""
		}
		p.alt = msk
		data = data[pos+pj:]
	}
	if n := ekorPenanda(data); n > 0 {
		p.sisa = append([]byte(nil), data[len(data)-n:]...)
		data = data[:len(data)-n]
	}
	if !p.alt {
		out = p.isi(data, out)
	}
	return out
}

// Lepas dipanggil sesudah egg mencetak pesannya sendiri: baris setengah jadi
// tidak boleh lagi diganti di tempat (itu akan menghapus pesan), jadi dicetak ulang utuh.
func (p *Perakit) Lepas() {
	p.tampil = false
	p.terakhir = ""
}

// Diam dipanggil saat shell tidak mengeluarkan apa-apa sebentar.
func (p *Perakit) Diam() []string {
	if p.alt || len(p.buf) == 0 {
		return nil
	}
	s := string(p.buf)
	if s == p.terakhir {
		return nil
	}
	out := s
	if p.tampil {
		out = naik + s
	}
	p.tampil = true
	p.terakhir = s
	return []string{out}
}
