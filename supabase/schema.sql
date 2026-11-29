-- Knots database schema
--
-- Snapshot of the production Supabase database (public schema), taken
-- 2026-11-29. It replaces the old supabase-migration-*.sql files, which are
-- still available in git history.
--
-- Use it to set up a new Supabase project: paste the whole file into the
-- Supabase SQL Editor and run it once. It is safe to re-run, but it will not
-- alter tables that already exist (CREATE TABLE IF NOT EXISTS skips them).
--
-- When you change the production schema, update this file in the same PR.
--
-- Deliberate differences from production are listed at the end of the file.

-- ============================================================================
-- Tables
-- ============================================================================

CREATE TABLE IF NOT EXISTS public.goals (
  id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id      uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title        text NOT NULL,
  description  text DEFAULT '',
  priority     integer NOT NULL DEFAULT 2,
  status       text NOT NULL DEFAULT 'active',
  metrics      text DEFAULT '',
  deadline     date,
  risks        text DEFAULT '',
  position     integer NOT NULL DEFAULT 0,
  created_at   timestamptz NOT NULL DEFAULT now(),
  completed_at timestamptz,
  CONSTRAINT goals_status_check CHECK (status IN ('active', 'completed', 'at_risk'))
);

CREATE TABLE IF NOT EXISTS public.tasks (
  id                 uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  title              text NOT NULL,
  description        text,
  status             text DEFAULT 'active',
  priority           text DEFAULT 'medium',
  -- created_at and completed_at are timestamp WITHOUT time zone (stored as UTC).
  -- lib/utils.ts formatRelativeTime() appends 'Z' when reading them.
  created_at         timestamp DEFAULT now(),
  completed_at       timestamp,
  user_id            uuid REFERENCES auth.users(id),
  position           integer DEFAULT 0,
  metadata           jsonb,
  source_type        text,
  source_id          text,
  source_url         text,
  -- The next five columns came from the removed Slack ingestion and are not
  -- read or written by the current app code.
  raw_source_text    text,
  llm_confidence     real,
  llm_why            text,
  ingest_trigger     text,
  source_author_name text,
  goal_id            uuid REFERENCES public.goals(id) ON DELETE SET NULL
);

CREATE TABLE IF NOT EXISTS public.backlog (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id             uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  title               text NOT NULL,
  description         text DEFAULT '',
  category            text NOT NULL DEFAULT 'action',
  status              text NOT NULL DEFAULT 'open',
  position            integer NOT NULL DEFAULT 0,
  created_at          timestamptz NOT NULL DEFAULT now(),
  resolved_at         timestamptz,
  snoozed_until       timestamptz,
  source_type         text,
  goal_id             uuid REFERENCES public.goals(id) ON DELETE SET NULL,
  original_created_at timestamptz,
  deleted_at          timestamptz,
  CONSTRAINT backlog_category_check CHECK (category IN ('question', 'decision', 'process', 'idea', 'action')),
  CONSTRAINT backlog_status_check CHECK (status IN ('open', 'resolved'))
);

CREATE TABLE IF NOT EXISTS public.people (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id             uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name                text NOT NULL,
  role                text DEFAULT '',
  relationship        text NOT NULL DEFAULT 'stakeholder',
  context             text DEFAULT '',
  strengths           text DEFAULT '',
  growth_areas        text DEFAULT '',
  motivations         text DEFAULT '',
  communication_style text DEFAULT '',
  current_focus       text DEFAULT '',
  risks_concerns      text DEFAULT '',
  position            integer NOT NULL DEFAULT 0,
  created_at          timestamptz NOT NULL DEFAULT now(),
  location            text,
  CONSTRAINT people_relationship_check CHECK (relationship IN ('manager', 'team', 'report', 'stakeholder')),
  CONSTRAINT people_location_check CHECK (location IS NULL OR location IN ('Tel Aviv', 'London', 'New York', 'Vancouver'))
);

