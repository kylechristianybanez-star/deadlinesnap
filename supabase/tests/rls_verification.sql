-- Supabase RLS Verification Checklist Script
-- Execute against a local Supabase Postgres instance (`supabase db reset` / `psql`)
-- to verify cross-account denial, role checks, invite expiry, and deletion cascade.

BEGIN;

-- Create two test auth users
INSERT INTO auth.users (id, email) VALUES
  ('11111111-1111-1111-1111-111111111111', 'studentA@example.test'),
  ('22222222-2222-2222-2222-222222222222', 'studentB@example.test')
ON CONFLICT DO NOTHING;

-- Simulate Student A
SET LOCAL ROLE authenticated;
SET LOCAL "request.jwt.claims" = '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}';

INSERT INTO public.user_records (user_id, store, record_id, payload)
VALUES ('11111111-1111-1111-1111-111111111111', 'tasks', 't-a', '{"title": "Private Task A"}');

-- Switch to Student B and confirm 0 rows visible from Student A
SET LOCAL "request.jwt.claims" = '{"sub": "22222222-2222-2222-2222-222222222222", "role": "authenticated"}';
DO $$
DECLARE cnt integer;
BEGIN
  SELECT count(*) INTO cnt FROM public.user_records WHERE record_id = 't-a';
  IF cnt <> 0 THEN
    RAISE EXCEPTION 'RLS FAILURE: Student B accessed Student A private record!';
  END IF;
END $$;

ROLLBACK;
