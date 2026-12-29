<?php
declare(strict_types=1);

namespace Infra\Embed;

// Fallback for --single-target php / standalone phpurs without @Python worker.
function embedOneImpl(string $text): array
{
    return [];
}

function embedBatchImpl(array $texts): array
{
    return \array_map(static fn(string $_): array => [], $texts);
}
