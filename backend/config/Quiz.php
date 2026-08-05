<?php
// backend/config/Quiz.php
// ─── Shared JLPT level / quiz category vocabulary and validation ─────────────
declare(strict_types=1);

final class Quiz {
    public const LEVELS     = ['N1', 'N2', 'N3', 'N4', 'N5'];
    public const CATEGORIES = ['kanji', 'vocabulary', 'grammar', 'listening'];

    public static function isLevel(mixed $level): bool {
        return in_array($level, self::LEVELS, true);
    }

    public static function isCategory(mixed $category): bool {
        return in_array($category, self::CATEGORIES, true);
    }
}
