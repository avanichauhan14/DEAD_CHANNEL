-- =====================================================
-- DEAD CHANNEL — Complete Supabase Schema, RLS, Realtime & Storage
-- Run this in Supabase Dashboard -> SQL Editor
-- Safe to run more than once (idempotent).
-- =====================================================

create extension if not exists pgcrypto;

-- =====================================================
-- 1. PROFILES (extends auth.users)
-- =====================================================
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  full_name text,
  phone text,
  username text unique,
  city text,
  created_at timestamptz default now()
);

alter table public.profiles add column if not exists bio text not null default '';
alter table public.profiles add column if not exists avatar_url text;
alter table public.profiles add column if not exists interests text[] not null default '{}';
alter table public.profiles add column if not exists alert_live_broadcasts boolean not null default true;
alter table public.profiles add column if not exists alert_group_invites boolean not null default true;
alter table public.profiles add column if not exists privacy_squad_only boolean not null default false;
alter table public.profiles add column if not exists onboarding_completed boolean not null default false;
alter table public.profiles add column if not exists last_seen_at timestamptz not null default now();

-- Username rules: 3-20 chars, letters/numbers/underscore only
alter table public.profiles
  drop constraint if exists username_format;

alter table public.profiles
  add constraint username_format
  check (username is null or username ~ '^[a-zA-Z0-9_]{3,20}$');

alter table public.profiles enable row level security;

drop policy if exists "Users can view own profile" on public.profiles;
create policy "Users can view own profile"
  on public.profiles for select
  using (auth.uid() = id);

drop policy if exists "Users can update own profile" on public.profiles;
create policy "Users can update own profile"
  on public.profiles for update
  using (auth.uid() = id)
  with check (auth.uid() = id);

drop view if exists public.public_profiles;

-- Normalize username & lock immutable fields on profiles
create or replace function public.normalize_profile_fields()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  if new.username is not null then
    new.username := nullif(regexp_replace(lower(trim(new.username)), '^@+', ''), '');
  end if;
  if tg_op = 'UPDATE' then
    new.id := old.id;
    new.created_at := old.created_at;
  end if;
  return new;
end;
$$;

drop trigger if exists trg_normalize_profile_fields on public.profiles;
create trigger trg_normalize_profile_fields
  before insert or update on public.profiles
  for each row execute procedure public.normalize_profile_fields();

-- Auto-create profile when a user signs up (compatible with enabled email confirmation)
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
declare
  clean_username text;
begin
  clean_username := nullif(
    regexp_replace(lower(coalesce(new.raw_user_meta_data->>'username', '')), '^@+', ''),
    ''
  );

  insert into public.profiles (id, full_name, username, city)
  values (
    new.id,
    nullif(trim(coalesce(new.raw_user_meta_data->>'full_name', '')), ''),
    clean_username,
    nullif(trim(coalesce(new.raw_user_meta_data->>'city', '')), '')
  )
  on conflict (id) do nothing;

  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_user();

-- Check if a username is free (callable from the frontend)
create or replace function public.is_username_available(u text)
returns boolean
language sql
security definer set search_path = ''
as $$
  select not exists (
    select 1
    from public.profiles
    where username = lower(regexp_replace(trim(u), '^@+', ''))
  );
$$;

-- =====================================================
-- 2. FRIENDSHIPS (pending -> accepted / declined)
-- =====================================================
create table if not exists public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles(id) on delete cascade,
  addressee_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint friendships_no_self check (requester_id <> addressee_id)
);

create unique index if not exists friendships_pair_uniq
  on public.friendships (least(requester_id, addressee_id), greatest(requester_id, addressee_id));

alter table public.friendships enable row level security;

create or replace function public.protect_friendship_update()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  new.id := old.id;
  new.requester_id := old.requester_id;
  new.addressee_id := old.addressee_id;
  new.created_at := old.created_at;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_protect_friendship_update on public.friendships;
create trigger trg_protect_friendship_update
  before update on public.friendships
  for each row execute procedure public.protect_friendship_update();

drop policy if exists "Users can view own friendships" on public.friendships;
create policy "Users can view own friendships"
  on public.friendships for select
  using (auth.uid() = requester_id or auth.uid() = addressee_id);

drop policy if exists "Users can send friend requests" on public.friendships;
create policy "Users can send friend requests"
  on public.friendships for insert
  with check (auth.uid() = requester_id and status = 'pending');

drop policy if exists "Recipients can respond to friend requests" on public.friendships;
create policy "Recipients can respond to friend requests"
  on public.friendships for update
  using (auth.uid() = addressee_id and status = 'pending')
  with check (auth.uid() = addressee_id and status in ('accepted', 'declined'));

