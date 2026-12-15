-- 001_initial_auth.sql
-- Lingfer (语渡) Account Service Initial Schema
-- Stores only salted HMAC digests and masked email metadata; never stores raw codes, raw tokens, or raw IPs.

CREATE TABLE IF NOT EXISTS users (
    id TEXT PRIMARY KEY,
    email_hmac TEXT NOT NULL UNIQUE,
    email_sealed TEXT,
    masked_email TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'deleted')),
    plan_tier TEXT NOT NULL DEFAULT 'free',
    created_at INTEGER NOT NULL,
    updated_at INTEGER NOT NULL,
    last_login_at INTEGER
);

CREATE INDEX IF NOT EXISTS idx_users_status ON users(status);

CREATE TABLE IF NOT EXISTS email_challenges (
    id TEXT PRIMARY KEY,
    email_hmac TEXT NOT NULL,
    code_digest TEXT NOT NULL,
    attempt_count INTEGER NOT NULL DEFAULT 0,
    max_attempts INTEGER NOT NULL DEFAULT 5,
    created_at INTEGER NOT NULL,
    expires_at INTEGER NOT NULL,
    resend_available_at INTEGER NOT NULL,
    consumed_at INTEGER,
    superseded_at INTEGER,
    delivery_status TEXT NOT NULL DEFAULT 'pending' CHECK (delivery_status IN ('pending', 'sent', 'failed')),
    provider_request_id TEXT,
    request_ip_hmac TEXT NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_challenges_email_created
    ON email_challenges(email_hmac, created_at DESC);

CREATE TABLE IF NOT EXISTS sessions (
    id TEXT PRIMARY KEY,
    user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    access_token_digest TEXT NOT NULL UNIQUE,
    refresh_token_digest TEXT NOT NULL UNIQUE,
    created_at INTEGER NOT NULL,
    access_expires_at INTEGER NOT NULL,
    refresh_expires_at INTEGER NOT NULL,
    last_refreshed_at INTEGER,
    revoked_at INTEGER,
    revoke_reason TEXT
);

CREATE INDEX IF NOT EXISTS idx_sessions_user_id ON sessions(user_id);

CREATE TABLE IF NOT EXISTS rate_limit_events (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    scope TEXT NOT NULL,
    bucket_key TEXT NOT NULL,
    created_at INTEGER NOT NULL
);

CREATE INDEX IF NOT EXISTS idx_rate_limit_lookup
    ON rate_limit_events(scope, bucket_key, created_at);

CREATE TABLE IF NOT EXISTS account_deletion_receipts (
    id TEXT PRIMARY KEY,
    deleted_user_id TEXT NOT NULL,
    deleted_at INTEGER NOT NULL
);
