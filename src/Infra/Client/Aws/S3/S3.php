<?php
declare(strict_types=1);

namespace Infra\Client\Aws\S3;

use Amp\Http\Client\HttpClientBuilder;
use Amp\Http\Client\Request;
use Aws\S3\Exception\S3Exception;
use Aws\S3\S3Client;

function _createInnerClient(
    string $region,
    string $accessKeyId,
    string $secretAccessKey,
): S3Client {
    return new S3Client([
        'version' => 'latest',
        'region' => $region,
        'credentials' => ['key' => $accessKeyId, 'secret' => $secretAccessKey],
    ]);
}

function _uploadUrlContentImpl(
    S3Client $client,
    string $bucket,
    bool $isPublic,
    string $bucketDirectory,
    bool $autocropBlackWhite,
    bool $autocropTransparent,
    string $url,
    callable $mimeTypeToExtension,
): array {
    $httpClient = HttpClientBuilder::buildDefault();
    $request = new Request($url);
    $request->setHeader('User-Agent', 'Mozilla/5.0');

    $response = $httpClient->request($request);
    $body = $response->getBody()->buffer();

    if ($body === '') {
        throw new \Exception("Failed to fetch image from {$url}");
    }

    $finfo = new \finfo(FILEINFO_MIME_TYPE);
    $mimeType = (string) $finfo->buffer($body);

    if (\str_contains($mimeType, 'text/html')) {
        throw new \Exception('Skipping HTML content for S3 upload');
    }

    $dimensions = @\getimagesizefromstring($body);
    if ($dimensions === false) {
        throw new \RuntimeException("Cannot determine image dimensions for {$url}");
    }
    [$width, $height] = $dimensions;

    if (\str_starts_with($mimeType, 'image/') && \function_exists('imagecreatefromstring')) {
        $img = @\imagecreatefromstring($body);
        if ($img !== false) {
            $cropped = false;
            if ($autocropBlackWhite) {
                $croppedImg = \imagecropauto($img, IMG_CROP_WHITE);
                if ($croppedImg !== false) {
                    $img = $croppedImg;
                    $cropped = true;
                }
                $croppedImg = \imagecropauto($img, IMG_CROP_BLACK);
                if ($croppedImg !== false) {
                    $img = $croppedImg;
                    $cropped = true;
                }
            }
            if ($autocropTransparent) {
                $croppedImg = \imagecropauto($img, IMG_CROP_TRANSPARENT);
                if ($croppedImg !== false) {
                    $img = $croppedImg;
                    $cropped = true;
                }
            }
            $width = \imagesx($img);
            $height = \imagesy($img);

            if ($cropped) {
                \ob_start();
                if ($mimeType === 'image/png') {
                    \imagepng($img);
                } elseif ($mimeType === 'image/webp') {
                    \imagewebp($img);
                } elseif ($mimeType === 'image/jpeg') {
                    \imagejpeg($img);
                } else {
                    \imagepng($img);
                }
                $body = (string) \ob_get_clean();
            }
            \imagedestroy($img);
        }
    }

    $extension = $mimeTypeToExtension($mimeType);
    $hash = \hash('sha256', $body);
    $prefix = $isPublic ? 'public' : 'private';
    $key = "{$prefix}/{$bucketDirectory}/{$hash}.{$extension}";

    $exists = false;
    try {
        $client->headObject([
            'Bucket' => $bucket,
            'Key' => $key,
        ]);
        $exists = true;
    } catch (S3Exception $e) {
        // Preserve the existing fallback: upload when the head request fails.
    }

    if (!$exists) {
        $client->putObject([
            'Bucket' => $bucket,
            'Key' => $key,
            'Body' => $body,
            'ContentType' => $mimeType,
        ]);
    }

    return [
        'src' => $key,
        'hash' => $hash,
        'mimeType' => $mimeType,
        'size' => \strlen($body),
        'dimensions' => ['width' => $width, 'height' => $height],
    ];
}

function _uploadHtmlUrlContentsImpl(
    S3Client $client,
    string $bucket,
    bool $isPublic,
    string $bucketDirectory,
    callable $mimeTypeToExtension,
    bool $shouldRelativize,
    string $host,
    string $legacyHost,
    string $contentHtml,
): string {
    // HTML image rewriting is not implemented by this PHP adapter yet.
    return $contentHtml;
}
