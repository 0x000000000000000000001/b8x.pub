<?php
declare(strict_types=1);

namespace Infra\EventStore\Postgres;

function generateLockKeyStr(): string
{
    static $processId = null;
    static $counter = 0;

    $processId ??= \str_pad((string) \random_int(0, 999), 3, '0', STR_PAD_LEFT);
    $counter = ($counter + 1) % 1000;
    $counterStr = \str_pad((string) $counter, 3, '0', STR_PAD_LEFT);
    $timeMs = (string) \floor(\microtime(true) * 1000);
    return $timeMs . $processId . $counterStr;
}
