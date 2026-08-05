#!/usr/bin/env php
<?php
// backend/cron/subscription_renewal_check.php
// Crontab: 30 3 * * * /usr/bin/php /var/www/nipino-manabu/backend/cron/subscription_renewal_check.php >> /var/log/nipino_cron.log 2>&1
//
// Without this, a subscriber's entitlement only ever updated when their
// client happened to resubmit a fresh receipt — which doesn't happen
// automatically on renewal, so a real paying subscriber who didn't reopen
// the Store screen around their renewal date could silently lose access
// despite being charged. This re-checks anyone whose subscription is near
// its stored expiry directly against Apple/Google and updates the DB.
//
// Apple needs APPLE_ASA_KEY_ID/APPLE_ASA_ISSUER_ID/APPLE_ASA_PRIVATE_KEY in
// .env — if absent, Apple subscriptions are skipped (logged, not fatal).
// Google needs GOOGLE_SERVICE_ACCOUNT_JSON, already configured for
// purchase validation, so no extra setup there.
declare(strict_types=1);

if (PHP_SAPI !== 'cli') { http_response_code(403); exit('Forbidden'); }

require_once dirname(__DIR__) . '/config/load_env.php';
load_env();

require_once dirname(__DIR__) . '/config/Database.php';
require_once dirname(__DIR__) . '/middleware/Auth.php';
require_once __DIR__ . '/../api/store.php'; // guarded — see the PHP_SAPI check in store.php

// A slow run must not overlap the next night's, or the same subscription gets
// checked (and logged) twice concurrently.
$lock = fopen(sys_get_temp_dir() . '/nipino_subscription_renewal.lock', 'c');
if ($lock === false || !flock($lock, LOCK_EX | LOCK_NB)) {
    fwrite(STDERR, "Another subscription renewal check is already running; exiting.\n");
    exit(0);
}

$db  = Database::connect();
$cfg = require dirname(__DIR__) . '/config/config.php';
$log = fn(string $m) => print('[' . date('Y-m-d H:i:s') . '] ' . $m . PHP_EOL);
$log('=== Subscription renewal check START ===');

// Window: expiring within the next day, or expired within the last 30 days.
// The lower bound is deliberately generous: a subscriber who renews while the
// cron is down (or while a store API is erroring) must still be picked up on a
// later run rather than falling out of the window and losing access forever.
// subscription_last_checked_at keeps that from re-polling the same lapsed rows
// more than once a day.
$stmt = $db->query(
    "SELECT id, subscription_platform, subscription_product_id,
            subscription_apple_original_txn_id, subscription_google_purchase_token,
            subscription_expires_at
     FROM users
     WHERE subscription_expires_at IS NOT NULL
       AND subscription_expires_at BETWEEN NOW() - INTERVAL '30 days' AND NOW() + INTERVAL '1 day'
       AND (subscription_last_checked_at IS NULL
            OR subscription_last_checked_at < NOW() - INTERVAL '20 hours')"
);
$candidates = $stmt->fetchAll();
$log('Candidates: ' . count($candidates));

$checked = 0; $updated = 0; $renewed = 0; $skipped = 0; $errors = 0;

$markChecked = $db->prepare('UPDATE users SET subscription_last_checked_at=NOW() WHERE id=?');

foreach ($candidates as $u) {
    $userId   = (int) $u['id'];
    $platform = $u['subscription_platform'];

    try {
        if ($platform === 'ios') {
            $originalTxnId = $u['subscription_apple_original_txn_id'];
            if (!$originalTxnId) { $skipped++; continue; }
            $result = checkAppleSubscriptionStatus($originalTxnId);
            $token  = $originalTxnId;
        } elseif ($platform === 'android') {
            $token = $u['subscription_google_purchase_token'];
            if (!$token) { $skipped++; continue; }
            $result = verifyGoogleReceipt($token, $u['subscription_product_id'], true);
        } else {
            $skipped++; continue;
        }
        $checked++;
        $markChecked->execute([$userId]);

        $newExpiry = $result['expires_at'] ?? null;
        if (!$newExpiry) continue;

        // The stored value comes back from Postgres as a TIMESTAMPTZ string
        // ('... +00'), the fresh one as plain 'Y-m-d H:i:s' UTC — comparing
        // them as strings would report a change on every single run.
        $oldTs = strtotime((string) $u['subscription_expires_at']);
        $newTs = strtotime($newExpiry . ' UTC');
        if ($newTs === $oldTs) continue;

        $productId = $u['subscription_product_id'];
        // Only a forward move is a renewal; a backward move (Apple correcting
        // a date, a refund shortening the term) just updates the entitlement.
        $isRenewal    = $newTs > $oldTs;
        $coinsToGrant = $isRenewal
            ? (int) ($cfg['iap_products'][$productId]['coins'] ?? 0)
            : 0;

        $db->beginTransaction();
        try {
            $db->prepare('UPDATE users SET subscription_expires_at=? WHERE id=?')
               ->execute([$newExpiry, $userId]);

            if ($coinsToGrant > 0) {
                // Each renewal period grants the product's coins, exactly like
                // the initial purchase in handleValidate() did — previously a
                // subscriber got coins in month 1 and nothing afterwards while
                // still being charged. Keying the receipt_hash on the renewal's
                // expiry makes the UNIQUE constraint the idempotency guard, so
                // a re-run (or an overlapping run) can't double-grant.
                $renewalHash = hash('sha256', $token . '|renewal|' . $newExpiry);
                $insert = $db->prepare(
                    'INSERT INTO iap_purchases
                     (user_id, product_id, platform, receipt_hash, coins_granted)
                     VALUES (?,?,?,?,?)
                     ON CONFLICT (receipt_hash) DO NOTHING'
                );
                $insert->execute([$userId, $productId, $platform, $renewalHash, $coinsToGrant]);

                // 0 rows means this renewal period was already granted.
                if ($insert->rowCount() > 0) {
                    $db->prepare('UPDATE users SET coins=coins+? WHERE id=?')
                       ->execute([$coinsToGrant, $userId]);
                    $renewed++;
                } else {
                    $coinsToGrant = 0;
                }
            }

            $db->commit();
        } catch (\Throwable $e) {
            $db->rollBack();
            throw $e;
        }

        $updated++;
        $log("User $userId ($platform): expires_at {$u['subscription_expires_at']} -> $newExpiry"
             . ($coinsToGrant > 0 ? " (+$coinsToGrant coins for the new period)" : ''));
    } catch (\Throwable $e) {
        $errors++;
        $log("User $userId ($platform) ERROR: " . $e->getMessage());
    }
}

$log("Checked: $checked, Updated: $updated, Renewal grants: $renewed, "
     . "Skipped (no token stored): $skipped, Errors: $errors");
$log('=== Subscription renewal check END ===');

flock($lock, LOCK_UN);
fclose($lock);
