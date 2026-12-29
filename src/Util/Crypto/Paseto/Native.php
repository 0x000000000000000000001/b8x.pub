<?php
declare(strict_types=1);

namespace Util\Crypto\Paseto;

use ParagonIE\Paseto\Builder;
use ParagonIE\Paseto\Keys\SymmetricKey;
use ParagonIE\Paseto\Parser;
use ParagonIE\Paseto\Protocol\Version3;
use ParagonIE\Paseto\ProtocolCollection;

function encryptV3LocalJson(string $keyHex, string $payloadJson, string $expiresIn): string
{
    try {
        if (\strlen($keyHex) !== 64 || !\ctype_xdigit($keyHex)) {
            return 'ERR:Paseto V3 local key must be exactly 32 bytes (64 hex characters)';
        }
        $rawKey = \hex2bin($keyHex);
        if ($rawKey === false || \strlen($rawKey) !== 32) {
            return 'ERR:Paseto V3 local key must be exactly 32 bytes (64 hex characters)';
        }
        $decoded = \json_decode($payloadJson, true, 512, JSON_THROW_ON_ERROR);
        if (!\is_array($decoded)) {
            return 'ERR:Paseto payload must be a JSON object';
        }

        $protocol = new Version3();
        $sharedKey = new SymmetricKey($rawKey, $protocol);
        $builder = Builder::getLocal($sharedKey, $protocol)->setIssuedAt();
        foreach ($decoded as $claim => $value) {
            $builder->set((string) $claim, $value);
        }
        if (\preg_match('/^(\d+)([hdms])$/', $expiresIn, $matches)) {
            $duration = $matches[1];
            $unit = match ($matches[2]) {
                'h' => 'hours',
                'd' => 'days',
                'm' => 'minutes',
                's' => 'seconds',
            };
            $builder->setExpiration((new \DateTimeImmutable())->modify("+{$duration} {$unit}"));
        }
        return 'OK:' . $builder->toString();
    } catch (\Throwable $e) {
        return 'ERR:' . $e->getMessage();
    }
}


function decryptV3LocalJson(string $keyHex, string $token): string
{
    try {
        if (\strlen($keyHex) !== 64 || !\ctype_xdigit($keyHex)) {
            return 'ERR:Paseto V3 local key must be exactly 32 bytes (64 hex characters)';
        }
        $rawKey = \hex2bin($keyHex);
        if ($rawKey === false || \strlen($rawKey) !== 32) {
            return 'ERR:Paseto V3 local key must be exactly 32 bytes (64 hex characters)';
        }
        $protocol = new Version3();
        $sharedKey = new SymmetricKey($rawKey, $protocol);
        $parser = Parser::getLocal($sharedKey, new ProtocolCollection($protocol));
        $claims = $parser->parse($token)->getClaims();
        return 'OK:' . \json_encode($claims, JSON_THROW_ON_ERROR);
    } catch (\Throwable $e) {
        return 'ERR:' . $e->getMessage();
    }
}

