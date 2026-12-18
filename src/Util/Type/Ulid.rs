pub fn _generateUlid() -> String {
    ulid::Ulid::generate().to_string().to_ascii_lowercase()
}

pub fn _isValid(value: &[u16]) -> bool {
    // JS checks the original UTF-16 length, then Unicode uppercase and alphabet.
    // Uppercasing may expand a character (ß -> SS); it does not recheck length.
    // Validation is not a 128-bit decoder check: a leading Z is accepted too.
    value.len() == 26
        && String::from_utf16_lossy(value)
            .to_uppercase()
            .bytes()
            .all(|byte| b"0123456789ABCDEFGHJKMNPQRSTVWXYZ".contains(&byte))
}

#[cfg(test)]
mod ulid_tests {
    use super::*;

    fn utf16(value: &str) -> Vec<u16> {
        value.encode_utf16().collect()
    }

    #[test]
    fn validation_matches_js_alphabet_including_overflow_strings() {
        for value in [
            "00000000000000000000000000",
            "ZZZZZZZZZZZZZZZZZZZZZZZZZZ",
            "01arz3ndektsv4rrffq69g5fav",
            "01ARZ3NDEKTSV4RRFFQ69G5FAV",
        ] {
            assert!(_isValid(&utf16(value)));
        }
        for byte in 0_u8..=127 {
            let value = format!("{}{}", "0".repeat(25), char::from(byte));
            assert_eq!(
                _isValid(&utf16(&value)),
                b"0123456789ABCDEFGHJKMNPQRSTVWXYZ".contains(&byte.to_ascii_uppercase())
            );
        }
        for value in [
            "",
            "0",
            "0000000000000000000000000",
            "000000000000000000000000000",
            "0000000000000000000000000é",
        ] {
            assert!(!_isValid(&utf16(value)));
        }
        for suffix in ["ß", "ſ", "ﬀ", "ﬅ", "ﬆ"] {
            let value = format!("{}{suffix}", "0".repeat(25));
            assert!(_isValid(&utf16(&value)));
        }
    }

    #[test]
    fn replaying_generates_fresh_lowercase_ids() {
        let mut ids = std::collections::HashSet::new();
        for _ in 0..1024 {
            let id = _generateUlid();
            assert!(_isValid(&utf16(&id)));
            assert_eq!(id, id.to_ascii_lowercase());
            assert!(ulid::Ulid::from_string(&id).is_ok());
            assert!(ids.insert(id));
        }
    }
}
