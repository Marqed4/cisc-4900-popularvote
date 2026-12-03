-- PopularVote schema (CISC 4900 / v4900)
-- Paste this into the Supabase SQL editor on a fresh project.
--
-- The Flask backend uses the service_role key, which skips row level security.
-- The browser only has the anon key, so RLS is on and the browser can only touch
-- what the frontend actually uses:
--   sessions          read 7 public columns (Sidebar history and privacy tier badge)
--   user_sessions     own rows only (signed-in users)
--   user_submissions  own rows only (signed-in users)
--   submissions       backend only (ciphertext JSON for encrypted sessions)
--   clusters          backend only
--   session_viewers   backend only (hashed device ids for hashed identity sessions)
--
-- Privacy tiers, set per session when it is created:
--   encrypted        questions are ciphertext, the server never holds the key
--   hashed_identity  device ids are hashed in the browser before they are sent
--   key_check        a small encrypted blob the browser uses to confirm a typed key is right

create table if not exists sessions (
  code text primary key,
  phase text not null default 'OPEN',
  tags text[] not null default '{}'::text[],
  title text,
  description text,
  host_notes text,
  expansion_round integer not null default 0,
  curators jsonb not null default '[]'::jsonb,
  encrypted boolean not null default false,
  hashed_identity boolean not null default false,
  -- encrypted verifier written once by the host, never plaintext. null until set.
  key_check text,
  created_at timestamptz not null default now()
);

create table if not exists submissions (
  id uuid primary key default gen_random_uuid(),
  session_code text not null references sessions(code) on delete cascade,
  -- plaintext, or '{"ciphertext": "...", "nonce": "..."}' for encrypted sessions
  content text not null,
  participant_answer text,
  is_curator boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists clusters (
  id uuid primary key default gen_random_uuid(),
  session_code text not null references sessions(code) on delete cascade,
  representative_query text,
  submission_count integer not null default 0,
  questions jsonb not null default '[]'::jsonb,
  answer text,
  upvote_count integer not null default 0,
  previewed_questions jsonb not null default '[]'::jsonb,
  selected_questions jsonb not null default '[]'::jsonb,
  contextual_facts jsonb not null default '[]'::jsonb,
  participant_answers jsonb not null default '[]'::jsonb,
  created_at timestamptz not null default now()
);

-- One row per unique device per session. The primary key does the deduplication, so
-- refreshes, reconnects and two tabs racing cannot double count. In a hashed_identity
-- session device_id is the browser-side hash, not the raw device id.
create table if not exists session_viewers (
  session_code text not null references sessions(code) on delete cascade,
  device_id text not null,
  first_seen timestamptz not null default now(),
  primary key (session_code, device_id)
);

-- Signed-in users only. user_id comes from Supabase Auth.
create table if not exists user_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_code text not null,
  role text,
  dismissed boolean not null default false,
  saved_at timestamptz not null default now(),
  unique (user_id, session_code)
);

create table if not exists user_submissions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  session_code text not null,
  submission_id uuid,
  content text,
  submitted_at timestamptz not null default now(),
  unique (user_id, submission_id)
);

-- Indexes for the lookups the backend and frontend actually run
create index if not exists submissions_session_code_idx on submissions (session_code);
create index if not exists clusters_session_code_idx on clusters (session_code, created_at);
create index if not exists user_submissions_lookup_idx on user_submissions (user_id, session_code);
create index if not exists sessions_phase_idx on sessions (phase);

-- Atomic updates the backend calls with rpc(). Without them it falls back to
-- read, change, write back, which can lose an update when two requests overlap.
create or replace function append_participant_answer(p_id uuid, p_answer jsonb)
returns void language sql as $$
  update clusters
  set participant_answers = participant_answers || jsonb_build_array(p_answer)
  where id = p_id;
$$;

create or replace function increment_expansion_round(p_code text)
returns void language sql as $$
  update sessions set expansion_round = expansion_round + 1 where code = p_code;
$$;

revoke execute on function append_participant_answer(uuid, jsonb) from public, anon, authenticated;
revoke execute on function increment_expansion_round(text) from public, anon, authenticated;
grant execute on function append_participant_answer(uuid, jsonb) to service_role;
grant execute on function increment_expansion_round(text) to service_role;

-- Row level security
alter table sessions enable row level security;
alter table submissions enable row level security;
alter table clusters enable row level security;
alter table user_sessions enable row level security;
alter table user_submissions enable row level security;
alter table session_viewers enable row level security;

-- Take everything away from the browser roles, then add back only what's needed
revoke all on sessions, submissions, clusters, session_viewers, user_sessions, user_submissions from anon, authenticated;

grant all on sessions, submissions, clusters, session_viewers, user_sessions, user_submissions to service_role;

-- sessions: anyone can read just these columns (never host_notes, curators or key_check).
-- encrypted and hashed_identity are readable because the sidebar history shows a privacy tier badge.
grant select (code, phase, tags, title, created_at, encrypted, hashed_identity) on sessions to anon, authenticated;
drop policy if exists "sessions public read" on sessions;
create policy "sessions public read" on sessions
  for select to anon, authenticated using (true);

-- user_sessions: a signed-in user only gets their own rows
grant select, insert, update, delete on user_sessions to authenticated;
drop policy if exists "user_sessions own rows" on user_sessions;
create policy "user_sessions own rows" on user_sessions
  for all to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- user_submissions: same
grant select, insert, update, delete on user_submissions to authenticated;
drop policy if exists "user_submissions own rows" on user_submissions;
create policy "user_submissions own rows" on user_submissions
  for all to authenticated
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

-- submissions, clusters and session_viewers: RLS is on with no policies, so only service_role can touch them.