<?php
declare(strict_types=1);

namespace Infra\Projection;

use Amp\Postgres\PostgresConfig;

function _tryAdvisoryLock(
    string $host,
    int $port,
    string $database,
    string $user,
    string $password,
    string $lockName,
): bool {
    static $lockConnections = [];

    $key = \json_encode([$host, $port, $database, $user, $lockName], JSON_THROW_ON_ERROR);
    if (isset($lockConnections[$key])) {
        return false;
    }

    // Reserve the name while connecting so concurrent callers cannot both win.
    $lockConnections[$key] = true;
    $connection = null;
    try {
        $config = new PostgresConfig($host, $port, $user, $password, $database);
        $connection = \Amp\Postgres\connect($config);
        $result = $connection->execute(
            'SELECT pg_try_advisory_lock(hashtext($1)) as locked',
            ['proj:' . $lockName],
        );
        $locked = ($result->fetchRow()['locked'] ?? false) === true;
    } catch (\Throwable $error) {
        $locked = false;
    }

    if ($locked) {
        // Losing this session releases the lock: stop projecting immediately.
        $connection->onClose(static function (): void {
            \fwrite(STDERR, "[ProjectorLock] Dedicated connection closed unexpectedly.\n");
            exit(1);
        });
        $lockConnections[$key] = $connection;
    } else {
        unset($lockConnections[$key]);
        $connection?->close();
    }

    return $locked;
}
