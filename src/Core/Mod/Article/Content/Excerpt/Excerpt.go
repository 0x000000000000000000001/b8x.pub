package Core_Mod_Article_Content_Excerpt_Excerpt

import (
	"strings"
	"unicode/utf16"
	"unicode/utf8"
)

func _TruncateInnerTextThenHealOuterHtml(limit int64, suffix string, htmlStr string) string {
	if limit < 0 || strings.TrimSpace(htmlStr) == "" {
		return htmlStr
	}
	remaining := int(limit)
	truncated := false
	var out strings.Builder
	var stack []string

	i := 0
	n := len(htmlStr)
	for i < n && !truncated {
		lt := strings.IndexByte(htmlStr[i:], '<')
		if lt < 0 {
			chunk, rem, trunc := truncateTextAtWordBoundary(htmlStr[i:], remaining)
			out.WriteString(chunk)
			remaining, truncated = rem, trunc
			break
		}
		if lt > 0 {
			chunk, rem, trunc := truncateTextAtWordBoundary(htmlStr[i:i+lt], remaining)
			out.WriteString(chunk)
			remaining, truncated = rem, trunc
			if truncated {
				break
			}
		}
		tagStart := i + lt
		// HTML comment <!-- ... -->
		if strings.HasPrefix(htmlStr[tagStart:], "<!--") {
			end := strings.Index(htmlStr[tagStart+4:], "-->")
			if end < 0 {
				out.WriteString(htmlStr[tagStart:])
				break
			}
			tagEnd := tagStart + 4 + end + 3
			out.WriteString(htmlStr[tagStart:tagEnd])
			i = tagEnd
			continue
		}
		// Find matching '>' outside quotes.
		gt := -1
		var quote byte
		for j := tagStart + 1; j < n; j++ {
			c := htmlStr[j]
			if quote != 0 {
				if c == quote {
					quote = 0
				}
				continue
			}
			if c == '"' || c == '\'' {
				quote = c
			} else if c == '>' {
				gt = j
				break
			}
		}
		if gt < 0 {
			chunk, rem, trunc := truncateTextAtWordBoundary(htmlStr[tagStart:], remaining)
			out.WriteString(chunk)
			remaining, truncated = rem, trunc
			break
		}
		rawTag := htmlStr[tagStart : gt+1]
		body := htmlStr[tagStart+1 : gt]
		tagName, isClose, isSelfClose := parseTagName(body)
		if tagName == "" || strings.HasPrefix(body, "!") || strings.HasPrefix(body, "?") {
			out.WriteString(rawTag)
		} else if isClose {
			// Pop up to the matching open tag if present; otherwise skip stray closing tag.
			matchIdx := -1
			for k := len(stack) - 1; k >= 0; k-- {
				if stack[k] == tagName {
					matchIdx = k
					break
				}
			}
			if matchIdx >= 0 {
				for k := len(stack) - 1; k >= matchIdx; k-- {
					out.WriteString("</")
					out.WriteString(stack[k])
					out.WriteByte('>')
				}
				stack = stack[:matchIdx]
			}
		} else {
			out.WriteString(rawTag)
			if !isSelfClose && !voidHtmlTags[tagName] {
				stack = append(stack, tagName)
			}
		}
		i = gt + 1
	}

	for k := len(stack) - 1; k >= 0; k-- {
		out.WriteString("</")
		out.WriteString(stack[k])
		out.WriteByte('>')
	}
	if truncated {
		out.WriteString(suffix)
	}
	return out.String()
}

// ---------------------------------------------------------------------------
// UTF-16 length & HTML tag-healing helpers (legacy JS Excerpt.js compatibility)
//
// Everything below exists so b8x can keep multiple FFI backends (.js, .go,
// .php, .rs) side by side with exact JS UTF-16 code-unit length counting and
// DOM truncation parity as a multi-target PureScript universality demo. That
// is never a constraint in a real single-target Go project.
// ---------------------------------------------------------------------------

var voidHtmlTags = map[string]bool{
	"area":   true,
	"base":   true,
	"br":     true,
	"col":    true,
	"embed":  true,
	"hr":     true,
	"img":    true,
	"input":  true,
	"link":   true,
	"meta":   true,
	"param":  true,
	"source": true,
	"track":  true,
	"wbr":    true,
}

func utf16Len(s string) int {
	n := 0
	for _, r := range s {
		n += utf16.RuneLen(r)
	}
	return n
}

func truncateTextAtWordBoundary(text string, remaining int) (string, int, bool) {
	u16 := utf16Len(text)
	if u16 <= remaining {
		return text, remaining - u16, false
	}
	// Walk runes until utf16 offset reaches remaining, then find next space.
	pos := 0
	byteIdx := 0
	for byteIdx < len(text) && pos < remaining {
		r, sz := utf8.DecodeRuneInString(text[byteIdx:])
		pos += utf16.RuneLen(r)
		byteIdx += sz
	}
	spaceOff := strings.IndexByte(text[byteIdx:], ' ')
	if spaceOff != -1 {
		return text[:byteIdx+spaceOff], 0, true
	}
	return text, 0, true
}

func parseTagName(tagBody string) (name string, isClose bool, isSelfClose bool) {
	s := strings.TrimSpace(tagBody)
	if s == "" {
		return "", false, false
	}
	if strings.HasSuffix(s, "/") {
		isSelfClose = true
		s = strings.TrimSpace(s[:len(s)-1])
	}
	if strings.HasPrefix(s, "/") {
		isClose = true
		s = strings.TrimSpace(s[1:])
	}
	end := 0
	for end < len(s) {
		c := s[end]
		if c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '/' {
			break
		}
		end++
	}
	return strings.ToLower(s[:end]), isClose, isSelfClose
}
