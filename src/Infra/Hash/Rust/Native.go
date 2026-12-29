package Infra_Hash_Rust_Native

import (
	"strconv"

	"github.com/cespare/xxhash/v2"
)

func _Xxhash64(input string) string {
	return strconv.FormatUint(xxhash.Sum64String(input), 16)
}
