package main

import (
	"regexp"
	"strings"
	"testing"
	"unicode/utf8"
)

var ansiRe = regexp.MustCompile(`\x1b\[[0-9;?]*[A-Za-z]`)

func TestBantuanBerkelompok(t *testing.T) {
	kasus := map[string][]string{
		"id": {"Gerak", "Tombol", "Ctrl/Alt", "Lainnya"},
		"en": {"Move", "Keys", "Ctrl/Alt", "More"},
	}
	for bahasa, judul := range kasus {
		isi := tr(bahasa, "bantuan")
		polos := ansiRe.ReplaceAllString(isi, "")
		baris := strings.Split(polos, "\n")
		for _, j := range judul {
			ada := false
			for _, b := range baris {
				if strings.TrimSpace(b) == j {
					ada = true
				}
			}
			if !ada {
				t.Errorf("%s: judul kelompok %q tidak ada sebagai baris sendiri", bahasa, j)
			}
		}
		for i, b := range baris {
			if n := utf8.RuneCountInString(b); n > 80 {
				t.Errorf("%s: baris %d lebih dari 80 kolom (%d): %q", bahasa, i+1, n, b)
			}
		}
		if !strings.Contains(polos, "Activity") {
			t.Errorf("%s: peringatan Activity hilang", bahasa)
		}
		perintahSandi := map[string]string{"id": "vps sandi", "en": "vps password"}[bahasa]
		if !strings.Contains(polos, perintahSandi) {
			t.Errorf("%s: petunjuk %s hilang", bahasa, perintahSandi)
		}
	}
}
