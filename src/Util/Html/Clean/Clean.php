<?php
declare(strict_types=1);

namespace Util\Html\Clean;

function _untag(
    bool $isWAll,
    array $wTags,
    bool $isBAll,
    array $bTags,
    bool $replaceWithSpace,
    string $str,
): string {
    $stripped = \preg_replace_callback(
        '/<\/?([a-zA-Z0-9:-]+)[^>]*>/',
        static function (array $matches) use (
            $isWAll,
            $wTags,
            $isBAll,
            $bTags,
            $replaceWithSpace,
        ): string {
            $tagName = \strtolower($matches[1]);
            $isWhitelisted = $isWAll || \in_array($tagName, $wTags, true);
            $isBlacklistedInWhitelist = $isBAll || \in_array($tagName, $bTags, true);
            if ($isWhitelisted && !$isBlacklistedInWhitelist) {
                return $matches[0];
            }
            return $replaceWithSpace ? ' ' : '';
        },
        $str,
    );
    if ($stripped === null) {
        throw new \RuntimeException('Failed to strip HTML tags');
    }
    return $stripped;
}
