<?php
declare(strict_types=1);

namespace _\Config;

function publicEnvString(string $name): string
{
    $value = \getenv($name);
    return $value === false ? '' : $value;
}

function _publicConfig(): array
{
    return [
        'env' => publicEnvString('ENV'),
        'version' => publicEnvString('GIT_COMMIT'),
        'api' => [
            'host' => publicEnvString('API_DNS_LEVEL_3_GTE'),
        ],
        'ui' => [
            'host' => publicEnvString('DNS_LEVEL_2_GTE'),
            'dns' => [
                'level1' => publicEnvString('DNS_LEVEL_1'),
                'level2' => [
                    'a' => publicEnvString('DNS_LEVEL_2_a'),
                    'b' => publicEnvString('DNS_LEVEL_2_b'),
                ],
            ],
            'legacyHost' => publicEnvString('LEGACY_DNS_LEVEL_2_GTE'),
            'appId' => publicEnvString('UI_APP_ID'),
        ],
        'objectStorage' => [
            'urlBase' => publicEnvString('S3_URL_BASE'),
        ],
    ];
}
