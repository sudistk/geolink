-- Create VPN tables and a view for online sessions
-- Run this SQL in Supabase SQL editor (SQL -> New Query) or via psql

-- Enable pgcrypto for gen_random_uuid() if not already enabled
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Users table
CREATE TABLE IF NOT EXISTS vpn_users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email text NOT NULL UNIQUE,
  username text,
  created_at timestamptz NOT NULL DEFAULT now(),
  last_seen timestamptz
);

-- Sessions table
CREATE TABLE IF NOT EXISTS vpn_sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES vpn_users(id) ON DELETE CASCADE,
  ip inet,
  server text,
  started_at timestamptz NOT NULL DEFAULT now(),
  ended_at timestamptz,
  bytes_sent bigint NOT NULL DEFAULT 0,
  bytes_received bigint NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS vpn_sessions_user_id_idx ON vpn_sessions(user_id);
CREATE INDEX IF NOT EXISTS vpn_sessions_started_at_idx ON vpn_sessions(started_at);
CREATE INDEX IF NOT EXISTS vpn_sessions_ended_at_idx ON vpn_sessions(ended_at);

-- Daily aggregated usage per user
CREATE TABLE IF NOT EXISTS vpn_usage_daily (
  id serial PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES vpn_users(id) ON DELETE CASCADE,
  day date NOT NULL,
  bytes_sent bigint NOT NULL DEFAULT 0,
  bytes_received bigint NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE(user_id, day)
);

CREATE INDEX IF NOT EXISTS vpn_usage_daily_user_day_idx ON vpn_usage_daily(user_id, day);

-- View for online sessions (sessions with no ended_at)
CREATE OR REPLACE VIEW v_online_sessions AS
SELECT
  s.id AS session_id,
  u.id AS user_id,
  u.email,
  u.username,
  s.ip,
  s.server,
  s.started_at,
  s.bytes_sent,
  s.bytes_received
FROM vpn_sessions s
JOIN vpn_users u ON u.id = s.user_id
WHERE s.ended_at IS NULL;

-- Grant minimal select rights to anon role if you want clients to read these tables directly
-- WARNING: Make sure your RLS policies are configured appropriately for production.
-- Example: grant usage to anon (adjust according to your security needs)
-- GRANT SELECT ON vpn_users, vpn_sessions, vpn_usage_daily, v_online_sessions TO anon;

