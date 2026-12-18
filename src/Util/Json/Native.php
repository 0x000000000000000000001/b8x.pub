<?php
declare(strict_types=1);

namespace Util\Json;

function parseJSONImpl(callable $left, callable $right, string $str): mixed
{
    $decoded = \json_decode($str);
    if (\json_last_error() !== JSON_ERROR_NONE) {
        return $left(\json_last_error_msg());
    }
    return $right($decoded);
}
