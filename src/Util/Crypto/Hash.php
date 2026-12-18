<?php
declare(strict_types=1);

namespace Util\Crypto;

function _md5(string $input): string
{
    return \hash('md5', $input);
}

function _sha256(string $input): string
{
    return \hash('sha256', $input);
}

function _xxhash64(string $input): string
{
    if (!\in_array('xxh64', \hash_algos(), true)) {
        throw new \RuntimeException('xxh64 is not available in this PHP build');
    }
    return \hash('xxh64', $input);
}

function hmacSha256(string $secret, string $message): string
{
    return \hash_hmac('sha256', $message, $secret);
}
