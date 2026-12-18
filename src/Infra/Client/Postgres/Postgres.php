<?php
declare(strict_types=1);

namespace Infra\Client\Postgres;

use Amp\Postgres\PostgresConfig;
use Amp\Postgres\PostgresConnectionPool;
use Amp\Sql\SqlConnection;
use Amp\Sql\SqlConnectionPool;

function _createConnectionPoolHandle(
    string $host,
    int $port,
    string $database,
    string $user,
    string $password,
    int $idleTimeoutMs,
): PostgresConnectionPool {
    $config = new PostgresConfig($host, $port, $user, $password, $database);
    $maxConnections = 100;
    $idleTimeoutSeconds = \max(1, \intdiv($idleTimeoutMs, 1000));
    return new PostgresConnectionPool($config, $maxConnections, $idleTimeoutSeconds);
}

function _closeHandle(object $handle): void
{
    if (\method_exists($handle, 'close')) {
        $handle->close();
    }
}

function _query(callable $encodeJson, object $handle, string $query, array $parameters): array
{
    return executeQuery($handle, $query, $parameters, false, $encodeJson);
}

function _queryCount(callable $encodeJson, object $handle, string $query, array $parameters): int
{
    return executeQuery($handle, $query, $parameters, true, $encodeJson);
}

function _escapeIdentifier(string $identifier): string
{
    return '"' . \str_replace('"', '""', $identifier) . '"';
}

function _dedicate(object $pool): object
{
    if (!($pool instanceof SqlConnectionPool)) {
        return $pool;
    }
    // Amp exposes borrowing only through its protected pool operations.
    $borrow = \Closure::bind(static fn($pool) => $pool->pop(), null, \get_class($pool));
    return new class ($pool, $borrow($pool)) {
        private bool $released = false;

        public function __construct(private $pool, public $connection) {}

        public function release(): void
        {
            if ($this->released) {
                return;
            }
            $this->released = true;
            if (!($this->connection instanceof SqlConnection)) {
                return;
            }
            // Return closed connections too: Amp reclaims them when borrowing again.
            $returnConnection = \Closure::bind(
                static fn($pool, $connection) => $pool->push($connection),
                null,
                \get_class($this->pool),
            );
            try {
                $returnConnection($this->pool, $this->connection);
            } catch (\Throwable $error) {
                // A pool that has closed cannot accept the borrowed connection.
                $this->connection->close();
            }
        }

        public function __destruct()
        {
            $this->release();
        }
    };
}

function _release(object $handle): void
{
    if (\method_exists($handle, 'release')) {
        $handle->release();
    }
}

// ---------------------------------------------------------------------------
// Dynamic Foreign -> SQL parameter adapter (legacy JS / node-pg compatibility)
//
// Everything below exists only so b8x can keep multiple FFI backends
// (.js, .go, .php, .rs) side by side against the exact same unchanged
// Postgres.purs (`Array Foreign` and `$1`/`$2` node-pg contract) as a
// multi-target PureScript universality demo. That is never a constraint in a
// real project: a PHP-targeted project using Amp\Postgres directly would only
// need the FFI surface above.
// ---------------------------------------------------------------------------

function executeQuery(
    object $handle,
    string $query,
    array $parameters,
    bool $countOnly,
    callable $encodeJson,
): array|int {
    $parameters = \array_map(
        static fn(mixed $value): ?string => formatParameter($value, $encodeJson),
        $parameters,
    );
    [$query, $parameters] = prepareQuery($query, $parameters);
    $executor = isset($handle->connection) ? $handle->connection : $handle;

    while (true) {
        try {
            $result =
                $parameters === []
                    ? $executor->query($query)
                    : $executor->execute($query, $parameters);
            if ($countOnly) {
                return $result->getRowCount() ?? 0;
            }
            return \iterator_to_array($result, false);
        } catch (\Throwable $error) {
            // Preserve the pool's recovery from a poisoned, discarded connection.
            if (\str_contains($error->getMessage(), 'DISCARD ALL')) {
                continue;
            }
            throw $error;
        }
    }
}

function formatParameter(mixed $value, callable $encodeJson): ?string
{
    if (\is_object($value)) {
        return $encodeJson($value);
    }
    if (\is_bool($value)) {
        return $value ? 'true' : 'false';
    }
    if (\is_array($value)) {
        $elements = [];
        foreach ($value as $element) {
            if ($element === null) {
                $elements[] = 'NULL';
            } elseif (\is_array($element)) {
                $elements[] = formatParameter($element, $encodeJson);
            } else {
                $text = (string) formatParameter($element, $encodeJson);
                $elements[] = '"' . \str_replace(['\\', '"'], ['\\\\', '\\"'], $text) . '"';
            }
        }
        return '{' . \implode(',', $elements) . '}';
    }
    return $value === null ? null : (string) $value;
}

function prepareQuery(string $query, array $parameters): array
{
    if ($parameters === []) {
        return [$query, $parameters];
    }
    // Amp numbers parameters in their first occurrence order.
    $orderedParameters = [];
    $positions = [];
    $query = \preg_replace_callback(
        "/(['\"])(?:\\\\(?:\\\\|\\1)|(?!\\1).)*+\\1(*SKIP)(*FAIL)|\\$([0-9]+)/msxS",
        static function (array $matches) use (&$orderedParameters, &$positions, $parameters): string {
            if (!isset($matches[2])) {
                return $matches[0];
            }
            $originalPosition = (int) $matches[2];
            if (!isset($positions[$originalPosition])) {
                $orderedParameters[] = $parameters[$originalPosition - 1] ?? null;
                $positions[$originalPosition] = \count($orderedParameters);
            }
            return '$' . $positions[$originalPosition];
        },
        $query,
    );
    return [$query, $orderedParameters];
}
