CREATE TABLE IF NOT EXISTS health_logs (
  id TEXT PRIMARY KEY,
  logged_at TEXT NOT NULL,
  metric TEXT NOT NULL,
  value REAL,
  unit TEXT,
  notes TEXT,
  privacy_class TEXT NOT NULL DEFAULT 'sensitive',
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_health_logs_logged_at ON health_logs(logged_at DESC);

CREATE TABLE IF NOT EXISTS medicine_records (
  id TEXT PRIMARY KEY,
  medicine_name TEXT NOT NULL,
  scheduled_at TEXT,
  taken_at TEXT,
  status TEXT NOT NULL DEFAULT 'taken',
  dose TEXT,
  notes TEXT,
  privacy_class TEXT NOT NULL DEFAULT 'sensitive',
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_medicine_records_scheduled_at ON medicine_records(scheduled_at DESC);

CREATE TABLE IF NOT EXISTS plans (
  id TEXT PRIMARY KEY,
  title TEXT NOT NULL,
  planned_start TEXT NOT NULL,
  planned_end TEXT,
  planned_minutes INTEGER,
  linked_task_id TEXT,
  category TEXT NOT NULL DEFAULT 'other',
  status TEXT NOT NULL DEFAULT 'planned',
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_plans_planned_start ON plans(planned_start DESC);

CREATE TABLE IF NOT EXISTS study_sessions (
  id TEXT PRIMARY KEY,
  subject TEXT NOT NULL,
  started_at TEXT NOT NULL,
  ended_at TEXT,
  duration_minutes INTEGER NOT NULL DEFAULT 0,
  notes TEXT,
  goal_id TEXT,
  roadmap_item_id TEXT,
  task_id TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_study_sessions_started_at ON study_sessions(started_at DESC);
CREATE INDEX IF NOT EXISTS idx_study_sessions_subject ON study_sessions(subject);

CREATE TABLE IF NOT EXISTS distraction_logs (
  id TEXT PRIMARY KEY,
  app_name TEXT NOT NULL,
  category TEXT NOT NULL DEFAULT 'browsing',
  started_at TEXT NOT NULL,
  duration_minutes INTEGER NOT NULL DEFAULT 0,
  duration_seconds INTEGER,
  notes TEXT,
  created_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
  updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE INDEX IF NOT EXISTS idx_distraction_logs_started_at ON distraction_logs(started_at DESC);
