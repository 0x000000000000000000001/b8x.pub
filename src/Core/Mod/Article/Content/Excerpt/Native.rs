pub fn _truncateInnerTextThenHealOuterHtml(limit: i64, suffix: &str, html_str: &str) -> String {
    if limit < 0 || html_str.trim().is_empty() {
        return html_str.to_string();
    }
    let mut remaining = limit as usize;
    let mut truncated = false;
    let mut out = String::with_capacity(html_str.len());
    let mut stack: Vec<String> = Vec::new();
    let bytes = html_str.as_bytes();
    let n = bytes.len();
    let mut i = 0usize;

    while i < n && !truncated {
        let Some(lt_off) = html_str[i..].find('<') else {
            let (chunk, rem, trunc) = truncate_text_at_word_boundary(&html_str[i..], remaining);
            out.push_str(chunk);
            remaining = rem;
            truncated = trunc;
            break;
        };
        if lt_off > 0 {
            let (chunk, rem, trunc) =
                truncate_text_at_word_boundary(&html_str[i..i + lt_off], remaining);
            out.push_str(chunk);
            remaining = rem;
            truncated = trunc;
            if truncated {
                break;
            }
        }
        let tag_start = i + lt_off;
        if html_str[tag_start..].starts_with("<!--") {
            let Some(end) = html_str[tag_start + 4..].find("-->") else {
                out.push_str(&html_str[tag_start..]);
                break;
            };
            let tag_end = tag_start + 4 + end + 3;
            out.push_str(&html_str[tag_start..tag_end]);
            i = tag_end;
            continue;
        }
        let mut gt: Option<usize> = None;
        let mut quote: u8 = 0;
        let mut j = tag_start + 1;
        while j < n {
            let c = bytes[j];
            if quote != 0 {
                if c == quote {
                    quote = 0;
                }
            } else if c == b'"' || c == b'\'' {
                quote = c;
            } else if c == b'>' {
                gt = Some(j);
                break;
            }
            j += 1;
        }
        let Some(gt_idx) = gt else {
            let (chunk, rem, trunc) =
                truncate_text_at_word_boundary(&html_str[tag_start..], remaining);
            out.push_str(chunk);
            remaining = rem;
            truncated = trunc;
            break;
        };
        let raw_tag = &html_str[tag_start..=gt_idx];
        let body = &html_str[tag_start + 1..gt_idx];
        let (tag_name, is_close, is_self_close) = parse_tag_name(body);
        if tag_name.is_empty() || body.starts_with('!') || body.starts_with('?') {
            out.push_str(raw_tag);
        } else if is_close {
            if let Some(match_idx) = stack.iter().rposition(|t| t == &tag_name) {
                for k in (match_idx..stack.len()).rev() {
                    out.push_str("</");
                    out.push_str(&stack[k]);
                    out.push('>');
                }
                stack.truncate(match_idx);
            }
        } else {
            out.push_str(raw_tag);
            if !is_self_close && !is_void_html_tag(&tag_name) {
                stack.push(tag_name);
            }
        }
        i = gt_idx + 1;
    }

    for tag in stack.iter().rev() {
        out.push_str("</");
        out.push_str(tag);
        out.push('>');
    }
    if truncated {
        out.push_str(suffix);
    }
    out
}

fn is_void_html_tag(tag: &str) -> bool {
    matches!(
        tag,
        "area"
            | "base"
            | "br"
            | "col"
            | "embed"
            | "hr"
            | "img"
            | "input"
            | "link"
            | "meta"
            | "param"
            | "source"
            | "track"
            | "wbr"
    )
}

fn truncate_text_at_word_boundary<'a>(text: &'a str, remaining: usize) -> (&'a str, usize, bool) {
    let u16_len: usize = text.chars().map(char::len_utf16).sum();
    if u16_len <= remaining {
        return (text, remaining - u16_len, false);
    }
    let mut pos = 0usize;
    let mut byte_idx = 0usize;
    for (idx, ch) in text.char_indices() {
        if pos >= remaining {
            byte_idx = idx;
            break;
        }
        pos += ch.len_utf16();
        byte_idx = idx + ch.len_utf8();
    }
    if let Some(space_off) = text[byte_idx..].find(' ') {
        (&text[..byte_idx + space_off], 0, true)
    } else {
        (text, 0, true)
    }
}

fn parse_tag_name(tag_body: &str) -> (String, bool, bool) {
    let mut s = tag_body.trim();
    if s.is_empty() {
        return (String::new(), false, false);
    }
    let mut is_self_close = false;
    let mut is_close = false;
    if let Some(stripped) = s.strip_suffix('/') {
        is_self_close = true;
        s = stripped.trim();
    }
    if let Some(stripped) = s.strip_prefix('/') {
        is_close = true;
        s = stripped.trim();
    }
    let end = s
        .find(|c: char| matches!(c, ' ' | '\t' | '\n' | '\r' | '/'))
        .unwrap_or(s.len());
    (s[..end].to_ascii_lowercase(), is_close, is_self_close)
}