drop policy if exists "Participants can remove friendships" on public.friendships;
create policy "Participants can remove friendships"
  on public.friendships for delete
  using (auth.uid() = requester_id or auth.uid() = addressee_id);

-- =====================================================
-- 3. CHANNELS, SQUADS & BROADCASTS
-- =====================================================
create table if not exists public.channels (
  id uuid primary key default gen_random_uuid(),
  channel_num text not null unique,
  slug text not null unique,
  title text not null,
  description text not null,
  genre text not null check (genre in ('news', 'entertainment', 'movie', 'sports')),
  default_tag text not null default 'LIVE',
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);

alter table public.channels enable row level security;

drop policy if exists "Channels are readable by everyone" on public.channels;
create policy "Channels are readable by everyone"
  on public.channels for select
  to anon, authenticated
  using (true);

create table if not exists public.squads (
  id uuid primary key default gen_random_uuid(),
  name text not null check (char_length(trim(name)) between 1 and 28),
  cover_url text,
  invite_code text not null unique,
  open_invite boolean not null default true,
  default_channel_id uuid references public.channels(id) on delete set null,
  active_broadcast_id uuid,
  is_live boolean not null default false,
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create or replace function public.protect_squad_immutable_fields()
returns trigger
language plpgsql
security definer set search_path = ''
as $$
begin
  new.id := old.id;
  new.created_by := old.created_by;
  new.created_at := old.created_at;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists trg_protect_squad_immutable_fields on public.squads;
create trigger trg_protect_squad_immutable_fields
  before update on public.squads
  for each row execute procedure public.protect_squad_immutable_fields();

create table if not exists public.squad_members (
  squad_id uuid not null references public.squads(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  role text not null default 'member' check (role in ('owner', 'admin', 'member')),
  last_read_at timestamptz not null default now(),
  joined_at timestamptz not null default now(),
  primary key (squad_id, user_id)
);

create table if not exists public.broadcasts (
  id uuid primary key default gen_random_uuid(),
  creator_id uuid references public.profiles(id) on delete set null,
  channel_id uuid references public.channels(id) on delete set null,
  squad_id uuid references public.squads(id) on delete set null,
  genre text not null check (genre in ('news', 'entertainment', 'movie', 'sports')),
  vibe text not null default 'Funny',
  story_prompt text not null,
  extra_details text,
  title text not null,
  tag text not null default 'AI BROADCAST',
  headline text not null,
  script_json jsonb not null default '{}'::jsonb,
  video_url text,
  video_path text,
  thumbnail_url text,
  duration_sec int not null default 6,
  status text not null default 'ready' check (status in ('queued', 'scripting', 'rendering', 'script_ready', 'ready', 'failed')),
  error_message text,
  visibility text not null default 'public' check (visibility in ('public', 'squad', 'private')),
  is_featured boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.broadcasts add column if not exists video_path text;

do $$
declare
  c_name text;
begin
  for c_name in
    select con.conname
    from pg_constraint con
    join pg_class rel on rel.oid = con.conrelid
    join pg_namespace nsp on nsp.oid = rel.relnamespace
    where nsp.nspname = 'public'
      and rel.relname = 'broadcasts'
      and con.contype = 'c'
      and pg_get_constraintdef(con.oid) ilike '%status%'
  loop
    execute format('alter table public.broadcasts drop constraint if exists %I', c_name);
  end loop;

  alter table public.broadcasts
    add constraint broadcasts_status_check
    check (status in ('queued', 'scripting', 'rendering', 'script_ready', 'ready', 'failed'));
end $$;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'squads_active_broadcast_fk'
  ) then
    alter table public.squads
      add constraint squads_active_broadcast_fk
      foreign key (active_broadcast_id) references public.broadcasts(id) on delete set null;
  end if;
end $$;

-- Security-definer membership & caller-scoped relationship helpers
create or replace function public.is_squad_member(target_squad_id uuid)
returns boolean
language sql
security definer set search_path = ''
as $$
  select exists (
    select 1
    from public.squad_members
    where squad_id = target_squad_id
      and user_id = auth.uid()
  );
$$;

create or replace function public.are_friends(user_a uuid, user_b uuid)
returns boolean
language sql
security definer set search_path = ''
as $$
  select
    auth.uid() is not null
    and (user_a = auth.uid() or user_b = auth.uid())
    and exists (
      select 1
      from public.friendships f
      where f.status = 'accepted'
        and (
          (f.requester_id = user_a and f.addressee_id = user_b)
          or (f.requester_id = user_b and f.addressee_id = user_a)
        )
    );
$$;

create or replace function public.shares_squad(user_a uuid, user_b uuid)
returns boolean
language sql
security definer set search_path = ''
as $$
  select
    auth.uid() is not null
    and (user_a = auth.uid() or user_b = auth.uid())
    and exists (
      select 1
      from public.squad_members sm1
      join public.squad_members sm2 on sm1.squad_id = sm2.squad_id
      where sm1.user_id = user_a
        and sm2.user_id = user_b
    );
$$;

alter table public.squads enable row level security;
alter table public.squad_members enable row level security;
alter table public.broadcasts enable row level security;

-- Squads RLS
drop policy if exists "Squad members can view squads" on public.squads;
create policy "Squad members can view squads"
  on public.squads for select
  using (created_by = auth.uid() or public.is_squad_member(id));

drop policy if exists "Authenticated users can create squads" on public.squads;
create policy "Authenticated users can create squads"
  on public.squads for insert
  with check (auth.uid() = created_by);

drop policy if exists "Squad members can update active Group TV" on public.squads;
drop policy if exists "Squad owners can update squad settings" on public.squads;
create policy "Squad owners can update squad settings"
  on public.squads for update
  using (created_by = auth.uid())
  with check (created_by = auth.uid());

drop policy if exists "Squad owners can delete squads" on public.squads;
create policy "Squad owners can delete squads"
  on public.squads for delete
  using (created_by = auth.uid());

-- Squad Members RLS
drop policy if exists "Squad members can view member list" on public.squad_members;
create policy "Squad members can view member list"
  on public.squad_members for select
  using (public.is_squad_member(squad_id));

drop policy if exists "Users or squad creators can add members" on public.squad_members;
drop policy if exists "Squad owners can add accepted friends" on public.squad_members;
create policy "Squad owners can add accepted friends"
  on public.squad_members for insert
  with check (
    role = 'member'
    and public.are_friends(auth.uid(), user_id)
    and exists (
      select 1 from public.squads s
      where s.id = squad_id and s.created_by = auth.uid()
    )
  );

drop policy if exists "Members can update own read timestamp" on public.squad_members;
create policy "Members can update own read timestamp"
  on public.squad_members for update
  using (auth.uid() = user_id)
  with check (auth.uid() = user_id);

drop policy if exists "Members or creators can remove membership" on public.squad_members;
create policy "Members or creators can remove membership"
  on public.squad_members for delete
  using (
    auth.uid() = user_id
    or exists (
      select 1 from public.squads s
      where s.id = squad_id and s.created_by = auth.uid()
    )
  );

-- Broadcasts RLS
drop policy if exists "Users can view permitted broadcasts" on public.broadcasts;
create policy "Users can view permitted broadcasts"
  on public.broadcasts for select
  to authenticated
  using (
    visibility = 'public'
    or creator_id = auth.uid()
    or (squad_id is not null and public.is_squad_member(squad_id))
  );

drop policy if exists "Authenticated users can insert broadcasts" on public.broadcasts;
create policy "Authenticated users can insert broadcasts"
  on public.broadcasts for insert
  with check (
    auth.uid() = creator_id
    and (squad_id is null or public.is_squad_member(squad_id))
  );

drop policy if exists "Creators can update own broadcasts" on public.broadcasts;
create policy "Creators can update own broadcasts"
  on public.broadcasts for update
  using (auth.uid() = creator_id)
  with check (
    auth.uid() = creator_id
    and (squad_id is null or public.is_squad_member(squad_id))
  );

drop policy if exists "Creators can delete own broadcasts" on public.broadcasts;
create policy "Creators can delete own broadcasts"
  on public.broadcasts for delete
  using (auth.uid() = creator_id);

-- =====================================================
-- 4. PER-SQUAD AWARDS & SECRET-BALLOT VOTING
-- =====================================================
create table if not exists public.award_ceremonies (
  id uuid primary key default gen_random_uuid(),
  squad_id uuid not null references public.squads(id) on delete cascade,
  ceremony_number int not null default 1,
  title text not null default 'SQUAD AWARDS',
  subtitle text not null default 'Season Finale · Voting closes at midnight',
  status text not null default 'live' check (status in ('live', 'closed')),
  winner_name text,
  winner_category text,
  winner_avatar_url text,
  closes_at timestamptz default (now() + interval '24 hours'),
  created_by uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.award_categories (
  id uuid primary key default gen_random_uuid(),
  ceremony_id uuid not null references public.award_ceremonies(id) on delete cascade,
  slug text not null,
  title text not null,
  quip text not null,
  sort_order int not null default 0,
  unique (ceremony_id, slug)
);

create table if not exists public.award_nominees (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.award_categories(id) on delete cascade,
  profile_id uuid references public.profiles(id) on delete set null,
  display_name text not null,
  avatar_url text,
  blurb text not null,
  sort_order int not null default 0
);

create table if not exists public.award_votes (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.award_categories(id) on delete cascade,
  nominee_id uuid not null references public.award_nominees(id) on delete cascade,
  voter_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (category_id, voter_id)
);

alter table public.award_ceremonies enable row level security;
alter table public.award_categories enable row level security;
alter table public.award_nominees enable row level security;
alter table public.award_votes enable row level security;

drop policy if exists "Squad members can view ceremonies" on public.award_ceremonies;
create policy "Squad members can view ceremonies"
  on public.award_ceremonies for select
  using (public.is_squad_member(squad_id));

drop policy if exists "Squad members can create ceremonies" on public.award_ceremonies;
drop policy if exists "Squad owners can create ceremonies" on public.award_ceremonies;
create policy "Squad owners can create ceremonies"
  on public.award_ceremonies for insert
  with check (
    exists (
      select 1 from public.squads s
      where s.id = squad_id and s.created_by = auth.uid()
    )
  );

drop policy if exists "Squad members can view categories" on public.award_categories;
create policy "Squad members can view categories"
  on public.award_categories for select
  using (
    exists (
      select 1 from public.award_ceremonies c
      where c.id = ceremony_id and public.is_squad_member(c.squad_id)
    )
  );

drop policy if exists "Squad members can view nominees" on public.award_nominees;
create policy "Squad members can view nominees"
  on public.award_nominees for select
  using (
    exists (
      select 1
      from public.award_categories cat
      join public.award_ceremonies c on c.id = cat.ceremony_id
      where cat.id = category_id and public.is_squad_member(c.squad_id)
    )
  );

drop policy if exists "Squad members can view votes" on public.award_votes;
drop policy if exists "Voters can view own votes only" on public.award_votes;
create policy "Voters can view own votes only"
  on public.award_votes for select
  using (auth.uid() = voter_id);

drop policy if exists "Squad members can cast votes" on public.award_votes;
create policy "Squad members can cast votes"
  on public.award_votes for insert
  with check (
    auth.uid() = voter_id
    and exists (
      select 1
      from public.award_nominees n
      join public.award_categories cat on cat.id = n.category_id
      join public.award_ceremonies c on c.id = cat.ceremony_id
      where n.id = nominee_id
        and n.category_id = award_votes.category_id
        and c.status = 'live'
        and (c.closes_at is null or c.closes_at > now())
        and public.is_squad_member(c.squad_id)
    )
  );

drop policy if exists "Voters can update own vote" on public.award_votes;
create policy "Voters can update own vote"
  on public.award_votes for update
  using (auth.uid() = voter_id)
  with check (
    auth.uid() = voter_id
    and exists (
      select 1
      from public.award_nominees n
      join public.award_categories cat on cat.id = n.category_id
      join public.award_ceremonies c on c.id = cat.ceremony_id
      where n.id = nominee_id
        and n.category_id = award_votes.category_id
        and c.status = 'live'
        and (c.closes_at is null or c.closes_at > now())
        and public.is_squad_member(c.squad_id)
    )
  );

-- =====================================================
-- 5. MESSAGES (Squad Chat + 1-on-1 DMs) & SAVED TAPES
-- =====================================================
create table if not exists public.messages (
  id uuid primary key default gen_random_uuid(),
  squad_id uuid references public.squads(id) on delete cascade,
  recipient_id uuid references public.profiles(id) on delete cascade,
  sender_id uuid not null references public.profiles(id) on delete cascade,
  body text,
  shared_broadcast_id uuid references public.broadcasts(id) on delete set null,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  constraint messages_target_check check (num_nonnulls(squad_id, recipient_id) = 1),
  constraint messages_content_check check (
    coalesce(length(trim(body)), 0) > 0 or shared_broadcast_id is not null
  )
);

alter table public.messages drop constraint if exists messages_target_check;
alter table public.messages
  add constraint messages_target_check
  check (num_nonnulls(squad_id, recipient_id) = 1);

create index if not exists messages_squad_created_idx on public.messages (squad_id, created_at desc);
create index if not exists messages_dm_created_idx on public.messages (sender_id, recipient_id, created_at desc);

alter table public.messages enable row level security;

drop policy if exists "Users can view squad or direct messages" on public.messages;
create policy "Users can view squad or direct messages"
  on public.messages for select
  using (
    (squad_id is not null and public.is_squad_member(squad_id))
    or (recipient_id is not null and (auth.uid() = sender_id or auth.uid() = recipient_id))
  );

drop policy if exists "Users can send squad or direct messages" on public.messages;
create policy "Users can send squad or direct messages"
  on public.messages for insert
  with check (
    auth.uid() = sender_id
    and (
      (squad_id is not null and public.is_squad_member(squad_id))
      or (
        recipient_id is not null
        and auth.uid() <> recipient_id
        and (
          public.are_friends(auth.uid(), recipient_id)
          or public.shares_squad(auth.uid(), recipient_id)
        )
      )
    )
    and (
      shared_broadcast_id is null
      or exists (
        select 1 from public.broadcasts b
        where b.id = shared_broadcast_id
          and (
            b.visibility = 'public'
            or b.creator_id = auth.uid()
            or (b.squad_id is not null and public.is_squad_member(b.squad_id))
          )
      )
    )
  );

drop policy if exists "Recipients can mark DMs read" on public.messages;

drop policy if exists "Senders can delete own messages" on public.messages;
create policy "Senders can delete own messages"
  on public.messages for delete
  using (auth.uid() = sender_id);

create table if not exists public.saved_tapes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  broadcast_id uuid not null references public.broadcasts(id) on delete cascade,
  category text not null default 'news' check (category in ('news', 'comedy', 'trailers', 'group')),
  created_at timestamptz not null default now(),
  unique (user_id, broadcast_id)
);

alter table public.saved_tapes enable row level security;

drop policy if exists "Users can view own saved tapes" on public.saved_tapes;
create policy "Users can view own saved tapes"
  on public.saved_tapes for select
  using (auth.uid() = user_id);

drop policy if exists "Users can save tapes" on public.saved_tapes;
create policy "Users can save tapes"
  on public.saved_tapes for insert
  with check (
    auth.uid() = user_id
    and exists (
      select 1 from public.broadcasts b
      where b.id = broadcast_id
        and (
          b.visibility = 'public'
          or b.creator_id = auth.uid()
          or (b.squad_id is not null and public.is_squad_member(b.squad_id))
        )
    )
  );

drop policy if exists "Users can delete own saved tapes" on public.saved_tapes;
create policy "Users can delete own saved tapes"
  on public.saved_tapes for delete
  using (auth.uid() = user_id);

-- =====================================================
-- 6. RATE-LIMIT TABLES & SECURITY-DEFINER RPCS
-- =====================================================
create table if not exists public.invite_code_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  attempted_at timestamptz not null default now()
);

create index if not exists invite_code_attempts_user_time_idx
  on public.invite_code_attempts (user_id, attempted_at desc);

alter table public.invite_code_attempts enable row level security;

create table if not exists public.profile_search_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  attempted_at timestamptz not null default now()
);

