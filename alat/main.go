// vpslite: alat bantu di dalam image VPS Lite.
//
//	vpslite konsol ...  jembatan konsol panel <-> shell (tmux)
//	vpslite pantau ...  berkas /proc palsu + passwd Dropbear
package main

import (
	"fmt"
	"os"
)

var versi = "dev"

func main() {
	if len(os.Args) < 2 {
		fmt.Fprintln(os.Stderr, "pakai: vpslite konsol|pantau|versi")
		os.Exit(2)
	}
	switch os.Args[1] {
	case "konsol":
		os.Exit(jalankanKonsol(os.Args[2:]))
	case "pantau":
		os.Exit(jalankanPantau(os.Args[2:]))
	case "versi", "version":
		fmt.Println(versi)
	default:
		fmt.Fprintln(os.Stderr, "perintah tidak dikenal:", os.Args[1])
		os.Exit(2)
	}
}
