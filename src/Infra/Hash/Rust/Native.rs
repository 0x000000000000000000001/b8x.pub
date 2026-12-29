pub fn _xxhash64(input: &str) -> String {
    format!("{:x}", xxhash_rust::xxh64::xxh64(input.as_bytes(), 0))
}
