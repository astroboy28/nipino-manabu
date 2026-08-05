# Security audit — 2026-08

Scope: whole repository — `backend/` (PHP API, admin panel, web store, cron,
`.htaccess`), the Flutter client under `lib/`, and the Android/iOS build
configuration. Focus areas: hardcoded secrets, SQL injection, unvalidated
input, dependencies, CORS, debug/test endpoints, authentication and
authorization.

Severity is impact-based: **critical** = unauthenticated remote compromise or
data loss, **high** = privilege escalation or bypass of a security control,
**medium** = needs a precondition or leaks non-trivial information, **low** =
hardening.

---

## Fixed in this change

### 1. `tests/integration_test.php` was reachable over HTTP — high

`backend/tests/integration_test.php` is a mutating black-box suite: it
registers accounts, logs in, submits quizzes, creates duels and challenges. It
had no `PHP_SAPI` guard (unlike every script in `backend/cron/`), and
`backend/.htaccess` blocked `cron/` but not `tests/`. `backend/` is the
deployed document root, so `GET /tests/integration_test.php` ran the whole
suite against that host — a remotely triggerable write plus a verbose dump of
internal API behavior in the response body.

Fixed: added the `PHP_SAPI !== 'cli'` guard to the script and a
`RewriteRule ^tests/ - [F,L]` to `.htaccess`.

### 2. Rate limiter failed open when Redis was down — high

`RateLimiter::redis()` returned a stub whose `exec()` always reported a count
of `0`, so every limit check passed while Redis was unreachable. That is the
only brute-force control in front of `auth/login` (5/IP/5min, 10/email/15min),
`auth/register`, `auth/forgot-password` and `account/export` — a Redis outage
silently became an unlimited credential-stuffing and password-reset-spam
window, with only a line in the error log to say so.

Fixed: `RateLimiter::allow()` now degrades to a lock-protected local
fixed-window counter (`allowFile()`) instead of allowing everything. The
counter is per-web-server rather than cluster-wide, so the effective limit is
`maxRequests × app servers` — bounded, unlike allow-all — and it denies if it
cannot even write its counter file. The Redis path is unchanged.

### 3. Stored XSS in the admin panel — high

`backend/admin/index.html` built its tables with `innerHTML` and interpolated
API values raw: `username`, `email`, `ban_reason`, `question_text`, answer
options, `audio_url` (into an `src` attribute), and error-log `context` /
`message` (only `<` was replaced there). Usernames also went into
`onclick="…('${u.username}')"` handlers escaped only for `'`.

`question_text`, options, `ban_reason` and `audio_url` are free-form and
`error_log.message` records attacker-influenced values, so a payload stored
through any of those paths executed in the browser session that holds an admin
JWT — and that token lives in `localStorage` (see finding 9), so it is readable
from the injected script.

Fixed: added `esc()` (HTML), `escJs()` (JS-string-inside-HTML-attribute) and
`escUrl()` (http/https-only, blocking `javascript:`/`data:` media URLs) and
applied them to every interpolated API value in the dashboard, users,
questions, and logs views.

### 4. Client-controlled path segments in Play/StoreKit receipt validation — medium

`verifyGoogleReceipt()` interpolated `$purchaseToken` and `$productId`
straight into the Play Developer API URL path, and
`checkAppleSubscriptionStatus()` did the same with `$originalTransactionId`.
A token containing `/`, `..` or `?` rewrites the request path, pointing
verification at a different Play/StoreKit resource than the one being
validated — the wrong primitive to leave in the code path that decides whether
a purchase is genuine.

Fixed: every interpolated segment is `rawurlencode()`d.

### 5. Admin audio upload trusted the client filename — medium

`admin.php` `upload-audio` derived the stored extension from
`pathinfo($file['name'])`, never sniffed the content, never checked
`$_FILES['audio']['error']`, had no size cap, and named the file with
`uniqid()` — then wrote it to `backend/audio/`, which is served over HTTP. An
admin-authenticated request could put an arbitrary payload in the webroot under
an attacker-chosen extension (`clip.mp3.php`, depending on server handler
config). `media.php` already did this correctly; this endpoint did not.

Fixed: extension is derived from `mime_content_type()` against an audio
allowlist, `UPLOAD_ERR_OK` is required, an 8 MB cap is enforced, and the
filename comes from `random_bytes()`.

