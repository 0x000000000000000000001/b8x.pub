<?php
declare(strict_types=1);

namespace Core\Mod\Article\Content\Excerpt;

function _truncateInnerTextThenHealOuterHtml(int $limit, string $suffix, string $htmlStr): string
{
    if ($limit < 0 || \trim($htmlStr) === '') {
        return $htmlStr;
    }

    $dom = new \DOMDocument();
    $internalErrors = \libxml_use_internal_errors(true);
    $dom->loadHTML(
        '<?xml encoding="utf-8" ?>' . $htmlStr,
        LIBXML_HTML_NOIMPLIED | LIBXML_HTML_NODEFDTD | LIBXML_NOERROR | LIBXML_NOWARNING,
    );
    \libxml_use_internal_errors($internalErrors);

    $remaining = $limit;
    $truncated = false;

    $walk = static function (\DOMNode $node) use (&$walk, &$remaining, &$truncated): void {
        if ($truncated) {
            $node->parentNode?->removeChild($node);
            return;
        }

        if ($node->nodeType === XML_TEXT_NODE) {
            $text = (string) $node->nodeValue;
            $len = \mb_strlen($text);
            if ($len > $remaining) {
                $spaceIdx = \mb_strpos($text, ' ', $remaining);
                if ($spaceIdx !== false) {
                    $node->nodeValue = \mb_substr($text, 0, $spaceIdx);
                }
                $remaining = 0;
                $truncated = true;
            } else {
                $remaining -= $len;
            }
        } else {
            // Collect children first because removing nodes mutates childNodes.
            $children = [];
            foreach ($node->childNodes as $child) {
                $children[] = $child;
            }
            foreach ($children as $child) {
                $walk($child);
            }
        }
    };

    foreach ($dom->childNodes as $node) {
        $walk($node);
    }

    $out = '';
    foreach ($dom->childNodes as $node) {
        $out .= (string) $dom->saveHTML($node);
    }

    $out = \str_replace('<?xml encoding="utf-8" ?>', '', $out);
    return $out . ($truncated ? $suffix : '');
}

