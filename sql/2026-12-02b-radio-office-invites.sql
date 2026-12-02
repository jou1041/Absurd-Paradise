-- 荒謬樂園 資料庫更新（第二批）：平行宇宙電台、沒有明天事務所、本月辯論、無所事事邀請函、白日夢共同收藏
-- 需先執行過 2026-12-02-observe-daydream-rest.sql。可重複執行，不會動到既有資料。

-- ========== 平行宇宙電台 ==========
create table if not exists public.universes (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  author uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  freq text not null check (char_length(freq) <= 10),
  body text not null check (char_length(body) between 1 and 300),
  created_at timestamptz not null default now()
);
create table if not exists public.universe_tunes (
  universe_id uuid not null references public.universes(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (universe_id, user_id)
);
alter table public.universes enable row level security;
alter table public.universe_tunes enable row level security;
drop policy if exists un_select on public.universes;
drop policy if exists un_insert on public.universes;
drop policy if exists un_delete on public.universes;
create policy un_select on public.universes for select using (ap_is_member(park_id));
create policy un_insert on public.universes for insert with check (author = auth.uid() and ap_is_member(park_id));
create policy un_delete on public.universes for delete using (author = auth.uid());
drop policy if exists ut_select on public.universe_tunes;
drop policy if exists ut_insert on public.universe_tunes;
drop policy if exists ut_delete on public.universe_tunes;
create policy ut_select on public.universe_tunes for select
  using (exists(select 1 from universes u where u.id = universe_id and ap_is_member(u.park_id)));
create policy ut_insert on public.universe_tunes for insert
  with check (user_id = auth.uid() and exists(select 1 from universes u where u.id = universe_id and ap_is_member(u.park_id)));
create policy ut_delete on public.universe_tunes for delete using (user_id = auth.uid());

-- ========== 沒有明天事務所：今天想留下的瞬間 ==========
create table if not exists public.moments (
  park_id uuid not null references public.parks(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  day date not null,
  kind text not null check (kind in ('sky','friend','food','music','quiet','ordinary')),
  shared boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (park_id, user_id, day)
);
alter table public.moments enable row level security;
drop policy if exists mo_select on public.moments;
drop policy if exists mo_write on public.moments;
-- 自己的全部看得到；別人的只有選擇放進展覽的才看得到
create policy mo_select on public.moments for select
  using (user_id = auth.uid() or (shared and ap_is_member(park_id)));
create policy mo_write on public.moments for all
  using (user_id = auth.uid()) with check (user_id = auth.uid() and ap_is_member(park_id));

-- ========== 莫比 vs 昨日：本月辯論投票 ==========
create table if not exists public.debate_votes (
  park_id uuid not null references public.parks(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  month text not null check (month ~ '^\d{4}-\d{2}$'),
  side text not null check (side in ('m','y','both')),
  created_at timestamptz not null default now(),
  primary key (park_id, user_id, month)
);
alter table public.debate_votes enable row level security;
drop policy if exists dv_select on public.debate_votes;
drop policy if exists dv_write on public.debate_votes;
create policy dv_select on public.debate_votes for select using (ap_is_member(park_id));
create policy dv_write on public.debate_votes for all
  using (user_id = auth.uid()) with check (user_id = auth.uid() and ap_is_member(park_id));

-- ========== 無所事事邀請函 ==========
create table if not exists public.rest_invites (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  from_user uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  to_user uuid not null references public.profiles(id) on delete cascade,
  seen boolean not null default false,
  created_at timestamptz not null default now(),
  check (from_user <> to_user)
);
alter table public.rest_invites enable row level security;
drop policy if exists ri_select on public.rest_invites;
drop policy if exists ri_insert on public.rest_invites;
drop policy if exists ri_update on public.rest_invites;
create policy ri_select on public.rest_invites for select
  using (ap_is_member(park_id) and auth.uid() in (from_user, to_user));
create policy ri_insert on public.rest_invites for insert with check (
  from_user = auth.uid() and ap_is_member(park_id)
  and exists(select 1 from members m where m.park_id = rest_invites.park_id and m.user_id = to_user));
-- 收件人只能把信標記為已讀
create policy ri_update on public.rest_invites for update using (to_user = auth.uid()) with check (to_user = auth.uid());

-- ========== 白日夢共同收藏品（作者與股東雙方同意） ==========
create table if not exists public.daydream_keeps (
  daydream_id uuid not null references public.daydreams(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (daydream_id, user_id)
);
alter table public.daydream_keeps enable row level security;
drop policy if exists dk_select on public.daydream_keeps;
drop policy if exists dk_insert on public.daydream_keeps;
drop policy if exists dk_delete on public.daydream_keeps;
create policy dk_select on public.daydream_keeps for select
  using (exists(select 1 from daydreams d where d.id = daydream_id and ap_is_member(d.park_id)));
create policy dk_insert on public.daydream_keeps for insert with check (
  user_id = auth.uid() and exists(select 1 from daydreams d where d.id = daydream_id and ap_is_member(d.park_id)
    and (d.author = auth.uid() or exists(select 1 from daydream_shares s where s.daydream_id = d.id and s.user_id = auth.uid()))));
create policy dk_delete on public.daydream_keeps for delete using (user_id = auth.uid());
