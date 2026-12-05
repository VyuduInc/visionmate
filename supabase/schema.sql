-- Visionmate schema v1 — Supabase (Postgres 15+)
-- Run in the Supabase SQL editor, or: supabase db push
--
-- Product rules encoded here (from the prototype's "Decided"/"Guess" notes):
--   * Support or Interest, one at a time, switchable      -> unique pair row
--   * Interest carries an optional 200-char note          -> char_length check
--   * Support counts are public; Interest is private      -> RLS on subscription type
--   * Only the board owner sends the first message        -> only owner creates conversations
--   * "Not for me" is silent                              -> passes visible to passer only
--   * Home ("living") photos only to accepted people      -> storage policy on `living` bucket
--   * Board minimums before showing in Discover           -> board_is_complete() + view

create extension if not exists pgcrypto;

-- ---------- profiles ----------
create table public.profiles (
  id            uuid primary key references auth.users(id) on delete cascade,
  name          text not null,
  age           int  check (age between 18 and 120),
  city          text,
  gender        text,
  seeking       text check (seeking in ('women','men','everyone')) default 'everyone',
  headline      text,
  bio           text,
  money_badge   text check (money_badge in ('split','provider','even','flow','income')),
  money_details text[] not null default '{}'
    check (money_details <@ array['payfirst','splitdates','joint','separate','debtfree','saving','talk']::text[]),
  money_note    text,
  goals_badge   text check (goals_badge in ('together','before','both')),
  goals_note    text,
  show_money    boolean not null default true,
  show_goals    boolean not null default true,
  prompts       jsonb not null default '[]',  -- [[question, answer], ...]
  music         jsonb,                        -- {spotify:{url,title}, youtube:{url,title}}
  created_at    timestamptz not null default now()
);

-- ---------- pins (vision board) ----------
create table public.pins (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null references public.profiles(id) on delete cascade,
  category    text not null check (category in ('home','career','dreams')),
  kind        text not null default 'note' check (kind in ('photo','note')),
  title       text not null,
  note        text,
  image_path  text,             -- storage path in the `pins` bucket
  meta        jsonb not null default '{}',  -- placeholder-art descriptor while uploads are pending
  aspect      real default 1,
  position    int not null default 0,
  created_at  timestamptz not null default now()
);
create index pins_owner_idx on public.pins(owner_id);

-- ---------- timeline milestones ----------
create table public.timeline_entries (
  id          uuid primary key default gen_random_uuid(),
  owner_id    uuid not null references public.profiles(id) on delete cascade,
  track       text not null check (track in ('best','worst')),
  year_label  text not null,
  title       text not null,
  note        text,
  plan        text,             -- worst-case "how I'd handle it"
  position    int not null default 0,
  created_at  timestamptz not null default now()
);
create index timeline_owner_idx on public.timeline_entries(owner_id);

-- ---------- photos ----------
-- Headshots live in the public `headshots` bucket; living-room photos in the
-- private `living` bucket. Rows track moderation state — nothing shows in the
-- app until status = 'approved'.
create table public.photos (
  id           uuid primary key default gen_random_uuid(),
  owner_id     uuid not null references public.profiles(id) on delete cascade,
  kind         text not null check (kind in ('headshot','living')),
  storage_path text not null,
  caption      text,
  meta         jsonb not null default '{}',  -- placeholder-art descriptor while uploads are pending
  status       text not null default 'pending' check (status in ('pending','approved','rejected')),
  position     int not null default 0,
  created_at   timestamptz not null default now()
);
create index photos_owner_idx on public.photos(owner_id);

-- ---------- subscriptions (Support | Interest) ----------
create table public.subscriptions (
  id            uuid primary key default gen_random_uuid(),
  subscriber_id uuid not null references public.profiles(id) on delete cascade,
  owner_id      uuid not null references public.profiles(id) on delete cascade,
  type          text not null check (type in ('support','interest')),
  note          text check (note is null or char_length(note) <= 200),
  created_at    timestamptz not null default now(),
  unique (subscriber_id, owner_id),
  check (subscriber_id <> owner_id)
);
create index subscriptions_owner_idx on public.subscriptions(owner_id);
create index subscriptions_subscriber_idx on public.subscriptions(subscriber_id);

-- ---------- passes ("not for me") ----------
create table public.passes (
  passer_id  uuid not null references public.profiles(id) on delete cascade,
  passed_id  uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (passer_id, passed_id)
);

-- ---------- conversations & messages ----------
-- A conversation exists only when the board owner accepts someone from their
-- Interest column — so the first message is always the owner's.
create table public.conversations (
  id         uuid primary key default gen_random_uuid(),
  owner_id   uuid not null references public.profiles(id) on delete cascade,
  member_id  uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  unique (owner_id, member_id)
);

create table public.messages (
  id              uuid primary key default gen_random_uuid(),
  conversation_id uuid not null references public.conversations(id) on delete cascade,
  sender_id       uuid not null references public.profiles(id) on delete cascade,
  body            text not null check (char_length(body) <= 4000),
  created_at      timestamptz not null default now()
);
create index messages_conversation_idx on public.messages(conversation_id, created_at);

-- ---------- blocks & reports (trust & safety) ----------
create table public.blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id)
);

