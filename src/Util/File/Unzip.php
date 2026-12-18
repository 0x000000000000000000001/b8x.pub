<?php
declare(strict_types=1);

namespace Util\File;

function withZip(string $zipContent, callable $action): mixed
{
    $temporaryFile = \tempnam(\sys_get_temp_dir(), 'zip');
    if ($temporaryFile === false) {
        throw new \RuntimeException('Failed to create temporary ZIP file');
    }
    $zip = null;
    $opened = false;
    try {
        $zip = new \ZipArchive();
        if (\file_put_contents($temporaryFile, $zipContent) === false) {
            throw new \RuntimeException('Failed to write temporary ZIP file');
        }
        $opened = $zip->open($temporaryFile) === true;
        if (!$opened) {
            throw new \RuntimeException('Failed to open ZIP');
        }
        return $action($zip);
    } finally {
        if ($opened) {
            $zip->close();
        }
        \unlink($temporaryFile);
    }
}

function _unzipGoogleSheetAndExtractHtml(string $filename, string $zipContent): string
{
    return withZip($zipContent, static function (\ZipArchive $zip) use ($filename): string {
        $targetName = $filename . '.html';
        for ($index = 0; $index < $zip->numFiles; $index++) {
            $name = $zip->getNameIndex($index);
            if ($name === false) {
                continue;
            }
            $matches =
                $filename === '' ? \str_ends_with($name, '.html') : $name === $targetName;
            if ($matches) {
                $content = $zip->getFromIndex($index);
                if ($content === false) {
                    throw new \RuntimeException('Failed to read HTML file in ZIP');
                }
                return $content;
            }
        }
        throw new \RuntimeException('File not found in ZIP');
    });
}

function _unzipToDirectory(string $outputPath, string $zipContent): void
{
    withZip($zipContent, static function (\ZipArchive $zip) use ($outputPath): void {
        if (!$zip->extractTo($outputPath)) {
            throw new \RuntimeException('Failed to extract ZIP');
        }
    });
}