### 6. Internal command output returned to the client — low

`admin.php` `generate-tts` returned raw `shell_exec` stderr (`'TTS generation
failed: ' . $result`) — Python tracebacks, module versions, absolute server
paths. Now logged via `error_log()` with a generic message returned.

### 7. Public `/health` exposed the exact PHP patch level — low

`Monitor::healthCheck()` reported `PHP_VERSION` on an endpoint that is
deliberately unauthenticated for load balancers and uptime monitors. Removed;
`database`/`redis`/`time`/`version` are unchanged (the `cron/healthcheck_alert`
consumer does not read the PHP field).

### 8. Missing `Vary: Origin`, and DB value interpolated into SQL — low

- `Auth::securityHeaders()` reflected an allowlisted `Origin` into
  `Access-Control-Allow-Origin` without `Vary: Origin`, so any shared cache in
  front of the API could serve one origin's response to another. Added.
- `duel.php` `handleGetRoom()` interpolated `$room['status']` (a DB value, not
  user input — no live injection) into the SQL text. Now a bound parameter.

---

## Reported, not changed

### 9. Admin JWT in `localStorage` — medium

`backend/admin/index.html` keeps the admin access token in
`localStorage['nm_admin_token']`, which any script on that origin can read; it
is why finding 3 was as serious as it was. Moving it to a `HttpOnly; Secure;
SameSite=Strict` cookie means adding CSRF protection to the admin routes, which
is a design change rather than a fix — flagging rather than doing it
unprompted.

### 10. Access token passed in a URL query string — medium

The app deep-links to `webstore/store.html?token=<access token>`. Bearer
tokens in URLs land in web-server access logs, browser history, and the
`Referer` of outbound navigations. Partly mitigated here: the page now calls
`history.replaceState()` to drop the token from the visible URL as soon as it
reads it. The token is still logged by whatever fronts the static file, so the
real fix is a short-lived single-use handoff code exchanged for a token by a
POST — worth doing, but it needs an API change.

### 11. `PDO::ATTR_EMULATE_PREPARES => true` — low

`backend/config/Database.php` enables emulated prepares, so placeholders are
interpolated client-side by PDO rather than sent to PostgreSQL as bind
parameters. No injectable path was found (values are escaped by PDO), but
native prepares are the stronger default. Flipping it needs a pass over the
queries that use PostgreSQL `$1`-style placeholders (e.g. `challenge.php`
`handleUpdate()`), so it is called out rather than switched blind.

### 12. Access tokens outlive a ban by up to 15 minutes — low

`Auth::verifyAccessToken()` validates signature, `exp`, `iss` and `aud`, but
nothing per-request checks `is_active`. Banning a user (`admin.php`
`ban-user`) revokes their refresh tokens, so the window is bounded by
`JWT_ACCESS_TTL` (900 s default). Closing it entirely means a token-version
column or a Redis revocation list checked on every request.

### 13. Emails interpolate `username` into HTML unescaped — low

`Mailer::send*()` builds HTML bodies with `{$username}` interpolated raw.
Registration restricts usernames to `[a-zA-Z0-9_.-]`, so nothing injectable
reaches it today; it depends on that validation staying in place. Header
injection is already handled (CR/LF stripped, `FILTER_VALIDATE_EMAIL`).

---

## Checked and found sound

- **Hardcoded secrets** — none tracked. Every credential (`JWT_SECRET`, DB,
  Stripe, PayPal, storage, SMTP, Apple/Google/Firebase) is read from `$_ENV`
  via `backend/config/config.php`; `backend/.env.example` holds placeholders
  only; `.htaccess` blocks `.env`, `*.sql`, `*.log`, `*.yaml`, `*.sh`,
  backups and swap files; `android/app/google-services.json` and
  `key.properties` are untracked (only `.example`). A scan for
  `sk_live_`/`whsec_`/`AIza…`/`AKIA…`/`-----BEGIN … PRIVATE KEY`/`xox…`/`ghp_`
  across the tree returned nothing. `Auth::cfg()` fails closed if
  `JWT_SECRET` is shorter than 32 bytes.
