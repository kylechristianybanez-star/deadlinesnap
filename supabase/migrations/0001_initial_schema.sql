-- DeadlineSnap Canonical Supabase PostgreSQL Schema & Row-Level Security (RLS)
-- Zero-Cost Free Tier compatible; client uses public ANON_KEY only (NEVER service_role).

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 1. User Profiles (minimal optional data)
CREATE TABLE IF NOT EXISTS public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  display_name text NOT NULL DEFAULT 'Student',
  language_code text NOT NULL DEFAULT 'en' CHECK (language_code IN ('en', 'fil')),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;

CREATE POLICY "profiles_owner_all" ON public.profiles
  FOR ALL USING (auth.uid() = id) WITH CHECK (auth.uid() = id);

-- 2. Personal Synced Records (tasks, subjects, semesters, schedules, announcements, notes, ledger, savings, documents, tombstones)
CREATE TABLE IF NOT EXISTS public.user_records (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  store text NOT NULL,
  record_id text NOT NULL,
  payload jsonb NOT NULL,
  version integer NOT NULL DEFAULT 1,
  deleted_at timestamptz,
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (user_id, store, record_id)
);
CREATE INDEX IF NOT EXISTS idx_user_records_lookup
  ON public.user_records (user_id, store, updated_at DESC);
ALTER TABLE public.user_records ENABLE ROW LEVEL SECURITY;

CREATE POLICY "user_records_owner_all" ON public.user_records
  FOR ALL USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);

-- 3. Private Groups (#78-87)
CREATE TABLE IF NOT EXISTS public.groups (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  name text NOT NULL CHECK (char_length(name) BETWEEN 2 AND 120),
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.groups ENABLE ROW LEVEL SECURITY;

CREATE TABLE IF NOT EXISTS public.group_members (
  group_id uuid NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('owner', 'admin', 'member')),
  joined_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (group_id, user_id)
);
ALTER TABLE public.group_members ENABLE ROW LEVEL SECURITY;

CREATE OR REPLACE FUNCTION public.is_group_member(gid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = gid AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.is_group_admin(gid uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = gid AND user_id = auth.uid() AND role IN ('owner', 'admin')
  );
$$;

CREATE POLICY "groups_member_select" ON public.groups
  FOR SELECT USING (public.is_group_member(id));
CREATE POLICY "groups_creator_insert" ON public.groups
  FOR INSERT WITH CHECK (auth.uid() = created_by);
CREATE POLICY "groups_admin_update_delete" ON public.groups
  FOR UPDATE USING (public.is_group_admin(id));
CREATE POLICY "groups_owner_delete" ON public.groups
  FOR DELETE USING (EXISTS (
    SELECT 1 FROM public.group_members
    WHERE group_id = id AND user_id = auth.uid() AND role = 'owner'
  ));

CREATE POLICY "group_members_select" ON public.group_members
  FOR SELECT USING (public.is_group_member(group_id));
CREATE POLICY "group_members_admin_manage" ON public.group_members
  FOR ALL USING (public.is_group_admin(group_id))
  WITH CHECK (public.is_group_admin(group_id));

-- 4. Expiring SmartInvites (#79)
CREATE TABLE IF NOT EXISTS public.group_invites (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id uuid NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  invite_code text NOT NULL UNIQUE,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  expires_at timestamptz NOT NULL,
  revoked boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.group_invites ENABLE ROW LEVEL SECURITY;

CREATE POLICY "invites_admin_manage" ON public.group_invites
  FOR ALL USING (public.is_group_admin(group_id))
  WITH CHECK (public.is_group_admin(group_id));
CREATE POLICY "invites_valid_code_read" ON public.group_invites
  FOR SELECT USING (NOT revoked AND expires_at > now());

-- 5. Shared Group Tasks, Contributions (records only) & Announcements
CREATE TABLE IF NOT EXISTS public.group_items (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  group_id uuid NOT NULL REFERENCES public.groups(id) ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('task', 'fund_expense', 'contribution', 'meeting', 'announcement')),
  title text NOT NULL,
  payload jsonb NOT NULL DEFAULT '{}'::jsonb,
  created_by uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.group_items ENABLE ROW LEVEL SECURITY;

CREATE POLICY "group_items_member_read_insert" ON public.group_items
  FOR SELECT USING (public.is_group_member(group_id));
CREATE POLICY "group_items_member_write" ON public.group_items
  FOR INSERT WITH CHECK (public.is_group_member(group_id) AND auth.uid() = created_by);
CREATE POLICY "group_items_author_or_admin_modify" ON public.group_items
  FOR UPDATE USING (auth.uid() = created_by OR public.is_group_admin(group_id));
CREATE POLICY "group_items_author_or_admin_delete" ON public.group_items
  FOR DELETE USING (auth.uid() = created_by OR public.is_group_admin(group_id));

-- 6. Private Storage Buckets & Policies (receipts, announcements, documents, backups)
INSERT INTO storage.buckets (id, name, public)
VALUES
  ('receipts', 'receipts', false),
  ('announcements', 'announcements', false),
  ('documents', 'documents', false),
  ('backups', 'backups', false)
ON CONFLICT (id) DO NOTHING;

CREATE POLICY "private_bucket_owner_access" ON storage.objects
  FOR ALL USING (
    bucket_id IN ('receipts', 'announcements', 'documents', 'backups')
    AND auth.uid()::text = (storage.foldername(name))[1]
  )
  WITH CHECK (
    bucket_id IN ('receipts', 'announcements', 'documents', 'backups')
    AND auth.uid()::text = (storage.foldername(name))[1]
  );
