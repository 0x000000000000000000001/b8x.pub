<?php
declare(strict_types=1);

namespace Util\File;

function _rootDirAbsolutePath(): string
{
    $beforeOutput = \preg_split('#/(?:\.octopurs|output)/#', __DIR__)[0];
    $rootDir = \preg_replace('#/run/bak/(js|php)$#', '', $beforeOutput);
    return $rootDir . '/';
}
