<?php
declare(strict_types=1);

namespace Infra\Hash;

function _xxhash64(string $input): string
{
    $hex = \ltrim(\hash('xxh64', $input), '0');
    return $hex === '' ? '0' : $hex;
}
