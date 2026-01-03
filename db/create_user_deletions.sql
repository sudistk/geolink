-- Deletion audit log for VPN users
-- Run this in Supabase SQL editor.
--
-- Goal:
-- - Admins can access all deletion rows
-- - Managers can access only rows for vpn_users whose parent_id is them
-- - Store a full snapshot of the vpn_user row at deletion time + who deleted
--
-- Assumptions (based on current Flutter code):
-- - vpn_users has: id, parent_id, expires_at
-- - app_users has: uuid, auth_user_id, and "Role" (Admin/Manager)

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS vpn_user_deletions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  -- Keep vpn_user_id nullable so we can still log if the row is already gone
  vpn_user_id uuid,

  deleted_at timestamptz NOT NULL DEFAULT now(),
  deleted_by_auth_user_id uuid,
  deleted_by_app_user_uuid uuid,

  -- Snapshot of the vpn_users row (and any extra info we attach)
  vpn_user_snapshot jsonb NOT NULL,

  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS vpn_user_deletions_vpn_user_id_idx ON vpn_user_deletions(vpn_user_id);
CREATE INDEX IF NOT EXISTS vpn_user_deletions_deleted_at_idx ON vpn_user_deletions(deleted_at);
CREATE INDEX IF NOT EXISTS vpn_user_deletions_deleted_by_auth_user_id_idx ON vpn_user_deletions(deleted_by_auth_user_id);

ALTER TABLE vpn_user_deletions ENABLE ROW LEVEL SECURITY;

-- Admins can read everything
DROP POLICY IF EXISTS vpn_user_deletions_select_admin ON vpn_user_deletions;
CREATE POLICY vpn_user_deletions_select_admin
ON vpn_user_deletions
FOR SELECT
USING (
  EXISTS (
    SELECT 1
    FROM app_users au
    WHERE au.auth_user_id = auth.uid()
      AND lower(coalesce(au."Role"::text, '')) = 'admin'
  )
);

-- Managers can read rows only for vpn_users where parent_id is them
DROP POLICY IF EXISTS vpn_user_deletions_select_manager ON vpn_user_deletions;
CREATE POLICY vpn_user_deletions_select_manager
ON vpn_user_deletions
FOR SELECT
USING (
  EXISTS (
    SELECT 1
    FROM app_users au
    JOIN vpn_users vu ON vu.parent_id = au.uuid
    WHERE au.auth_user_id = auth.uid()
      AND lower(coalesce(au."Role"::text, '')) = 'manager'
      AND vu.id = vpn_user_deletions.vpn_user_id
  )
);

-- Allow admins to insert deletion records
DROP POLICY IF EXISTS vpn_user_deletions_insert_admin ON vpn_user_deletions;
CREATE POLICY vpn_user_deletions_insert_admin
ON vpn_user_deletions
FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1
    FROM app_users au
    WHERE au.auth_user_id = auth.uid()
      AND lower(coalesce(au."Role"::text, '')) = 'admin'
  )
);

-- Allow managers to insert deletion records only for their own users
DROP POLICY IF EXISTS vpn_user_deletions_insert_manager ON vpn_user_deletions;
CREATE POLICY vpn_user_deletions_insert_manager
ON vpn_user_deletions
FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1
    FROM app_users au
    JOIN vpn_users vu ON vu.parent_id = au.uuid
    WHERE au.auth_user_id = auth.uid()
      AND lower(coalesce(au."Role"::text, '')) = 'manager'
      AND vu.id = vpn_user_deletions.vpn_user_id
  )
);
