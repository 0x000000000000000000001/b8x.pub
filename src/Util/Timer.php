<?php
declare(strict_types=1);

namespace Util;

use Revolt\EventLoop;

function setIntervalImpl(int $ms, callable $callback): string
{
    return EventLoop::repeat($ms / 1000, static function () use ($callback): void {
        $callback();
    });
}

function clearIntervalImpl(string $id): void
{
    EventLoop::cancel($id);
}
