<?php
// backend/config/load_env.php
// ─── Shared .env loader for the CLI crons ────────────────────────────────────
// Every cron used to inline its own copy of this loop. They all shared one
// gap: values were never unquoted, so a quoted secret (the usual way to write
// a one-line PEM key, APPLE_ASA_PRIVATE_KEY="-----BEGIN...\n...") reached
// openssl with the quotes still attached and failed to parse.
declare(strict_types=1);

function load_env(?string $envFile = null): void {
    $envFile ??= dirname(__DIR__) . '/.env';
    if (!file_exists($envFile)) return;

    foreach (file($envFile, FILE_IGNORE_NEW_LINES | FILE_SKIP_EMPTY_LINES) as $line) {
        $line = trim($line);
        if ($line === '' || str_starts_with($line, '#')) continue;
        if (!str_contains($line, '=')) continue;

        [$k, $v] = explode('=', $line, 2);
        $k = trim($k);
        $v = trim($v);
        if (strlen($v) >= 2
            && ($v[0] === '"' || $v[0] === "'")
            && $v[strlen($v) - 1] === $v[0]) {
            $v = substr($v, 1, -1);
        }
        if ($k === '') continue;

        $_ENV[$k] = $v;
        putenv("$k=$v");
    }
}