CREATE TABLE IF NOT EXISTS public.user_profile (
  id                  uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id             uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name                text DEFAULT '',
  role_title          text DEFAULT '',
  role_description    text DEFAULT '',
  communication_style text DEFAULT '',
  thinking_style      text DEFAULT '',
  blind_spots         text DEFAULT '',
  energy_drains       text DEFAULT '',
  ai_instructions     text DEFAULT '',
  created_at          timestamptz NOT NULL DEFAULT now(),
  updated_at          timestamptz NOT NULL DEFAULT now(),
  avatar_url          text DEFAULT '',
  location            text DEFAULT '',
  approved            boolean NOT NULL DEFAULT false,
  CONSTRAINT user_profile_user_id_unique UNIQUE (user_id)
);

-- Filled by the Monday.com sync (lib/monday/sync-action-items.ts) using the
-- service role key.
CREATE TABLE IF NOT EXISTS public.action_items (
  id                uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at        timestamptz DEFAULT now(),
  scan_timestamp    timestamptz NOT NULL,
  source            text NOT NULL,
  source_channel    text,
  message_from      text,
  message_link      text,
  message_timestamp timestamptz,
  action_item       text NOT NULL,
  status            text DEFAULT 'new',
  raw_context       text,
  user_id           uuid NOT NULL REFERENCES auth.users(id),
  monday_item_id    text,
  CONSTRAINT action_items_source_check CHECK (source IN ('slack', 'granola', 'gmail', 'notetaker')),
  CONSTRAINT action_items_status_check CHECK (status IN ('new', 'done', 'dismissed'))
);

-- Last sync time per user and sync job. Written with the service role key.
CREATE TABLE IF NOT EXISTS public.sync_state (
  id             serial PRIMARY KEY,
  user_id        uuid NOT NULL REFERENCES auth.users(id),
  sync_key       text NOT NULL,
  last_synced_at timestamptz NOT NULL DEFAULT now(),
  updated_at     timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT sync_state_user_id_sync_key_key UNIQUE (user_id, sync_key)
);

-- One Monday.com board per user. api_key is always 'shared'; the real key is
-- the MONDAY_API_KEY env var.
CREATE TABLE IF NOT EXISTS public.monday_connections (
  id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id    uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  api_key    text NOT NULL,
  board_id   text NOT NULL,
  created_at timestamptz DEFAULT now(),
  updated_at timestamptz DEFAULT now(),
  CONSTRAINT monday_connections_user_id_key UNIQUE (user_id)
);

CREATE TABLE IF NOT EXISTS public.feedback (
  id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id     uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  user_name   text NOT NULL DEFAULT '',
  user_email  text NOT NULL DEFAULT '',
  category    text NOT NULL,
  subject     text NOT NULL,
  description text NOT NULL DEFAULT '',
  status      text NOT NULL DEFAULT 'new',
  created_at  timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT feedback_category_check CHECK (category IN ('bug', 'feature', 'improvement', 'question', 'other')),
  CONSTRAINT feedback_status_check CHECK (status IN ('new', 'reviewed', 'planned', 'fixed', 'rejected'))
);

-- Anonymous exit survey answers saved when a user deletes their account.
-- No user_id by design. Only the service role can read or write it.
CREATE TABLE IF NOT EXISTS public.churn_insights (
  id              uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  reason          text,
  recommend_score smallint,
  final_note      text,
  created_at      timestamptz DEFAULT now()
);

-- ============================================================================
-- Indexes
-- ============================================================================

CREATE INDEX IF NOT EXISTS goals_user_position_idx ON public.goals (user_id, position);
CREATE INDEX IF NOT EXISTS goals_user_status_idx   ON public.goals (user_id, status);