create index if not exists profile_search_attempts_user_time_idx
  on public.profile_search_attempts (user_id, attempted_at desc);

alter table public.profile_search_attempts enable row level security;

create or replace function public.search_public_profiles(p_query text)
returns table (
  id uuid,
  full_name text,
  username text,
  avatar_url text
)
language plpgsql
security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_clean text;
  v_escaped text;
  v_recent_count int;
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  v_clean := regexp_replace(trim(coalesce(p_query, '')), '^@+', '');
  v_clean := regexp_replace(v_clean, '[%_\\]', '', 'g');

  if char_length(v_clean) < 2 then
    return;
  end if;

  perform pg_catalog.pg_advisory_xact_lock(1002, pg_catalog.hashtext(v_uid::text));

  select count(*) into v_recent_count
  from public.profile_search_attempts
  where user_id = v_uid
    and attempted_at > now() - interval '5 minutes';

  if v_recent_count >= 20 then
    raise exception 'Too many search requests. Please wait a few minutes.';
  end if;

  insert into public.profile_search_attempts (user_id) values (v_uid);

  v_escaped := replace(replace(replace(v_clean, '\', '\\'), '%', '\%'), '_', '\_');

  return query
  select p.id, p.full_name, p.username, p.avatar_url
  from public.profiles p
  where p.id <> v_uid
    and (
      p.username ilike '%' || v_escaped || '%' escape '\'
      or coalesce(p.full_name, '') ilike '%' || v_escaped || '%' escape '\'
    )
  order by p.username asc nulls last
  limit 10;
end;
$$;

create or replace function public.get_visible_profiles(p_ids uuid[])
returns table (
  id uuid,
  full_name text,
  username text,
  city text,
  bio text,
  avatar_url text,
  last_seen_at timestamptz
)
language sql
security definer set search_path = ''
as $$
  select p.id, p.full_name, p.username, p.city, p.bio, p.avatar_url, p.last_seen_at
  from public.profiles p
  where auth.uid() is not null
    and p.id = any(p_ids)
    and (
      p.id = auth.uid()
      or public.are_friends(auth.uid(), p.id)
      or public.shares_squad(auth.uid(), p.id)
      or exists (
        select 1 from public.friendships f
        where (f.requester_id = auth.uid() and f.addressee_id = p.id)
           or (f.addressee_id = auth.uid() and f.requester_id = p.id)
      )
    );
$$;

drop function if exists public.set_squad_group_tv(uuid, uuid, boolean);
create or replace function public.set_squad_group_tv(
  p_squad_id uuid,
  p_broadcast_id uuid,
  p_is_live boolean default true
)
returns table (
  id uuid,
  active_broadcast_id uuid,
  is_live boolean,
  updated_at timestamptz
)
language plpgsql
security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null or not public.is_squad_member(p_squad_id) then
    raise exception 'Not a member of this squad';
  end if;

  if p_broadcast_id is not null and not exists (
    select 1 from public.broadcasts b
    where b.id = p_broadcast_id
      and (
        b.visibility = 'public'
        or (b.visibility = 'squad' and b.squad_id = p_squad_id)
      )
  ) then
    raise exception 'Broadcast cannot be played in this squad';
  end if;

  return query
  update public.squads s
  set active_broadcast_id = p_broadcast_id,
      is_live = coalesce(p_is_live, true),
      updated_at = now()
  where s.id = p_squad_id
  returning s.id, s.active_broadcast_id, s.is_live, s.updated_at;
end;
$$;

create or replace function public.get_ceremony_tally(p_ceremony_id uuid)
returns table (
  category_id uuid,
  nominee_id uuid,
  vote_count bigint,
  percentage int,
  voted_by_me boolean
)
language plpgsql
security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_squad_id uuid;
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  select c.squad_id into v_squad_id
  from public.award_ceremonies c
  where c.id = p_ceremony_id;

  if v_squad_id is null or not public.is_squad_member(v_squad_id) then
    raise exception 'Not authorized for this ceremony';
  end if;

  return query
  with cat_counts as (
    select
      n.category_id,
      n.id as nominee_id,
      count(v.id) as votes,
      bool_or(v.voter_id = v_uid) as is_mine
    from public.award_nominees n
    join public.award_categories cat on cat.id = n.category_id
    left join public.award_votes v on v.nominee_id = n.id
    where cat.ceremony_id = p_ceremony_id
    group by n.category_id, n.id
  ),
  cat_totals as (
    select category_id, sum(votes) as total_votes
    from cat_counts
    group by category_id
  )
  select
    cc.category_id,
    cc.nominee_id,
    cc.votes as vote_count,
    case
      when ct.total_votes > 0 then round((cc.votes::numeric * 100) / ct.total_votes)::int
      else 0
    end as percentage,
    coalesce(cc.is_mine, false) as voted_by_me
  from cat_counts cc
  join cat_totals ct on ct.category_id = cc.category_id;
end;
$$;

create or replace function public.mark_dm_read(p_sender_id uuid)
returns void
language plpgsql
security definer set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;

  update public.messages
  set read_at = now()
  where recipient_id = auth.uid()
    and sender_id = p_sender_id
    and read_at is null;
end;
$$;

create or replace function public.ensure_squad_ceremony(target_squad_id uuid)
returns uuid
language plpgsql
security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_ceremony_id uuid;
  v_cat record;
  v_member record;
  v_sort int;
begin
  if v_uid is null or not public.is_squad_member(target_squad_id) then
    raise exception 'Not authorized for this squad';
  end if;

  select id into v_ceremony_id
  from public.award_ceremonies
  where squad_id = target_squad_id and status = 'live'
  order by created_at desc
  limit 1;

  if v_ceremony_id is null then
    insert into public.award_ceremonies (squad_id, ceremony_number, title, subtitle, status)
    values (target_squad_id, 1, 'SQUAD AWARDS', 'Season Finale · Voting closes at midnight', 'live')
    returning id into v_ceremony_id;

    insert into public.award_categories (ceremony_id, slug, title, quip, sort_order) values
      (v_ceremony_id, 'procrastinator', 'Biggest Procrastinator', '"Left 14 unread messages and still said ''almost there.''"', 1),
      (v_ceremony_id, 'dramatic', 'Most Dramatic Friend', '"Turned a 10-minute rain delay into a three-act tragedy."', 2),
      (v_ceremony_id, 'comedian', 'Group Comedian', '"Carries the entire squad chat with 2 AM voice notes."', 3),
      (v_ceremony_id, 'mainchar', 'Main Character Energy', '"Walks into the cafe like a 90s sitcom theme song is playing."', 4);
  end if;

  for v_cat in
    select id, slug from public.award_categories where ceremony_id = v_ceremony_id
  loop
    v_sort := 0;
    for v_member in
      select p.id, coalesce(p.full_name, '@' || p.username, 'Squad Member') as display_name, p.avatar_url
      from public.squad_members sm
      join public.profiles p on p.id = sm.user_id
      where sm.squad_id = target_squad_id
      order by sm.joined_at asc
    loop
      v_sort := v_sort + 1;
      if not exists (
        select 1 from public.award_nominees
        where category_id = v_cat.id and profile_id = v_member.id
      ) then
        insert into public.award_nominees (category_id, profile_id, display_name, avatar_url, blurb, sort_order)
        values (
          v_cat.id,
          v_member.id,
          v_member.display_name,
          v_member.avatar_url,
          case v_cat.slug
            when 'procrastinator' then '3 alarms, still 40m late'
            when 'dramatic' then 'Deserves a season finale cliffhanger'
            when 'comedian' then 'Unmatched 2 AM voice-note energy'
            else 'Has an imaginary camera following them'
          end,
          v_sort
        );
      end if;
    end loop;
  end loop;

  return v_ceremony_id;
end;
$$;

create or replace function public.create_squad_with_members(
  p_name text,
  p_cover_url text default null,
  p_default_channel_id uuid default null,
  p_open_invite boolean default true,
  p_member_ids uuid[] default '{}'
)
returns public.squads
language plpgsql
security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_raw text;
  v_code text;
  v_squad public.squads;
  v_member_id uuid;
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  if char_length(trim(coalesce(p_name, ''))) not between 1 and 28 then
    raise exception 'Squad name must be 1 to 28 characters';
  end if;

  v_raw := upper(replace(pg_catalog.gen_random_uuid()::text, '-', ''));
  v_code := substr(v_raw, 1, 4) || '-' || substr(v_raw, 5, 4);

  insert into public.squads (name, cover_url, invite_code, open_invite, default_channel_id, is_live, created_by)
  values (trim(p_name), p_cover_url, v_code, coalesce(p_open_invite, true), p_default_channel_id, false, v_uid)
  returning * into v_squad;

  insert into public.squad_members (squad_id, user_id, role)
  values (v_squad.id, v_uid, 'owner')
  on conflict do nothing;

  if p_member_ids is not null then
    foreach v_member_id in array p_member_ids loop
      if v_member_id is not null
         and v_member_id <> v_uid
         and public.are_friends(v_uid, v_member_id)
         and exists (
           select 1 from public.profiles p
           where p.id = v_member_id and p.alert_group_invites = true
         )
      then
        insert into public.squad_members (squad_id, user_id, role)
        values (v_squad.id, v_member_id, 'member')
        on conflict do nothing;
      end if;
    end loop;
  end if;

  perform public.ensure_squad_ceremony(v_squad.id);

  return v_squad;
end;
$$;

drop function if exists public.join_squad_by_code(text);
create or replace function public.join_squad_by_code(code text)
returns jsonb
language plpgsql
security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_recent_failures int;
  v_squad public.squads;
begin
  if v_uid is null then
    return jsonb_build_object('joined', false, 'error', 'Not authenticated');
  end if;

  perform pg_catalog.pg_advisory_xact_lock(1001, pg_catalog.hashtext(v_uid::text));

  select count(*) into v_recent_failures
  from public.invite_code_attempts
  where user_id = v_uid
    and attempted_at > now() - interval '15 minutes';

  if v_recent_failures >= 5 then
    return jsonb_build_object(
      'joined', false,
      'error', 'Too many invalid invite code attempts. Try again in 15 minutes.'
    );
  end if;

  if char_length(trim(coalesce(code, ''))) < 4 then
    insert into public.invite_code_attempts (user_id) values (v_uid);
    return jsonb_build_object('joined', false, 'error', 'Invalid squad code');
  end if;

  select * into v_squad
  from public.squads
  where upper(invite_code) = upper(trim(code))
    and open_invite = true
  limit 1;

  if v_squad.id is null then
    insert into public.invite_code_attempts (user_id) values (v_uid);
    return jsonb_build_object('joined', false, 'error', 'Squad code not found or invite closed');
  end if;

  insert into public.squad_members (squad_id, user_id, role)
  values (v_squad.id, v_uid, 'member')
  on conflict do nothing;

  perform public.ensure_squad_ceremony(v_squad.id);

  return jsonb_build_object(
    'joined', true,
    'squad', jsonb_build_object(
      'id', v_squad.id,
      'name', v_squad.name,
      'cover_url', v_squad.cover_url,
      'default_channel_id', v_squad.default_channel_id,
      'active_broadcast_id', v_squad.active_broadcast_id,
      'is_live', v_squad.is_live
    )
  );
end;
$$;

-- Explicit REVOKE ALL FROM PUBLIC, anon, authenticated + minimal GRANTs
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.normalize_profile_fields() from public, anon, authenticated;
revoke all on function public.protect_friendship_update() from public, anon, authenticated;
revoke all on function public.protect_squad_immutable_fields() from public, anon, authenticated;

revoke all on function public.is_username_available(text) from public, anon, authenticated;
grant execute on function public.is_username_available(text) to anon, authenticated;

revoke all on function public.is_squad_member(uuid) from public, anon, authenticated;
grant execute on function public.is_squad_member(uuid) to authenticated;

revoke all on function public.are_friends(uuid, uuid) from public, anon, authenticated;
grant execute on function public.are_friends(uuid, uuid) to authenticated;

revoke all on function public.shares_squad(uuid, uuid) from public, anon, authenticated;
grant execute on function public.shares_squad(uuid, uuid) to authenticated;

revoke all on function public.search_public_profiles(text) from public, anon, authenticated;
grant execute on function public.search_public_profiles(text) to authenticated;

revoke all on function public.get_visible_profiles(uuid[]) from public, anon, authenticated;
grant execute on function public.get_visible_profiles(uuid[]) to authenticated;

revoke all on function public.set_squad_group_tv(uuid, uuid, boolean) from public, anon, authenticated;
grant execute on function public.set_squad_group_tv(uuid, uuid, boolean) to authenticated;

revoke all on function public.get_ceremony_tally(uuid) from public, anon, authenticated;
grant execute on function public.get_ceremony_tally(uuid) to authenticated;

revoke all on function public.mark_dm_read(uuid) from public, anon, authenticated;
grant execute on function public.mark_dm_read(uuid) to authenticated;

revoke all on function public.ensure_squad_ceremony(uuid) from public, anon, authenticated;
grant execute on function public.ensure_squad_ceremony(uuid) to authenticated;

revoke all on function public.create_squad_with_members(text, text, uuid, boolean, uuid[]) from public, anon, authenticated;
grant execute on function public.create_squad_with_members(text, text, uuid, boolean, uuid[]) to authenticated;

revoke all on function public.join_squad_by_code(text) from public, anon, authenticated;
grant execute on function public.join_squad_by_code(text) to authenticated;

-- =====================================================
-- 7. REALTIME PUBLICATIONS
-- =====================================================
do $$
begin
  alter publication supabase_realtime add table public.messages;
exception when duplicate_object then null;
end $$;

do $$
begin
  alter publication supabase_realtime add table public.squads;
exception when duplicate_object then null;
end $$;

do $$
begin
  alter publication supabase_realtime add table public.friendships;
exception when duplicate_object then null;
end $$;

-- =====================================================
-- 8. STORAGE BUCKETS & POLICIES
-- =====================================================
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'avatars',
  'avatars',
  true,
  5242880,
  array['image/jpeg', 'image/png', 'image/webp', 'image/gif']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values (
  'broadcasts',
  'broadcasts',
  false,
  104857600,
  array['video/mp4', 'image/jpeg', 'image/png', 'image/webp']
)
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Avatar images are publicly readable" on storage.objects;
create policy "Avatar images are publicly readable"
  on storage.objects for select
  using (bucket_id = 'avatars');

drop policy if exists "Users can upload own avatar" on storage.objects;
create policy "Users can upload own avatar"
  on storage.objects for insert
  to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Users can update own avatar" on storage.objects;
create policy "Users can update own avatar"
  on storage.objects for update
  to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Users can delete own avatar" on storage.objects;
create policy "Users can delete own avatar"
  on storage.objects for delete
  to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = auth.uid()::text);

drop policy if exists "Broadcast media is publicly readable" on storage.objects;
drop policy if exists "Authorized users can read broadcast media" on storage.objects;
create policy "Authorized users can read broadcast media"
  on storage.objects for select
  to authenticated
  using (
    bucket_id = 'broadcasts'
    and exists (
      select 1 from public.broadcasts b
      where b.video_path = name
        and (
          b.visibility = 'public'
          or b.creator_id = auth.uid()
          or (b.squad_id is not null and public.is_squad_member(b.squad_id))
        )
    )
  );

drop policy if exists "Authenticated users can upload broadcast media" on storage.objects;
create policy "Authenticated users can upload broadcast media"
  on storage.objects for insert
  to authenticated
  with check (
    bucket_id = 'broadcasts'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "Users can update own broadcast media" on storage.objects;
create policy "Users can update own broadcast media"
  on storage.objects for update
  to authenticated
  using (
    bucket_id = 'broadcasts'
    and (storage.foldername(name))[1] = auth.uid()::text
  )
  with check (
    bucket_id = 'broadcasts'
    and (storage.foldername(name))[1] = auth.uid()::text
  );

drop policy if exists "Users can delete own broadcast media" on storage.objects;
create policy "Users can delete own broadcast media"
  on storage.objects for delete
  to authenticated
  using (
    bucket_id = 'broadcasts'
    and (storage.foldername(name))[1] = auth.uid()::text
  );
