<?php
declare(strict_types=1);

namespace Inter\Cli\_\Util;

use Revolt\EventLoop;

function keepMainAlive(): void
{
    // Match the referenced interval in KeepAlive.js; PHPurs runs Revolt after main.
    EventLoop::repeat(10.0, static function (): void {});
}