CREATE INDEX IF NOT EXISTS tasks_user_id_idx      ON public.tasks (user_id);
CREATE INDEX IF NOT EXISTS tasks_position_idx     ON public.tasks (user_id, position);
CREATE INDEX IF NOT EXISTS tasks_status_idx       ON public.tasks (status);
CREATE INDEX IF NOT EXISTS tasks_created_at_idx   ON public.tasks (created_at DESC);
CREATE INDEX IF NOT EXISTS tasks_goal_id_idx      ON public.tasks (goal_id) WHERE goal_id IS NOT NULL;
CREATE INDEX IF NOT EXISTS tasks_source_type_idx  ON public.tasks (source_type) WHERE source_type IS NOT NULL;
CREATE INDEX IF NOT EXISTS tasks_ingest_trigger_idx ON public.tasks (ingest_trigger) WHERE ingest_trigger IS NOT NULL;
CREATE INDEX IF NOT EXISTS tasks_metadata_source_type_idx
  ON public.tasks (((metadata -> 'source') ->> 'type')) WHERE metadata IS NOT NULL;
-- Prevents duplicate tasks from the same external source.
CREATE UNIQUE INDEX IF NOT EXISTS tasks_source_dedupe_idx
  ON public.tasks (user_id, source_type, source_id) WHERE source_type IS NOT NULL;

CREATE INDEX IF NOT EXISTS backlog_user_category_idx ON public.backlog (user_id, category);
CREATE INDEX IF NOT EXISTS backlog_user_position_idx ON public.backlog (user_id, position);
CREATE INDEX IF NOT EXISTS backlog_user_status_idx   ON public.backlog (user_id, status);
CREATE INDEX IF NOT EXISTS idx_backlog_deleted_at    ON public.backlog (deleted_at) WHERE deleted_at IS NULL;

CREATE INDEX IF NOT EXISTS people_user_position_idx     ON public.people (user_id, position);
CREATE INDEX IF NOT EXISTS people_user_relationship_idx ON public.people (user_id, relationship);

CREATE INDEX IF NOT EXISTS idx_action_items_user_id      ON public.action_items (user_id);
CREATE INDEX IF NOT EXISTS idx_action_items_status       ON public.action_items (status);
CREATE INDEX IF NOT EXISTS idx_action_items_source       ON public.action_items (source);
CREATE INDEX IF NOT EXISTS idx_action_items_scan         ON public.action_items (scan_timestamp);
CREATE INDEX IF NOT EXISTS idx_action_items_message_link ON public.action_items (message_link);
-- Prevents inserting the same Monday.com item twice for a user.
CREATE UNIQUE INDEX IF NOT EXISTS idx_action_items_monday_dedup
  ON public.action_items (user_id, monday_item_id) WHERE monday_item_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_feedback_user_id    ON public.feedback (user_id);
CREATE INDEX IF NOT EXISTS idx_feedback_category   ON public.feedback (category);
CREATE INDEX IF NOT EXISTS idx_feedback_created_at ON public.feedback (created_at DESC);

-- ============================================================================
-- Functions and triggers
-- ============================================================================

-- Creates a user_profile row for every new auth user. The admin and
-- @zencity.io accounts are approved automatically; everyone else waits for
-- admin approval. name is left empty so the user goes through onboarding.
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  INSERT INTO public.user_profile (user_id, name, approved)
  VALUES (
    NEW.id,
    '',
    CASE
      WHEN NEW.email = 'gil.alroy@gmail.com' THEN TRUE
      WHEN NEW.email LIKE '%@zencity.io' THEN TRUE
      ELSE FALSE
    END
  )
  ON CONFLICT (user_id) DO NOTHING;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Fills tasks.user_id from the session when the insert does not set it.
CREATE OR REPLACE FUNCTION public.set_user_id()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
AS $function$
BEGIN
  -- Only set user_id if not already provided
  IF NEW.user_id IS NULL THEN
    NEW.user_id = auth.uid();
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS set_user_id_trigger ON public.tasks;
CREATE TRIGGER set_user_id_trigger
  BEFORE INSERT ON public.tasks
  FOR EACH ROW EXECUTE FUNCTION public.set_user_id();

-- A goal or backlog item inserted at position 0 pushes the user's other rows
-- down by one. There is no equivalent trigger on tasks.
CREATE OR REPLACE FUNCTION public.shift_goal_positions()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
BEGIN
  IF NEW.position = 0 THEN
    UPDATE goals SET position = position + 1
    WHERE user_id = NEW.user_id AND id != NEW.id;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS goals_shift_positions ON public.goals;
