const VOID_HTML_TAGS = new Set([
  "area",
  "base",
  "br",
  "col",
  "embed",
  "hr",
  "img",
  "input",
  "link",
  "meta",
  "param",
  "source",
  "track",
  "wbr",
]);

const truncateTextAtWordBoundary = (text, remaining) => {
  if (text.length <= remaining) {
    return [text, remaining - text.length, false];
  }
  const spaceIdx = text.indexOf(" ", remaining);
  if (spaceIdx !== -1) {
    return [text.slice(0, spaceIdx), 0, true];
  }
  return [text, 0, true];
};

const parseTagName = (tagBody) => {
  let s = tagBody.trim();
  if (s === "") return ["", false, false];
  let isSelfClose = false;
  let isClose = false;
  if (s.endsWith("/")) {
    isSelfClose = true;
    s = s.slice(0, -1).trim();
  }
  if (s.startsWith("/")) {
    isClose = true;
    s = s.slice(1).trim();
  }
  let end = 0;
  while (end < s.length) {
    const c = s[end];
    if (c === " " || c === "\t" || c === "\n" || c === "\r" || c === "/") {
      break;
    }
    end++;
  }
  return [s.slice(0, end).toLowerCase(), isClose, isSelfClose];
};

const truncatePureJs = (limit, suffix, htmlStr) => {
  let remaining = limit;
  let truncated = false;
  let out = "";
  const stack = [];
  let i = 0;
  const n = htmlStr.length;

  while (i < n && !truncated) {
    const lt = htmlStr.indexOf("<", i);
    if (lt < 0) {
      const [chunk, rem, trunc] = truncateTextAtWordBoundary(htmlStr.slice(i), remaining);
      out += chunk;
      remaining = rem;
      truncated = trunc;
      break;
    }
    if (lt > i) {
      const [chunk, rem, trunc] = truncateTextAtWordBoundary(htmlStr.slice(i, lt), remaining);
      out += chunk;
      remaining = rem;
      truncated = trunc;
      if (truncated) break;
    }
    const tagStart = lt;
    if (htmlStr.startsWith("<!--", tagStart)) {
      const end = htmlStr.indexOf("-->", tagStart + 4);
      if (end < 0) {
        out += htmlStr.slice(tagStart);
        break;
      }
      const tagEnd = end + 3;
      out += htmlStr.slice(tagStart, tagEnd);
      i = tagEnd;
      continue;
    }
    let gt = -1;
    let quote = "";
    for (let j = tagStart + 1; j < n; j++) {
      const c = htmlStr[j];
      if (quote !== "") {
        if (c === quote) quote = "";
        continue;
      }
      if (c === '"' || c === "'") {
        quote = c;
      } else if (c === ">") {
        gt = j;
        break;
      }
    }
    if (gt < 0) {
      const [chunk, rem, trunc] = truncateTextAtWordBoundary(htmlStr.slice(tagStart), remaining);
      out += chunk;
      remaining = rem;
      truncated = trunc;
      break;
    }
    const rawTag = htmlStr.slice(tagStart, gt + 1);
    const body = htmlStr.slice(tagStart + 1, gt);
    const [tagName, isClose, isSelfClose] = parseTagName(body);
    if (tagName === "" || body.startsWith("!") || body.startsWith("?")) {
      out += rawTag;
    } else if (isClose) {
      const matchIdx = stack.lastIndexOf(tagName);
      if (matchIdx >= 0) {
        for (let k = stack.length - 1; k >= matchIdx; k--) {
          out += `</${stack[k]}>`;
        }
        stack.length = matchIdx;
      }
    } else {
      out += rawTag;
      if (!isSelfClose && !VOID_HTML_TAGS.has(tagName)) {
        stack.push(tagName);
      }
    }
    i = gt + 1;
  }

  for (let k = stack.length - 1; k >= 0; k--) {
    out += `</${stack[k]}>`;
  }
  return out + (truncated ? suffix : "");
};

export const _truncateInnerTextThenHealOuterHtml = limit => suffix => htmlStr => {
  if (limit < 0) return htmlStr;
  if (!htmlStr || htmlStr.trim() === "") return htmlStr;

  // In the browser, use native DOMParser with zero extra dependencies.
  if (typeof DOMParser !== "undefined") {
    const parser = new DOMParser();
    const doc = parser.parseFromString(htmlStr, "text/html");

    let remaining = limit;
    let truncated = false;

    const walk = node => {
      if (truncated) {
        node.parentNode.removeChild(node);
        return;
      }

      if (node.nodeType === 3) {
        const text = node.nodeValue;
        const len = text.length;
        if (len > remaining) {
          const spaceIdx = text.indexOf(" ", remaining);
          if (spaceIdx !== -1) {
            node.nodeValue = text.substring(0, spaceIdx);
          }
          remaining = 0;
          truncated = true;
        } else {
          remaining -= len;
        }
      } else {
        const children = Array.from(node.childNodes);
        children.forEach(walk);
      }
    };

    Array.from(doc.body.childNodes).forEach(walk);
    return doc.body.innerHTML + (truncated ? suffix : "");
  }

  // On Node.js (e.g. --single-target js fallback), run the pure scanner with zero jsdom dependency.
  return truncatePureJs(limit, suffix, htmlStr);
};

