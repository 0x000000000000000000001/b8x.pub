<?php
declare(strict_types=1);

namespace Util\Cookie;

function parse(string $str): array
{
    $cookies = [];
    foreach (\explode(';', $str) as $part) {
        $kv = \explode('=', $part, 2);
        if (\count($kv) !== 2) {
            continue;
        }
        $cookies[\trim($kv[0])] = \rawurldecode(\trim($kv[1]));
    }
    return $cookies;
}

function serializeImpl(
    string $name,
    string $val,
    int $maxAge,
    bool $httpOnly,
    string $path,
    bool $secure,
    string $sameSite,
    string $domain,
): string {
    $str = \rawurlencode($name) . '=' . \rawurlencode($val);
    $str .= '; Max-Age=' . $maxAge;
    if ($domain !== '') {
        $str .= '; Domain=' . $domain;
    }
    if ($path !== '') {
        $str .= '; Path=' . $path;
    }
    if ($httpOnly) {
        $str .= '; HttpOnly';
    }
    if ($secure) {
        $str .= '; Secure';
    }
    if ($sameSite !== '') {
        $str .= '; SameSite=' . \ucfirst(\strtolower($sameSite));
    }
    return $str;
}
