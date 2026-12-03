-- 荒謬樂園 資料庫更新（第九批）：白日夢販賣機・64 顆樂園盲盒、這個夢算我一份、想認識做這個夢的人
-- 需先執行過前八批更新。可重複執行，不會刪除既有資料。

-- 抽過哪些朋友的盲盒（優先抽沒看過的）
create table if not exists public.dd_seen (
  daydream_id uuid not null references public.daydreams(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (daydream_id, user_id)
);
alter table public.dd_seen enable row level security;
drop policy if exists dsn_all on public.dd_seen;
create policy dsn_all on public.dd_seen for all using (user_id = auth.uid())
  with check (user_id = auth.uid() and ap_is_member(dd_park(daydream_id)) and not dd_is_mine(daydream_id));

-- 只抽還沒看過的朋友盲盒；都看過就回傳空
create or replace function public.dd_draw_new(p uuid)
returns table (id uuid, body text, created_at timestamptz, shares jsonb, my_role text)
language sql volatile security definer set search_path = public as $$
  select d.id, d.body, d.created_at,
    coalesce((select jsonb_agg(jsonb_build_object('role', s.role, 'name', pr.name) order by s.created_at)
              from daydream_shares s join profiles pr on pr.id = s.user_id where s.daydream_id = d.id), '[]'::jsonb),
    (select s.role from daydream_shares s where s.daydream_id = d.id and s.user_id = auth.uid())
  from daydreams d
  where d.park_id = p and ap_is_member(p) and d.author <> auth.uid()
    and not exists(select 1 from dd_seen x where x.daydream_id = d.id and x.user_id = auth.uid())
  order by random() limit 1
$$;
grant execute on function public.dd_draw_new(uuid) to authenticated;

-- 樂園提供的盲盒：「這個夢算我一份」收藏（只有自己看得到）
create table if not exists public.dd_collect (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  box text not null check (box ~ '^n[0-9]{1,3}$'),
  created_at timestamptz not null default now(),
  primary key (user_id, box)
);
alter table public.dd_collect enable row level security;
drop policy if exists dc_all on public.dd_collect;
create policy dc_all on public.dd_collect for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- 想認識做這個夢的人：雙方同意才揭曉
create table if not exists public.dd_meets (
  daydream_id uuid not null references public.daydreams(id) on delete cascade,
  requester uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted','declined')),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  primary key (daydream_id, requester)
);
alter table public.dd_meets enable row level security;
drop policy if exists dm_select on public.dd_meets;
drop policy if exists dm_insert on public.dd_meets;
create policy dm_select on public.dd_meets for select using (requester = auth.uid());
create policy dm_insert on public.dd_meets for insert with check (
  requester = auth.uid() and status = 'pending' and answered_at is null
  and ap_is_member(dd_park(daydream_id)) and not dd_is_mine(daydream_id)
  and exists(select 1 from dd_seen x where x.daydream_id = dd_meets.daydream_id and x.user_id = auth.uid()));

-- 作者看到：誰想認識自己的哪一個夢
create or replace function public.dd_meet_inbox(p uuid)
returns table (daydream_id uuid, body text, requester uuid, name text, avatar jsonb, status text, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select m.daydream_id, d.body, m.requester, pr.name, pr.avatar, m.status, m.created_at
  from dd_meets m join daydreams d on d.id = m.daydream_id join profiles pr on pr.id = m.requester
  where d.park_id = p and d.author = auth.uid()
  order by m.created_at desc
$$;
-- 作者回覆
create or replace function public.dd_meet_answer(target uuid, who uuid, ok boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists(select 1 from daydreams where id = target and author = auth.uid()) then
    raise exception 'not your daydream';
  end if;
  update dd_meets set status = case when ok then 'accepted' else 'declined' end, answered_at = now()
  where daydream_id = target and requester = who and status = 'pending';
end $$;
-- 提出請求的人看到：同意之後才知道作者是誰
create or replace function public.dd_meet_mine(p uuid)
returns table (daydream_id uuid, body text, status text, author_name text, author_avatar jsonb, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select m.daydream_id, d.body, m.status,
    case when m.status = 'accepted' then pr.name end,
    case when m.status = 'accepted' then pr.avatar end,
    m.created_at
  from dd_meets m join daydreams d on d.id = m.daydream_id join profiles pr on pr.id = d.author
  where d.park_id = p and m.requester = auth.uid()
  order by m.created_at desc
$$;
grant execute on function public.dd_meet_inbox(uuid), public.dd_meet_answer(uuid, uuid, boolean), public.dd_meet_mine(uuid) to authenticated;
