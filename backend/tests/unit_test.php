<?php
// backend/tests/unit_test.php
// ─── Pure unit tests — no network, no DB, safe to run in CI ──────────────────
// Covers the two pieces of payment-path plumbing that fail silently and are
// impossible to spot by reading a log: the .env loader (a mis-parsed value
// yields an unparseable PEM) and the ES256 DER->raw signature conversion (a
// malformed signature yields an opaque 401 from Apple).
//   php backend/tests/unit_test.php
declare(strict_types=1);

require_once dirname(__DIR__) . '/config/load_env.php';
require_once dirname(__DIR__) . '/api/store.php';

$pass = 0; $fail = 0;
function check(string $name, bool $ok, string $detail = ''): void {
    global $pass, $fail;
    if ($ok) { $pass++; echo "  PASS  $name\n"; }
    else     { $fail++; echo "  FAIL  $name" . ($detail ? " — $detail" : '') . "\n"; }
}

// ── load_env() ───────────────────────────────────────────────────────────────
$tmp = tempnam(sys_get_temp_dir(), 'env');
file_put_contents($tmp, implode("\n", [
    '# a comment',
    'PLAIN=value',
    'SPACED =  spaced value  ',
    'DQUOTED="-----BEGIN PRIVATE KEY-----\nMIG\n-----END PRIVATE KEY-----\n"',
    "SQUOTED='single'",
    'WITH_EQUALS=a=b=c',
    'EMPTY=',
    'NOT_A_PAIR',
]));
load_env($tmp);
unlink($tmp);

check('load_env keeps plain values', ($_ENV['PLAIN'] ?? null) === 'value');
check('load_env trims whitespace', ($_ENV['SPACED'] ?? null) === 'spaced value');
check('load_env strips double quotes (PEM one-liners)',
    ($_ENV['DQUOTED'] ?? null) === '-----BEGIN PRIVATE KEY-----\nMIG\n-----END PRIVATE KEY-----\n',
    var_export($_ENV['DQUOTED'] ?? null, true));
check('load_env strips single quotes', ($_ENV['SQUOTED'] ?? null) === 'single');
check('load_env keeps = inside values', ($_ENV['WITH_EQUALS'] ?? null) === 'a=b=c');
check('load_env allows empty values', ($_ENV['EMPTY'] ?? null) === '');
check('load_env ignores lines without =', !array_key_exists('NOT_A_PAIR', $_ENV));

// ── derEcdsaSignatureToRaw() ─────────────────────────────────────────────────
// Sign with a real P-256 key so the DER input is genuine rather than a fixture
// that could drift from what openssl actually emits.
$key = openssl_pkey_new(['private_key_type' => OPENSSL_KEYTYPE_EC, 'curve_name' => 'prime256v1']);
if ($key === false) {
    check('openssl can generate a P-256 key', false, 'ext-openssl missing EC support');
} else {
    // 64 signatures is enough to hit the short-r/short-s cases (~1 in 256 each)
    // that a naive left-pad or a missing pad would get wrong.
    $allCorrect = true;
    for ($i = 0; $i < 64; $i++) {
        openssl_sign("message $i", $der, $key, OPENSSL_ALGO_SHA256);
        $raw = derEcdsaSignatureToRaw($der, 32);
        if ($raw === null || strlen($raw) !== 64) { $allCorrect = false; break; }
    }
    check('derEcdsaSignatureToRaw always returns 64 bytes for P-256', $allCorrect);
}

check('derEcdsaSignatureToRaw rejects a non-SEQUENCE', derEcdsaSignatureToRaw("\x02\x01\x00", 32) === null);
check('derEcdsaSignatureToRaw rejects truncated input', derEcdsaSignatureToRaw("\x30", 32) === null);
check('derEcdsaSignatureToRaw rejects an over-long component',
    derEcdsaSignatureToRaw("\x30\x08\x02\x06" . str_repeat("\x11", 6) . "\x02\x00", 4) === null);

echo "\n$pass passed, $fail failed\n";
exit($fail === 0 ? 0 : 1);
