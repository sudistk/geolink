-- Fix FK constraints so deleting a vpn_user doesn't fail due to child tables (e.g., vpn_usage_daily)
-- Run this in Supabase SQL editor.
--
-- Your error: "key still referenced from table vpn_usage_daily"
-- That happens when vpn_usage_daily has a FK to vpn_users without ON DELETE CASCADE.
--
-- This script assumes the common column name `user_id` in vpn_usage_daily.
-- If your FK/column name differs, adjust accordingly.

-- 1) vpn_usage_daily -> vpn_users
ALTER TABLE IF EXISTS vpn_usage_daily
  DROP CONSTRAINT IF EXISTS vpn_usage_daily_user_id_fkey;

ALTER TABLE IF EXISTS vpn_usage_daily
  ADD CONSTRAINT vpn_usage_daily_user_id_fkey
  FOREIGN KEY (user_id)
  REFERENCES vpn_users(id)
  ON DELETE CASCADE;

-- 2) vpn_sessions -> vpn_users (optional but recommended)
ALTER TABLE IF EXISTS vpn_sessions
  DROP CONSTRAINT IF EXISTS vpn_sessions_user_id_fkey;

ALTER TABLE IF EXISTS vpn_sessions
  ADD CONSTRAINT vpn_sessions_user_id_fkey
  FOREIGN KEY (user_id)
  REFERENCES vpn_users(id)
  ON DELETE CASCADE;

-- If you get an error that the constraint name is different, you can find it with:
-- select conname
-- from pg_constraint c
-- join pg_class t on t.oid = c.conrelid
-- where t.relname = 'vpn_usage_daily' and c.contype='f';
