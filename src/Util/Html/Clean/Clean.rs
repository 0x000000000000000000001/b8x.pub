use std::collections::HashSet;

pub fn _untag(
    whitelist_all: bool,
    whitelist: Vec<String>,
    blacklist_all: bool,
    blacklist: Vec<String>,
    replace_with_space: bool,
    input: &[u16],
) -> Vec<u16> {
    // Only ASCII tag names can match. UTF-8 decoding handles Unicode case
    // folding such as Kelvin sign -> k; invalid UTF-16 cannot fold to ASCII.
    let whitelist: HashSet<String> = whitelist.into_iter().map(|s| s.to_lowercase()).collect();
    let blacklist: HashSet<String> = blacklist.into_iter().map(|s| s.to_lowercase()).collect();
    untag_html(
        whitelist_all,
        &whitelist,
        blacklist_all,
        &blacklist,
        replace_with_space,
        input,
    )
}

// ---------------------------------------------------------------------------
// Lossless UTF-16 regex scanner (legacy JS compatibility layer)
//
// Everything below exists only so b8x can keep multiple FFI backends
// (.js, .go, .php, .rs) side by side with code-unit-for-code-unit JS UTF-16
// parity (including unpaired surrogates) as a multi-target PureScript
// universality demo. That is never a constraint in a real project: a
// Rust-targeted project working on UTF-8 `&str` would only need a short regex
// replacement, like Clean.go and Clean.php.
// ---------------------------------------------------------------------------

fn is_tag_name_unit(unit: u16) -> bool {
    unit <= 0x7f
        && matches!(unit as u8, b'a'..=b'z' | b'A'..=b'Z' | b'0'..=b'9' | b':' | b'-')
}

fn untag_html(
    whitelist_all: bool,
    whitelist: &HashSet<String>,
    blacklist_all: bool,
    blacklist: &HashSet<String>,
    replace_with_space: bool,
    input: &[u16],
) -> Vec<u16> {
    // Exact scanner for /<\/?([a-zA-Z0-9:-]+)[^>]*>/g, not an HTML parser.
    // Unmatched text and kept matches stay UTF-16 code-unit-for-code-unit unchanged.
    let mut result = Vec::with_capacity(input.len());
    let mut copied = 0;
    let mut search = 0;
    while let Some(offset) = input[search..].iter().position(|&u| u == b'<' as u16) {
        let start = search + offset;
        let mut name_start = start + 1;
        if input.get(name_start) == Some(&(b'/' as u16)) {
            name_start += 1;
        }
        let mut name_end = name_start;
        while input.get(name_end).is_some_and(|&u| is_tag_name_unit(u)) {
            name_end += 1;
        }
        if name_start == name_end {
            search = start + 1;
            continue;
        }
        let Some(close) = input[name_end..].iter().position(|&u| u == b'>' as u16) else {
            break;
        };
        let end = name_end + close + 1;
        let name: String = input[name_start..name_end]
            .iter()
            .map(|&u| (u as u8).to_ascii_lowercase() as char)
            .collect();
        result.extend_from_slice(&input[copied..start]);
        if (whitelist_all || whitelist.contains(&name))
            && !(blacklist_all || blacklist.contains(&name))
        {
            result.extend_from_slice(&input[start..end]);
        } else if replace_with_space {
            result.push(b' ' as u16);
        }
        copied = end;
        search = end;
    }
    result.extend_from_slice(&input[copied..]);
    result
}
