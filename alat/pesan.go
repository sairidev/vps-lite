package main

// Teks yang dicetak jembatan konsol, dalam bahasa Indonesia dan Inggris.

var teks = map[string][2]string{
	"shell-baru":   {"Shell ditutup, membuka shell baru...", "Shell closed, opening a new shell..."},
	"gagal-shell":  {"Gagal membuka shell: ", "Could not open the shell: "},
	"salah":        {"Perintah tombol tidak dikenal: %s  (ketik !bantuan)", "Unknown key command: %s  (type !help)"},
	"ukuran":       {"Ukuran layar sekarang %dx%d.", "Screen size is now %dx%d."},
	"layar":        {"── layar %dx%d ──", "── screen %dx%d ──"},
	"layar-akhir":  {"── akhir layar ──", "── end of screen ──"},
	"tanpa-info":   {"Info belum siap.", "Info is not ready yet."},
	"bantuan": {`Konsol ini adalah terminal VPS. Ketik perintah biasa lalu Enter.
Tombol khusus (ketik lalu Enter):
  !atas !bawah !kiri !kanan   panah        (!bawah 5 = tekan 5 kali)
  !enter !esc !tab !hapus      Enter/Esc/Tab/Backspace
  !pgup !pgdn !home !end !f1..!f12
  ^C  atau  !ctrl c           Ctrl+C (juga ^D ^Z ^X ^O ...)
  !alt x                       Alt+X
  !k down*3 enter y            beberapa tombol sekaligus
  !ketik teks                  ketik teks tanpa Enter
  !layar                       tampilkan layar sekarang
  !ukuran 80x24                ubah ukuran layar (htop, nano, vim)
  !info                        alamat SSH dan cara masuk
  !shellbaru                   tutup shell lalu buka yang baru
Jangan ketik kata sandi di konsol: semua yang diketik di sini tercatat di Activity panel.
Ganti sandi lewat SSH dengan perintah: passwd`,
		`This console is the VPS terminal. Type a normal command and press Enter.
Special keys (type, then Enter):
  !up !down !left !right       arrows       (!down 5 = press 5 times)
  !enter !esc !tab !bs         Enter/Esc/Tab/Backspace
  !pgup !pgdn !home !end !f1..!f12
  ^C  or  !ctrl c             Ctrl+C (also ^D ^Z ^X ^O ...)
  !alt x                       Alt+X
  !k down*3 enter y            several keys at once
  !type text                   type text without Enter
  !screen                      show the current screen
  !size 80x24                  change the screen size (htop, nano, vim)
  !info                        SSH address and how to log in
  !newshell                    close the shell and open a new one
Do not type passwords in the console: everything typed here is saved in the panel Activity log.
Change the password over SSH with: passwd`},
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
