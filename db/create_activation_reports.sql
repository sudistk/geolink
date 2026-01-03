-- Activation/Renewal report table for VPN users
-- Run this in Supabase SQL editor.
--
-- Goal:
-- - Admins can access all activation rows
-- - Managers can access only rows for vpn_users whose parent_id is them
--
-- Assumptions (based on current Flutter code):
-- - vpn_users has: id, parent_id, expires_at
-- - app_users has: uuid (primary identifier used in UI), auth_user_id (links to auth.users), and "Role" (Admin/Manager)

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS vpn_activations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  vpn_user_id uuid NOT NULL REFERENCES vpn_users(id) ON DELETE CASCADE,

  -- Snapshots for reporting
  last_expiration timestamptz,
  new_expiration timestamptz,

  activation_date timestamptz NOT NULL DEFAULT now(),
  activation_price numeric NOT NULL DEFAULT 0,

  activated_by_auth_user_id uuid,
  activated_by_app_user_uuid uuid,

  balance_before numeric NOT NULL DEFAULT 0,
  balance_after numeric NOT NULL DEFAULT 0,

  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS vpn_activations_vpn_user_id_idx ON vpn_activations(vpn_user_id);
CREATE INDEX IF NOT EXISTS vpn_activations_activation_date_idx ON vpn_activations(activation_date);
CREATE INDEX IF NOT EXISTS vpn_activations_activated_by_auth_user_id_idx ON vpn_activations(activated_by_auth_user_id);

ALTER TABLE vpn_activations ENABLE ROW LEVEL SECURITY;

-- Admins can read everything
DROP POLICY IF EXISTS vpn_activations_select_admin ON vpn_activations;
CREATE POLICY vpn_activations_select_admin
ON vpn_activations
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
DROP POLICY IF EXISTS vpn_activations_select_manager ON vpn_activations;
CREATE POLICY vpn_activations_select_manager
ON vpn_activations
FOR SELECT
USING (
  EXISTS (
    SELECT 1
    FROM app_users au
    JOIN vpn_users vu ON vu.parent_id = au.uuid
    WHERE au.auth_user_id = auth.uid()
      AND lower(coalesce(au."Role"::text, '')) = 'manager'
      AND vu.id = vpn_activations.vpn_user_id
  )
);

-- Allow admins to insert activation records
DROP POLICY IF EXISTS vpn_activations_insert_admin ON vpn_activations;
CREATE POLICY vpn_activations_insert_admin
ON vpn_activations
FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1
    FROM app_users au
    WHERE au.auth_user_id = auth.uid()
      AND lower(coalesce(au."Role"::text, '')) = 'admin'
  )
);

-- Allow managers to insert activation records only for their own users
DROP POLICY IF EXISTS vpn_activations_insert_manager ON vpn_activations;
CREATE POLICY vpn_activations_insert_manager
ON vpn_activations
FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1
    FROM app_users au
    JOIN vpn_users vu ON vu.parent_id = au.uuid
    WHERE au.auth_user_id = auth.uid()
      AND lower(coalesce(au."Role"::text, '')) = 'manager'
      AND vu.id = vpn_activations.vpn_user_id
  )
);
