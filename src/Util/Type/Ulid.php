<?php
declare(strict_types=1);

namespace Util\Type;

use Symfony\Component\Uid\Ulid;

function _generateUlid(): string
{
    return \strtolower((new Ulid())->toBase32());
}

function _isValid(string $ulid): bool
{
    return Ulid::isValid($ulid);
}
