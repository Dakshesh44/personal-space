CREATE TABLE IF NOT EXISTS activity_category_overrides (
 kind TEXT NOT NULL, value TEXT NOT NULL, category TEXT NOT NULL,
 PRIMARY KEY (kind, value)
);
CREATE TABLE IF NOT EXISTS activity_preferences (
 id TEXT PRIMARY KEY, enabled INTEGER NOT NULL DEFAULT 0
);
