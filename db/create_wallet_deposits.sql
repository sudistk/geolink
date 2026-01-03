-- Wallet deposit history table
-- Run this in Supabase SQL editor.
--
-- Goal:
-- - Record every admin wallet deposit to an app user.
-- - Only Admins can insert/select these rows (via RLS).
--
-- Assumptions:
-- - app_users has: uuid, auth_user_id, "Role", email, full_name

CREATE EXTENSION IF NOT EXISTS pgcrypto;

CREATE TABLE IF NOT EXISTS wallet_deposits (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),

  target_app_user_uuid uuid REFERENCES app_users(uuid),
  target_email text,
  target_full_name text,

  amount numeric NOT NULL CHECK (amount > 0),
  balance_before numeric NOT NULL DEFAULT 0,
  balance_after numeric NOT NULL DEFAULT 0,

  deposited_at timestamptz NOT NULL DEFAULT now(),

  deposited_by_auth_user_id uuid,
  deposited_by_app_user_uuid uuid,

  note text,

  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS wallet_deposits_target_uuid_idx
  ON wallet_deposits(target_app_user_uuid);

CREATE INDEX IF NOT EXISTS wallet_deposits_deposited_at_idx
  ON wallet_deposits(deposited_at);

CREATE INDEX IF NOT EXISTS wallet_deposits_deposited_by_auth_user_id_idx
  ON wallet_deposits(deposited_by_auth_user_id);

ALTER TABLE wallet_deposits ENABLE ROW LEVEL SECURITY;

-- Admins can read everything
DROP POLICY IF EXISTS wallet_deposits_select_admin ON wallet_deposits;
CREATE POLICY wallet_deposits_select_admin
ON wallet_deposits
FOR SELECT
USING (
  EXISTS (
    SELECT 1
    FROM app_users au
    WHERE au.auth_user_id = auth.uid()
      AND lower(coalesce(au."Role"::text, '')) = 'admin'
  )
);

-- Admins can insert
DROP POLICY IF EXISTS wallet_deposits_insert_admin ON wallet_deposits;
CREATE POLICY wallet_deposits_insert_admin
ON wallet_deposits
FOR INSERT
WITH CHECK (
  EXISTS (
    SELECT 1
    FROM app_users au
    WHERE au.auth_user_id = auth.uid()
      AND lower(coalesce(au."Role"::text, '')) = 'admin'
  )
);
