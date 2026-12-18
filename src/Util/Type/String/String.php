<?php
declare(strict_types=1);

namespace Util\Type\String;

function removeAccents(string $str): string
{
    if (\class_exists(\Transliterator::class)) {
        $transliterator = \Transliterator::create('Any-Latin; Latin-ASCII; [\u0300-\u036f] remove');
        if ($transliterator !== null) {
            return (string) $transliterator->transliterate($str);
        }
    }
    return (string) \iconv('UTF-8', 'ASCII//TRANSLIT//IGNORE', $str);
}

function upperCaseFirst(string $str): string
{
    if ($str === '') {
        return '';
    }
    return \mb_strtoupper(\mb_substr($str, 0, 1)) . \mb_substr($str, 1);
}

function lowerCaseFirst(string $str): string
{
    if ($str === '') {
        return '';
    }
    return \mb_strtolower(\mb_substr($str, 0, 1)) . \mb_substr($str, 1);
}
