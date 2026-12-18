<?php
declare(strict_types=1);

namespace Inter\Api\Membership;

function appendHeaderImpl(string $name, string $value, object $res): void
{
    if (!isset($res->headers[$name])) {
        $res->headers[$name] = $value;
        return;
    }
    if (\is_array($res->headers[$name])) {
        $res->headers[$name][] = $value;
    } else {
        $res->headers[$name] = [$res->headers[$name], $value];
    }
}

function nowIso(): string
{
    return (new \DateTimeImmutable('now', new \DateTimeZone('UTC')))->format('Y-m-d\TH:i:s.v\Z');
}
