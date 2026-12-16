package main

import "strings"

// Teks yang dicetak jembatan konsol, dalam bahasa Indonesia dan Inggris.

var teks = map[string][2]string{
	"shell-baru":  {"Shell ditutup, membuka shell baru...", "Shell closed, opening a new shell..."},
	"gagal-shell": {"Gagal membuka shell: ", "Could not open the shell: "},
	"salah":       {"Perintah tombol tidak dikenal: %s  (ketik !bantuan)", "Unknown key command: %s  (type !help)"},
	"ukuran":      {"Ukuran layar sekarang %dx%d.", "Screen size is now %dx%d."},
	"layar":       {"── layar %dx%d ──", "── screen %dx%d ──"},
	"layar-akhir": {"── akhir layar ──", "── end of screen ──"},
	"tanpa-info":  {"Info belum siap.", "Info is not ready yet."},
	"bantuan": {
		kotakBantuan("Tombol konsol", "Ketik tombol lalu Enter. Lebih mudah: pakai tombol di bawah", "kotak perintah.") +
			kelompokBantuan("Gerak",
				"!atas !bawah !kiri !kanan     panah (!bawah 5 = tekan 5 kali)",
				"!pgup !pgdn !home !end") +
			kelompokBantuan("Tombol",
				"!enter !esc !tab !hapus       !f1 ... !f12") +
			kelompokBantuan("Ctrl/Alt",
				"^C ^D ^Z ^X (atau !ctrl c)    !alt x",
			) +
			kelompokBantuan("Lainnya",
				"!k down*3 enter               beberapa tombol sekaligus",
				"!ketik TEKS                   ketik tanpa Enter",
				"!layar  !ukuran 120x40  !shellbaru  !info") +
			warnaMerah + "! Jangan ketik sandi di sini (tercatat di Activity panel)." + warnaNormal + "\n" +
			"  Ganti sandi: vps sandi, atau passwd lewat SSH",
		kotakBantuan("Console keys", "Type a key, then Enter. Easier: use the buttons under the", "command box.") +
			kelompokBantuan("Move",
				"!up !down !left !right        arrows (!down 5 = press 5 times)",
				"!pgup !pgdn !home !end") +
			kelompokBantuan("Keys",
				"!enter !esc !tab !bs          !f1 ... !f12") +
			kelompokBantuan("Ctrl/Alt",
				"^C ^D ^Z ^X (or !ctrl c)      !alt x",
			) +
			kelompokBantuan("More",
				"!k down*3 enter               several keys at once",
				"!type TEXT                    type without Enter",
				"!screen  !size 120x40  !newshell  !info") +
			warnaMerah + "! Do not type passwords here (saved in the panel Activity log)." + warnaNormal + "\n" +
			"  Change the password: vps password, or passwd over SSH"},
}

const (
	warnaKotak  = "\x1b[36m"
	warnaJudul  = "\x1b[1;33m"
	warnaMerah  = "\x1b[1;31m"
	warnaNormal = "\x1b[0m"
)

// kotakBantuan: kotak judul selebar 50 kolom seperti tampilan perintah vps.
func kotakBantuan(judul string, isi ...string) string {
	s := warnaKotak + "╭─ " + judul + " " + strings.Repeat("─", 45-len(judul)) + "╮" + warnaNormal + "\n"
	for _, b := range isi {
		s += warnaKotak + "│" + warnaNormal + " " + b + "\n"
	}
	return s + warnaKotak + "╰" + strings.Repeat("─", 48) + "╯" + warnaNormal + "\n"
}

func kelompokBantuan(judul string, baris ...string) string {
	s := warnaJudul + judul + warnaNormal + "\n"
	for _, b := range baris {
		s += "  " + b + "\n"
	}
	return s
}

func tr(bahasa, kunci string) string {
	t, ok := teks[kunci]
	if !ok {
		return kunci
	}
	if bahasa == "en" {
		return t[1]
	}
	return t[0]
}
