<?php
// backend/config/Response.php
// ─── Shared JSON response helper used by every api/*.php endpoint ─────────────
declare(strict_types=1);

if (!function_exists('respond')) {
    function respond(int $code, bool $ok, string $msg, array $data = []): void {
        http_response_code($code);
        echo json_encode(array_merge(['success' => $ok, 'message' => $msg], $data),
            JSON_UNESCAPED_UNICODE);
    }
}
