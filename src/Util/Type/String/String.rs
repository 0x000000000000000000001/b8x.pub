pub fn removeAccents(input: &[u16]) -> Vec<u16> {
    remove_accents_utf16(input)
}

pub fn upperCaseFirst(input: &[u16]) -> Vec<u16> {
    case_first(input, true)
}

pub fn lowerCaseFirst(input: &[u16]) -> Vec<u16> {
    case_first(input, false)
}

// ---------------------------------------------------------------------------
// Lossless UTF-16 & Unicode 16 helpers (legacy JS compatibility layer)
//
// Everything below exists only so b8x can keep multiple FFI backends
// (.js, .go, .php, .rs) side by side with exact JS UTF-16 parity (unpaired
// surrogates, JS NFD + U+0300..U+036F stripping, charAt(0) on surrogate pairs,
// and pinned Unicode 16 tables) as a multi-target PureScript universality demo.
// That is never a constraint in a real project: a Rust-targeted project using
// UTF-8 `&str` would only need a few lines directly inside the functions above.
// ---------------------------------------------------------------------------

fn remove_accents_utf16(input: &[u16]) -> Vec<u16> {
    let mut result = Vec::with_capacity(input.len());
    let mut run = String::new();
    // Normalize valid scalar runs, retaining isolated UTF-16 units as barriers.
    for decoded in char::decode_utf16(input.iter().copied()) {
        match decoded {
            Ok(c) => run.push(c),
            Err(error) => {
                append_without_accents(&mut result, &run);
                run.clear();
                result.push(error.unpaired_surrogate());
            }
        }
    }
    append_without_accents(&mut result, &run);
    result
}

fn append_without_accents(result: &mut Vec<u16>, run: &str) {
    use unicode_normalization::UnicodeNormalization;
    // JS removes only U+0300..U+036F after NFD, not all combining marks or NFKD.
    let mut buf = [0_u16; 2];
    for c in run.nfd().filter(|c| !('\u{0300}'..='\u{036f}').contains(c)) {
        result.extend_from_slice(c.encode_utf16(&mut buf));
    }
}

fn case_first(input: &[u16], upper: bool) -> Vec<u16> {
    let Some(&unit) = input.first() else {
        return Vec::new();
    };
    // charAt(0) selects one code unit, even at the start of a surrogate pair.
    let Some(character) = char::from_u32(u32::from(unit)) else {
        return input.to_vec();
    };
    // Pin Unicode 16 with the JS reference instead of depending on rustc's tables.
    let mapping = if upper {
        unicode_case_mapping::to_uppercase(character)
    } else {
        let [first, second] = unicode_case_mapping::to_lowercase(character);
        [first, second, 0]
    };
    if mapping[0] == 0 {
        return input.to_vec();
    }
    let mut result = Vec::with_capacity(input.len() + 2);
    let mut buf = [0_u16; 2];
    for point in mapping.into_iter().filter(|point| *point != 0) {
        let mapped = char::from_u32(point).expect("Unicode case mapping must contain scalars");
        result.extend_from_slice(mapped.encode_utf16(&mut buf));
    }
    result.extend_from_slice(&input[1..]);
    result
}
