// Package main reads a JPEG or TIFF image from stdin and writes it to stdout with its metadata removed.
package main

import (
	"fmt"
	"os"

	"gitlab.com/gitlab-org/gitlab/workhorse/internal/exifstrip"
)

func main() {
	if err := exifstrip.Strip(os.Stdin, os.Stdout); err != nil {
		fmt.Fprintf(os.Stderr, "%s: fatal: %v\n", os.Args[0], err)
		os.Exit(1)
	}
}
