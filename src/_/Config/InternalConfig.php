<?php
declare(strict_types=1);

namespace _\Config;

// getenv() returns false for an unset variable, which would leak a boolean into
// a PureScript record of String fields.
function internalEnvString(string $name): string
{
    $value = \getenv($name);
    return $value === false ? '' : $value;
}

function internalEnvInt(string $name, int $default): int
{
    $value = internalEnvString($name);
    return $value === '' ? $default : (int) $value;
}

function _config(): array
{
    return [
        'name' => internalEnvString('APP_NAME'),
        'db' => [
            'store' => [
                'host' => internalEnvString('POSTGRES_HOST_STORE'),
                'directHost' => internalEnvString('POSTGRES_HOST'),
                'port' => internalEnvInt('POSTGRES_PORT', 0),
                'database' => internalEnvString('POSTGRES_DB_STORE'),
                'user' => internalEnvString('POSTGRES_USER'),
                'password' => internalEnvString('POSTGRES_PASSWORD'),
                'idleTimeoutMs' => internalEnvInt('POSTGRES_IDLE_TIMEOUT_MS', 10000),
            ],
            'storeLock' => [
                'host' => internalEnvString('POSTGRES_HOST_STORE_LOCK'),
                'directHost' => internalEnvString('POSTGRES_HOST'),
                'port' => internalEnvInt('POSTGRES_PORT', 0),
                'database' => internalEnvString('POSTGRES_DB_STORE'),
                'user' => internalEnvString('POSTGRES_USER'),
                'password' => internalEnvString('POSTGRES_PASSWORD'),
                'idleTimeoutMs' => internalEnvInt('POSTGRES_IDLE_TIMEOUT_MS', 2000),
            ],
            'edge' => [
                'host' => internalEnvString('POSTGRES_HOST_EDGE'),
                'directHost' => internalEnvString('POSTGRES_HOST'),
                'port' => internalEnvInt('POSTGRES_PORT', 0),
                'database' => internalEnvString('POSTGRES_DB_EDGE'),
                'user' => internalEnvString('POSTGRES_USER'),
                'password' => internalEnvString('POSTGRES_PASSWORD'),
                'idleTimeoutMs' => internalEnvInt('POSTGRES_IDLE_TIMEOUT_MS', 10000),
            ],
        ],
        'mq' => [
            'host' => internalEnvString('RABBITMQ_HOST'),
            'port' => internalEnvInt('RABBITMQ_PORT', 0),
            'user' => internalEnvString('RABBITMQ_USER'),
            'password' => internalEnvString('RABBITMQ_PASS'),
        ],
        'mail' => [
            'from' => [
                'name' => internalEnvString('MAIL_FROM_NAME'),
                'email' => [
                    'transaction' => internalEnvString('MAIL_FROM_TRANSACTION_EMAIL'),
                    'bug' => internalEnvString('MAIL_FROM_BUG_EMAIL'),
                    'newsletter' => internalEnvString('MAIL_FROM_NEWSLETTER_EMAIL'),
                ],
            ],
            'to' => [
                'bug' => internalEnvString('MAIL_TO_BUG_EMAIL'),
            ],
        ],
        'helloAsso' => [
            'clientId' => internalEnvString('HELLOASSO_CLIENT_ID'),
            'clientSecret' => internalEnvString('HELLOASSO_CLIENT_SECRET'),
            'webhookSecret' => internalEnvString('HELLOASSO_WEBHOOK_SECRET'),
        ],
        'aws' => [
            'region' => internalEnvString('AWS_REGION'),
            'ses' => [
                'region' => internalEnvString('AWS_REGION'),
                'accessKeyId' => internalEnvString('SES_ACCESS_KEY'),
                'secretAccessKey' => internalEnvString('SES_SECRET_ACCESS_KEY'),
            ],
            's3' => [
                'region' => internalEnvString('AWS_REGION'),
                'bucket' => internalEnvString('S3_BUCKET'),
                'accessKeyId' => internalEnvString('S3_ACCESS_KEY'),
                'secretAccessKey' => internalEnvString('S3_SECRET_ACCESS_KEY'),
                'urlBase' => internalEnvString('S3_URL_BASE'),
            ],
        ],
        'sendy' => [
            'licenseKey' => internalEnvString('SENDY_LICENSE_KEY'),
            'awsIam' => [
                'accessKeyId' => internalEnvString('SENDY_AWS_IAM_KEY'),
                'secretAccessKey' => internalEnvString('SENDY_AWS_IAM_SECRET'),
            ],
            'user' => internalEnvString('SENDY_USER'),
            'password' => internalEnvString('SENDY_PASSWORD'),
            'apiKey' => internalEnvString('SENDY_API_KEY'),
            'brandId' => internalEnvString('SENDY_BRAND_ID'),
            'listId' => internalEnvString('SENDY_LIST_ID'),
            'host' => internalEnvString('NEWS_DNS_LEVEL_3_GTE'),
        ],
        'auth' => [
            'pasetoLocalKey' => internalEnvString('AUTH_PASETO_LOCAL_KEY'),
        ],
        'mailchimp' => [
            'apiKey' => internalEnvString('MAILCHIMP_API_KEY'),
            'masterDraftId' => internalEnvString('MAILCHIMP_MASTER_DRAFT_ID'),
            'serverPrefix' => internalEnvString('MAILCHIMP_SERVER_PREFIX'),
        ],
    ];
}
