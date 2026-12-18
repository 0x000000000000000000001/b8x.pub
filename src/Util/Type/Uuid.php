<?php
declare(strict_types=1);

namespace Util\Type;

use Symfony\Component\Uid\Uuid;

function _generateV7Uuid(): string
{
    return Uuid::v7()->toRfc4122();
}
