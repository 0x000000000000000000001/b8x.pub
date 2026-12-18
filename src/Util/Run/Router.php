<?php
declare(strict_types=1);

namespace Util\Run;

#[\PhpursExport('empty')]
const EMPTY_ROUTER = [];

function _on(string $tag, callable $handler, array $dict): array
{
    $dict[$tag] = $handler;
    return $dict;
}

function _build(array $dict, callable $fallback, string $tag, mixed $value, mixed $original): mixed
{
    $handler = $dict[$tag] ?? null;
    if ($handler !== null) {
        return $handler($value);
    }
    return $fallback($original);
}
