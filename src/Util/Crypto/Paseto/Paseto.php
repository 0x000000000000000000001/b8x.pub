<?php
declare(strict_types=1);

namespace Util\Crypto\Paseto;

use ParagonIE\Paseto\Builder;
use ParagonIE\Paseto\Keys\SymmetricKey;
use ParagonIE\Paseto\Parser;
use ParagonIE\Paseto\Protocol\Version3;
use ParagonIE\Paseto\ProtocolCollection;

function encryptV3LocalImpl(string $keyHex, mixed $payload, string $expiresIn): string
{
    $protocol = new Version3();
    $sharedKey = new SymmetricKey(\hex2bin($keyHex), $protocol);
    $builder = Builder::getLocal($sharedKey, $protocol);
    foreach ((array) $payload as $claim => $value) {
        $builder->set($claim, $value);
    }
    if (\preg_match('/^(\d+)([hdm])$/', $expiresIn, $matches)) {
        $duration = $matches[1];
        $unit = match ($matches[2]) {
            'h' => 'hours',
            'd' => 'days',
            'm' => 'minutes',
        };
        $builder->setExpiration((new \DateTime())->modify("+{$duration} {$unit}"));
    }
    return $builder->toString();
}

function decryptV3LocalImpl(string $keyHex, string $token): array
{
    $protocol = new Version3();
    $sharedKey = new SymmetricKey(\hex2bin($keyHex), $protocol);
    $parser = Parser::getLocal($sharedKey, new ProtocolCollection($protocol));
    return $parser->parse($token)->getClaims();
}