CREATE TRIGGER goals_shift_positions
  AFTER INSERT ON public.goals
  FOR EACH ROW EXECUTE FUNCTION public.shift_goal_positions();

CREATE OR REPLACE FUNCTION public.shift_backlog_positions()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
BEGIN
  IF NEW.position = 0 THEN
    UPDATE backlog SET position = position + 1
    WHERE user_id = NEW.user_id AND id != NEW.id;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS backlog_shift_positions ON public.backlog;
CREATE TRIGGER backlog_shift_positions
  AFTER INSERT ON public.backlog
  FOR EACH ROW EXECUTE FUNCTION public.shift_backlog_positions();

CREATE OR REPLACE FUNCTION public.update_user_profile_timestamp()
RETURNS trigger
LANGUAGE plpgsql
AS $function$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS user_profile_updated_at ON public.user_profile;
CREATE TRIGGER user_profile_updated_at
  BEFORE UPDATE ON public.user_profile
  FOR EACH ROW EXECUTE FUNCTION public.update_user_profile_timestamp();

-- ============================================================================
-- Row Level Security
-- ============================================================================
-- Every table has RLS on. Users can only reach their own rows. Server code
-- that uses SUPABASE_SERVICE_ROLE_KEY (Monday sync, admin routes, account
-- deletion) bypasses RLS, so sync_state and churn_insights need no policies.

ALTER TABLE public.goals              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.tasks              ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.backlog            ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.people             ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_profile       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.action_items       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sync_state         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.monday_connections ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.feedback           ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.churn_insights     ENABLE ROW LEVEL SECURITY;

-- goals
DROP POLICY IF EXISTS "Users can view own goals" ON public.goals;
CREATE POLICY "Users can view own goals" ON public.goals
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can create own goals" ON public.goals;
CREATE POLICY "Users can create own goals" ON public.goals
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can update own goals" ON public.goals;
CREATE POLICY "Users can update own goals" ON public.goals
  FOR UPDATE USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can delete own goals" ON public.goals;
CREATE POLICY "Users can delete own goals" ON public.goals
  FOR DELETE USING (auth.uid() = user_id);

-- tasks
DROP POLICY IF EXISTS "Users can view their own tasks" ON public.tasks;
CREATE POLICY "Users can view their own tasks" ON public.tasks
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can insert their own tasks" ON public.tasks;
CREATE POLICY "Users can insert their own tasks" ON public.tasks
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can update their own tasks" ON public.tasks;
CREATE POLICY "Users can update their own tasks" ON public.tasks
  FOR UPDATE USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can delete their own tasks" ON public.tasks;
CREATE POLICY "Users can delete their own tasks" ON public.tasks
  FOR DELETE USING (auth.uid() = user_id);

-- backlog
DROP POLICY IF EXISTS "Users can view own backlog" ON public.backlog;
CREATE POLICY "Users can view own backlog" ON public.backlog
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can create own backlog" ON public.backlog;
CREATE POLICY "Users can create own backlog" ON public.backlog
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can update own backlog" ON public.backlog;
CREATE POLICY "Users can update own backlog" ON public.backlog
  FOR UPDATE USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can delete own backlog" ON public.backlog;
CREATE POLICY "Users can delete own backlog" ON public.backlog
  FOR DELETE USING (auth.uid() = user_id);

-- people
DROP POLICY IF EXISTS "Users can view own people" ON public.people;
CREATE POLICY "Users can view own people" ON public.people
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can create own people" ON public.people;
CREATE POLICY "Users can create own people" ON public.people
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can update own people" ON public.people;
CREATE POLICY "Users can update own people" ON public.people
  FOR UPDATE USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can delete own people" ON public.people;
CREATE POLICY "Users can delete own people" ON public.people
  FOR DELETE USING (auth.uid() = user_id);

