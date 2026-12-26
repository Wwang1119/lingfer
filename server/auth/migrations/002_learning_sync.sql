-- Isolated, opt-in learning objects. Sessions are authorized separately.
-- A new generation invalidates every old receipt, grant and cursor.
CREATE TABLE IF NOT EXISTS sync_spaces (
    user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    generation TEXT NOT NULL UNIQUE,
    sequence INTEGER NOT NULL DEFAULT 0,
    created_at INTEGER NOT NULL
);

CREATE TABLE IF NOT EXISTS sync_grants (
    session_id TEXT PRIMARY KEY REFERENCES sessions(id) ON DELETE CASCADE,
    user_id TEXT NOT NULL REFERENCES sync_spaces(user_id) ON DELETE CASCADE,
    allow_examples INTEGER NOT NULL CHECK (allow_examples IN (0, 1)),
    allow_positions INTEGER NOT NULL CHECK (allow_positions IN (0, 1)),
    updated_at INTEGER NOT NULL
);
CREATE INDEX IF NOT EXISTS sync_grants_user ON sync_grants(user_id);

-- Latest snapshot per object, not an append-only copy of sentences or reading history.
CREATE TABLE IF NOT EXISTS sync_objects (
    user_id TEXT NOT NULL REFERENCES sync_spaces(user_id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('word', 'example', 'position')),
    object_key TEXT NOT NULL,
    revision INTEGER NOT NULL CHECK (revision > 0),
    sequence INTEGER NOT NULL,
    last_action TEXT NOT NULL,
    payload TEXT,
    updated_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, kind, object_key)
) WITHOUT ROWID;
CREATE UNIQUE INDEX IF NOT EXISTS sync_changes ON sync_objects(user_id, sequence);

-- Only the outcome and an integrity digest are retained for retries.
CREATE TABLE IF NOT EXISTS sync_receipts (
    user_id TEXT NOT NULL REFERENCES sync_spaces(user_id) ON DELETE CASCADE,
    op_id TEXT NOT NULL,
    digest TEXT NOT NULL,
    outcome TEXT NOT NULL,
    revision INTEGER NOT NULL,
    sequence INTEGER NOT NULL,
    created_at INTEGER NOT NULL,
    PRIMARY KEY (user_id, op_id)
) WITHOUT ROWID;


CREATE TABLE IF NOT EXISTS restore_metadata (
    singleton INTEGER PRIMARY KEY CHECK (singleton = 1),
    ledger_id TEXT NOT NULL,
    last_event INTEGER NOT NULL DEFAULT 0
);
