-- 荒謬樂園 資料庫更新：人類觀察事務所、白日夢販賣機、無所事事休息區
-- 在 Supabase 後台 → SQL Editor 貼上整份並按 Run。可重複執行，不會動到既有資料。

create extension if not exists pgcrypto;

-- 共用：判斷目前登入者是否為某座樂園的居民
create or replace function public.ap_is_member(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from members where park_id = p and user_id = auth.uid())
$$;

-- ========== 白日夢販賣機 ==========
create table if not exists public.daydreams (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  author uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 300),
  created_at timestamptz not null default now()
);
create table if not exists public.daydream_shares (
  daydream_id uuid not null references public.daydreams(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  role text not null check (char_length(role) between 1 and 30),
  created_at timestamptz not null default now(),
  primary key (daydream_id, user_id)
);
alter table public.daydreams enable row level security;
alter table public.daydream_shares enable row level security;
drop policy if exists dd_select on public.daydreams;
drop policy if exists dd_insert on public.daydreams;
drop policy if exists dd_delete on public.daydreams;
create policy dd_select on public.daydreams for select using (ap_is_member(park_id));
create policy dd_insert on public.daydreams for insert with check (author = auth.uid() and ap_is_member(park_id));
create policy dd_delete on public.daydreams for delete using (author = auth.uid());
drop policy if exists ds_select on public.daydream_shares;
drop policy if exists ds_insert on public.daydream_shares;
drop policy if exists ds_delete on public.daydream_shares;
create policy ds_select on public.daydream_shares for select
  using (exists(select 1 from daydreams d where d.id = daydream_id and ap_is_member(d.park_id)));
create policy ds_insert on public.daydream_shares for insert
  with check (user_id = auth.uid() and exists(select 1 from daydreams d where d.id = daydream_id and ap_is_member(d.park_id) and d.author <> auth.uid()));
create policy ds_delete on public.daydream_shares for delete using (user_id = auth.uid());

-- ========== 無所事事休息區 ==========
create table if not exists public.rest_presence (
  park_id uuid not null references public.parks(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  seat int not null default 0,
  since timestamptz not null default now(),
  last_seen timestamptz not null default now(),
  primary key (park_id, user_id)
);
create table if not exists public.rest_actions (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  from_user uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  to_user uuid not null references public.profiles(id) on delete cascade,
  action text not null check (action in ('water','blanket','umbrella','sky','seat')),
  created_at timestamptz not null default now()
);
alter table public.rest_presence enable row level security;
alter table public.rest_actions enable row level security;
drop policy if exists rp_select on public.rest_presence;
drop policy if exists rp_write on public.rest_presence;
create policy rp_select on public.rest_presence for select using (ap_is_member(park_id));
create policy rp_write on public.rest_presence for all
  using (user_id = auth.uid()) with check (user_id = auth.uid() and ap_is_member(park_id));
drop policy if exists ra_select on public.rest_actions;
drop policy if exists ra_insert on public.rest_actions;
create policy ra_select on public.rest_actions for select using (ap_is_member(park_id));
create policy ra_insert on public.rest_actions for insert with check (
  from_user = auth.uid() and ap_is_member(park_id)
  and exists(select 1 from members m where m.park_id = rest_actions.park_id and m.user_id = to_user));

-- ========== 人類觀察事務所：你以為你很了解我嗎？ ==========
create table if not exists public.obs_games (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  a uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  b uuid not null references public.profiles(id) on delete cascade,
  deck text not null,
  cards int[] not null check (cardinality(cards) between 1 and 5),
  created_at timestamptz not null default now(),
  check (a <> b)
);
create table if not exists public.obs_answers (
  game_id uuid not null references public.obs_games(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  card int not null,
  self_choice int not null,
  guess_choice int not null,
  created_at timestamptz not null default now(),
  primary key (game_id, user_id, card)
);
create table if not exists public.obs_keeps (
  game_id uuid not null references public.obs_games(id) on delete cascade,
  card int not null,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  text text not null check (char_length(text) between 1 and 200),
  created_at timestamptz not null default now(),
  primary key (game_id, card, user_id)
);
create or replace function public.obs_is_player(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from obs_games where id = g and auth.uid() in (a, b))
$$;
-- 雙方都交卷了沒（不透露答案內容）
create or replace function public.obs_both_done(g uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select count(distinct x.user_id) = 2 from obs_answers x join obs_games o on o.id = x.game_id
  where x.game_id = g and x.user_id in (o.a, o.b)
$$;
-- 我的研究清單，附上雙方是否已作答
create or replace function public.obs_my_games(p uuid)
returns table (id uuid, a uuid, b uuid, deck text, cards int[], created_at timestamptz, a_done boolean, b_done boolean)
language sql stable security definer set search_path = public as $$
  select o.id, o.a, o.b, o.deck, o.cards, o.created_at,
    exists(select 1 from obs_answers x where x.game_id = o.id and x.user_id = o.a),
    exists(select 1 from obs_answers x where x.game_id = o.id and x.user_id = o.b)
  from obs_games o where o.park_id = p and auth.uid() in (o.a, o.b) and ap_is_member(p)
  order by o.created_at desc limit 50
$$;
alter table public.obs_games enable row level security;
alter table public.obs_answers enable row level security;
alter table public.obs_keeps enable row level security;
drop policy if exists og_select on public.obs_games;
drop policy if exists og_insert on public.obs_games;
create policy og_select on public.obs_games for select using (auth.uid() in (a, b) and ap_is_member(park_id));
create policy og_insert on public.obs_games for insert with check (
  a = auth.uid() and ap_is_member(park_id)
  and exists(select 1 from members m where m.park_id = obs_games.park_id and m.user_id = b));
-- 答案：自己的隨時看得到；對方的要等雙方都交卷才看得到（由資料庫把關，不靠前端隱藏）
drop policy if exists oa_select on public.obs_answers;
drop policy if exists oa_insert on public.obs_answers;
create policy oa_select on public.obs_answers for select
  using (user_id = auth.uid() or (obs_is_player(game_id) and obs_both_done(game_id)));
create policy oa_insert on public.obs_answers for insert
  with check (user_id = auth.uid() and obs_is_player(game_id));
drop policy if exists ok_select on public.obs_keeps;
drop policy if exists ok_insert on public.obs_keeps;
create policy ok_select on public.obs_keeps for select
  using (exists(select 1 from obs_games o where o.id = game_id and ap_is_member(o.park_id)));
create policy ok_insert on public.obs_keeps for insert
  with check (user_id = auth.uid() and obs_is_player(game_id) and obs_both_done(game_id));

grant execute on function public.ap_is_member(uuid), public.obs_is_player(uuid), public.obs_both_done(uuid), public.obs_my_games(uuid) to authenticated;