-- user_profile (no delete policy; account deletion uses the service role)
DROP POLICY IF EXISTS "Users can view own profile" ON public.user_profile;
CREATE POLICY "Users can view own profile" ON public.user_profile
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can create own profile" ON public.user_profile;
CREATE POLICY "Users can create own profile" ON public.user_profile
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can update own profile" ON public.user_profile;
CREATE POLICY "Users can update own profile" ON public.user_profile
  FOR UPDATE USING (auth.uid() = user_id);

-- action_items (inserts come from the service role only)
DROP POLICY IF EXISTS "Users can view their own action items" ON public.action_items;
CREATE POLICY "Users can view their own action items" ON public.action_items
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can update their own action items" ON public.action_items;
CREATE POLICY "Users can update their own action items" ON public.action_items
  FOR UPDATE USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can delete their own action items" ON public.action_items;
CREATE POLICY "Users can delete their own action items" ON public.action_items
  FOR DELETE USING (auth.uid() = user_id);

-- monday_connections
DROP POLICY IF EXISTS "Users can view own monday connection" ON public.monday_connections;
CREATE POLICY "Users can view own monday connection" ON public.monday_connections
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can insert own monday connection" ON public.monday_connections;
CREATE POLICY "Users can insert own monday connection" ON public.monday_connections
  FOR INSERT WITH CHECK (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can update own monday connection" ON public.monday_connections;
CREATE POLICY "Users can update own monday connection" ON public.monday_connections
  FOR UPDATE USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can delete own monday connection" ON public.monday_connections;
CREATE POLICY "Users can delete own monday connection" ON public.monday_connections
  FOR DELETE USING (auth.uid() = user_id);

-- feedback (users submit and see their own; admins read it with the service role)
DROP POLICY IF EXISTS "Users can view own feedback" ON public.feedback;
CREATE POLICY "Users can view own feedback" ON public.feedback
  FOR SELECT USING (auth.uid() = user_id);
DROP POLICY IF EXISTS "Users can insert own feedback" ON public.feedback;
CREATE POLICY "Users can insert own feedback" ON public.feedback
  FOR INSERT WITH CHECK (auth.uid() = user_id);

-- ============================================================================
-- Realtime
-- ============================================================================
-- REPLICA IDENTITY FULL makes UPDATE and DELETE events carry every column,
-- including user_id, which the client uses to filter Realtime events.

ALTER TABLE public.goals        REPLICA IDENTITY FULL;
ALTER TABLE public.tasks        REPLICA IDENTITY FULL;
ALTER TABLE public.backlog      REPLICA IDENTITY FULL;
ALTER TABLE public.people       REPLICA IDENTITY FULL;
ALTER TABLE public.user_profile REPLICA IDENTITY FULL;
ALTER TABLE public.action_items REPLICA IDENTITY FULL;

DO $$
DECLARE
  t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['goals', 'tasks', 'backlog', 'people', 'user_profile', 'action_items', 'monday_connections']
  LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_publication_tables
      WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = t
    ) THEN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    END IF;
  END LOOP;
END;
$$;

-- ============================================================================
-- Differences from production
-- ============================================================================
-- Production also has these RLS policies. They are left out here because
-- they give every user (and in some cases anonymous requests) access to
-- other users' rows, and no app code needs them: the writes they allow are
-- done with the service role key, which bypasses RLS.
--
--   tasks:        "Enable all operations for all users"              (ALL, true)
--   action_items: "Authenticated users can read action_items"        (SELECT, true)
--   action_items: "Authenticated users can update action_items status" (UPDATE, true)
--   action_items: "Service role can insert action items"             (INSERT, true, all roles)
--   sync_state:   "Service role can manage sync_state"               (ALL, true, all roles)
--
-- To remove them from production:
--
--   DROP POLICY "Enable all operations for all users" ON public.tasks;
--   DROP POLICY "Authenticated users can read action_items" ON public.action_items;
--   DROP POLICY "Authenticated users can update action_items status" ON public.action_items;
--   DROP POLICY "Service role can insert action items" ON public.action_items;
--   DROP POLICY "Service role can manage sync_state" ON public.sync_state;