- **SQL injection** — user-controlled values go through prepared statements
  throughout. Dynamic SQL is limited to `IN (…)` lists built with
  `array_map('intval', …)` and to `SELECT finalize_duel($roomId)` with
  `$roomId` already cast to `int`. `user.php` `handleSearch()` escapes
  `ILIKE` wildcards with an explicit `ESCAPE`. `media.php` picks its target
  column from a two-value allowlist. `leaderboard.php`, `quiz.php`,
  `challenge.php` validate `level`/`category`/`period`/`status` against fixed
  allowlists and clamp `limit`/`offset`.
- **CORS** — an exact-match allowlist of two HTTPS origins, no wildcard, no
  `Allow-Credentials`, and the client is a mobile app that sends no `Origin`.
- **AuthZ** — every route in `user.php`, `quiz.php`, `duel.php`,
  `referral.php`, `leaderboard.php`, `account.php`, `store.php` and
  `webpayment.php` calls `Auth::requireAuth()`. The deliberate exceptions each
  hold up: the two payment webhooks are gated on provider signature
  verification, `webpayment?action=products` returns a static price list,
  `webpayment?action=paypal-return` only renders a "finish in the app" redirect
  page, and `account?action=confirm-cancel-deletion` authenticates a hashed,
  single-use, expiring emailed token instead of a session.
  `admin.php`, `media.php` and
  the admin actions in `challenge.php` additionally re-read `is_admin` from
  the database per request rather than trusting a JWT claim. Duel/challenge
  writes are scoped by `JOIN … AND user_id = ?`, so a valid token cannot act on
  another player's row.
- **Server-authoritative game/economy logic** — quiz and duel correctness is
  derived from the database answer key, never from the client; question IDs are
  deduplicated; coin grants run in transactions with row locks; referral
  payouts are capped and deferred; IAP and web-payment receipts are verified
  server-side, hashed against replay, and product IDs are checked against a
  server-side catalog.
- **Payment webhooks** — Stripe signatures are verified with `hash_equals` and
  a timestamp freshness check; PayPal refuses to process without a configured
  webhook ID and verifies via PayPal; coin grants lock the order row and are
  idempotent on `completed`.
- **Error handling** — `Monitor` returns a generic message to clients and keeps
  class/file/line/stack traces in the log; `APP_DEBUG` is environment-driven,
  not on by default.
- **Cron** — all six scripts under `backend/cron/` enforce `PHP_SAPI === 'cli'`
  and the path is denied in `.htaccess`.
- **Flutter client** — tokens are held in `flutter_secure_storage`
  (Keychain / `EncryptedSharedPreferences`), the API base URL is HTTPS, there
  is no certificate-validation override, and no credentials in source. Android
  sets `usesCleartextTraffic="false"` with a network security config that
  trusts system CAs only and permits cleartext for `localhost`/`10.0.2.2`
  alone; certificate pinning for `api.nipino-manabu.com` is scaffolded but
  commented out, so a device with an attacker-installed CA in the *system*
  store is not defended against — an acceptable trade-off, and noted here only
  because the config implies pinning is active. Android release builds are signed from an
  untracked `key.properties` with R8 enabled.

## Dependencies

No package-manager audit tooling ran in this environment (no `flutter`/`dart`
toolchain on the audit host), so this is a manifest review, not a CVE scan.

- The backend has no Composer manifest and no vendored third-party PHP; it uses
  only bundled extensions (`pdo_pgsql`, `redis`, `curl`, `openssl`). Nothing to
  audit, and no transitive supply chain.
- `pubspec.yaml` pins everything with caret ranges and `pubspec.lock` is
  committed, so builds are reproducible. Several direct dependencies are a
  major version or more behind current (`fl_chart ^0.67`, `file_picker ^8`,
  `firebase_core ^2.27` / `firebase_messaging ^14.7` /
  `firebase_crashlytics ^3.4`, `intl ^0.19`, `flutter_lints ^3`). None is
  known to me to carry a security advisory, but this should be confirmed on a
  host with the toolchain: `flutter pub outdated` and `dart pub audit`.
- Front-end scripts are loaded from vendor CDNs (`js.stripe.com`,
  `www.paypal.com/sdk/js`) without SRI. That is standard for both SDKs — they
  are versionless endpoints that SRI cannot pin — but it does mean both pages
  trust those origins at runtime.
