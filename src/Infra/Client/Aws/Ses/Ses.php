<?php
declare(strict_types=1);

namespace Infra\Client\Aws\Ses;

use Aws\Ses\SesClient;

function _createInnerClient(
    string $region,
    string $accessKeyId,
    string $secretAccessKey,
): SesClient {
    return new SesClient([
        'region' => $region,
        'version' => 'latest',
        'credentials' => ['key' => $accessKeyId, 'secret' => $secretAccessKey],
    ]);
}

function _sendMailImpl(
    SesClient $client,
    string $fromName,
    string $fromEmail,
    string $toName,
    string $toEmail,
    string $subject,
    string $text,
    string $html,
): void {
    $body = [];
    if ($html !== '') {
        $body['Html'] = ['Charset' => 'UTF-8', 'Data' => $html];
    }
    if ($text !== '') {
        $body['Text'] = ['Charset' => 'UTF-8', 'Data' => $text];
    }

    $destination = $toName !== '' ? "{$toName} <{$toEmail}>" : $toEmail;
    $source = $fromName !== '' ? "{$fromName} <{$fromEmail}>" : $fromEmail;

    $client->sendEmail([
        'Destination' => ['ToAddresses' => [$destination]],
        'Message' => [
            'Body' => $body,
            'Subject' => ['Charset' => 'UTF-8', 'Data' => $subject],
        ],
        'Source' => $source,
    ]);
}
