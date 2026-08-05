-- backend/migrations/023_subscription_last_checked.sql
-- ─── Make the renewal poll self-healing ──────────────────────────────────────
-- The renewal cron originally only looked at subscriptions expiring within a
-- ±2-day window. Because it runs once a day, a few consecutive missed or
-- failing runs pushed a row out of that window permanently — a subscriber who
-- had actually renewed would never be re-checked and would lose access while
-- still being charged. The window is now 30 days wide, and this column is what
-- keeps that from re-polling the same lapsed rows on every run.

ALTER TABLE users
  ADD COLUMN IF NOT EXISTS subscription_last_checked_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_users_sub_recheck
  ON users(subscription_expires_at, subscription_last_checked_at)
  WHERE subscription_expires_at IS NOT NULL;