create table public.reports (
  id          uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reported_id uuid not null references public.profiles(id) on delete cascade,
  reason      text not null check (reason in ('spam','content','harass','under18','other')),
  note        text check (char_length(coalesce(note,'')) <= 500),
  created_at  timestamptz not null default now()
);
create index reports_reported_idx on public.reports(reported_id);

-- ---------- entitlements (Stripe → who paid) ----------
create table public.entitlements (
  user_id               uuid primary key references public.profiles(id) on delete cascade,
  stripe_customer_id    text,
  stripe_subscription_id text,
  price_id              text,
  status                text not null default 'none',  -- active|trialing|past_due|canceled|none
  current_period_end    timestamptz,
  updated_at            timestamptz not null default now()
);

-- ---------- board completeness ----------
-- Guess-rule: 2 approved headshots, 2 approved living photos, 5 pins,
-- 2 milestones in each timeline track.
create or replace function public.board_is_complete(p uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select (select count(*) from photos           where owner_id = p and kind = 'headshot' and status = 'approved') >= 2
     and (select count(*) from photos           where owner_id = p and kind = 'living'   and status = 'approved') >= 2
     and (select count(*) from pins             where owner_id = p) >= 5
     and (select count(*) from timeline_entries where owner_id = p and track = 'best')  >= 2
     and (select count(*) from timeline_entries where owner_id = p and track = 'worst') >= 2;
$$;

-- Feed query: `select * from discoverable_profiles`
create view public.discoverable_profiles as
  select * from public.profiles where public.board_is_complete(id);

-- Safe "{owner_uuid}/{file}" path parsing for storage policies — returns null
-- instead of erroring on files placed at a bucket root.
create or replace function public.first_folder_uuid(obj_name text)
returns uuid language plpgsql immutable as $$
begin
  return ((storage.foldername(obj_name))[1])::uuid;
exception when others then return null;
end $$;

-- Accepted-member check used by photo RLS and the `living` storage policy.
create or replace function public.is_accepted(board_owner uuid, viewer uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.conversations
    where owner_id = board_owner and member_id = viewer
  );
$$;

-- ---------- row level security ----------
alter table public.profiles          enable row level security;
alter table public.pins              enable row level security;
alter table public.timeline_entries  enable row level security;
alter table public.photos            enable row level security;
alter table public.subscriptions     enable row level security;
alter table public.passes            enable row level security;
alter table public.conversations     enable row level security;
alter table public.messages          enable row level security;
alter table public.blocks            enable row level security;
alter table public.reports           enable row level security;
alter table public.entitlements      enable row level security;

-- profiles: readable by all signed-in users, writable only by owner
create policy "profiles readable"      on public.profiles for select to authenticated using (true);
create policy "own profile insert"     on public.profiles for insert to authenticated with check (id = auth.uid());
create policy "own profile update"     on public.profiles for update to authenticated using (id = auth.uid());

-- pins & timeline: boards are public to signed-in users, owner writes
create policy "pins readable"          on public.pins for select to authenticated using (true);
create policy "own pins write"         on public.pins for all    to authenticated using (owner_id = auth.uid()) with check (owner_id = auth.uid());
create policy "timeline readable"      on public.timeline_entries for select to authenticated using (true);
create policy "own timeline write"     on public.timeline_entries for all to authenticated using (owner_id = auth.uid()) with check (owner_id = auth.uid());

-- photos: rows readable if approved, or yours; writes only as yourself.
-- (File-level privacy for `living` is enforced by the storage policy below.)
create policy "approved or own photos" on public.photos for select to authenticated
  using (status = 'approved' or owner_id = auth.uid());
create policy "own photos write"       on public.photos for all to authenticated
  using (owner_id = auth.uid()) with check (owner_id = auth.uid());

-- subscriptions: support rows are public; interest rows only to the two people
create policy "support subs public"    on public.subscriptions for select to authenticated using (type = 'support');
create policy "interest subs private"  on public.subscriptions for select to authenticated
  using (type = 'interest' and (subscriber_id = auth.uid() or owner_id = auth.uid()));
create policy "subscribe as self"      on public.subscriptions for insert to authenticated
  with check (subscriber_id = auth.uid());
create policy "resubscribe as self"    on public.subscriptions for update to authenticated
  using (subscriber_id = auth.uid()) with check (subscriber_id = auth.uid());
create policy "unsubscribe as self"    on public.subscriptions for delete to authenticated
  using (subscriber_id = auth.uid());

-- passes: only the passer ever sees them ("not for me" is silent)
create policy "own passes"             on public.passes for all to authenticated
  using (passer_id = auth.uid()) with check (passer_id = auth.uid());

-- conversations: the owner creates by accepting; both participants read
create policy "owner accepts"          on public.conversations for insert to authenticated
  with check (owner_id = auth.uid() and exists (
    select 1 from public.subscriptions s
    where s.owner_id = auth.uid() and s.subscriber_id = member_id and s.type = 'interest'));
create policy "participants read"      on public.conversations for select to authenticated
  using (owner_id = auth.uid() or member_id = auth.uid());
create policy "owner can remove"       on public.conversations for delete to authenticated
  using (owner_id = auth.uid());

-- messages: participants only
create policy "participants read msgs" on public.messages for select to authenticated
  using (exists (select 1 from public.conversations c
    where c.id = conversation_id and (c.owner_id = auth.uid() or c.member_id = auth.uid())));
create policy "participants send"      on public.messages for insert to authenticated
  with check (sender_id = auth.uid() and exists (select 1 from public.conversations c
    where c.id = conversation_id and (c.owner_id = auth.uid() or c.member_id = auth.uid())));

-- blocks: only the blocker ever sees them (blocking is silent)
create policy "own blocks"             on public.blocks for all to authenticated
  using (blocker_id = auth.uid()) with check (blocker_id = auth.uid());

-- reports: file as yourself, read back only your own
create policy "report as self"         on public.reports for insert to authenticated
  with check (reporter_id = auth.uid());
create policy "own reports"            on public.reports for select to authenticated
  using (reporter_id = auth.uid());

-- entitlements: read own row only (writes happen via service role in the webhook)
create policy "own entitlement"        on public.entitlements for select to authenticated
  using (user_id = auth.uid());

-- ---------- storage ----------
-- Two buckets: `headshots` (public) and `living` (private — accepted members only).
-- Paths inside each: {owner_uuid}/{filename}
insert into storage.buckets (id, name, public)
values ('headshots','headshots',true), ('living','living',false), ('pins','pins',true)
on conflict (id) do nothing;

create policy "upload own headshots" on storage.objects for insert to authenticated
  with check (bucket_id = 'headshots' and public.first_folder_uuid(name) = auth.uid());
create policy "own headshot files"   on storage.objects for all to authenticated
  using (bucket_id = 'headshots' and public.first_folder_uuid(name) = auth.uid());

create policy "upload own pins"      on storage.objects for insert to authenticated
  with check (bucket_id = 'pins' and public.first_folder_uuid(name) = auth.uid());
create policy "own pin files"        on storage.objects for all to authenticated
  using (bucket_id = 'pins' and public.first_folder_uuid(name) = auth.uid());

-- living photos: only the owner and members they've accepted can read
create policy "upload own living"    on storage.objects for insert to authenticated
  with check (bucket_id = 'living' and public.first_folder_uuid(name) = auth.uid());
create policy "own living files"     on storage.objects for delete to authenticated
  using (bucket_id = 'living' and public.first_folder_uuid(name) = auth.uid());
create policy "living read gated"    on storage.objects for select to authenticated
  using (bucket_id = 'living' and (
    public.first_folder_uuid(name) = auth.uid()
    or public.is_accepted(public.first_folder_uuid(name), auth.uid())
  ));

-- ---------- realtime ----------
-- Chat messages stream to open threads. (No-op outside Supabase.)
do $$ begin
  alter publication supabase_realtime add table public.messages;
exception when undefined_object then null;
end $$;
