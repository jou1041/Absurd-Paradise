-- 白日夢販賣機：抽一個少一個（每位居民各自一份庫存）
-- 朋友存的：抽過就不會再抽到（dd_seen 已經有紀錄），抽完就是售完，有人存新的就補貨。
-- 樂園庫存：抽過的盒子改存在資料庫（換手機也接得上），全部抽完可以自己選擇重新上架一輪。
-- 可重複執行。

create table if not exists public.dd_box_seen (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  box smallint not null check (box between 0 and 999),
  seen_at timestamptz not null default now(),
  primary key (user_id, box)
);
alter table public.dd_box_seen enable row level security;
drop policy if exists dbs_all on public.dd_box_seen;
create policy dbs_all on public.dd_box_seen for all using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, delete on public.dd_box_seen to authenticated;

-- 朋友存的：總數、我還沒抽過的數量
create or replace function public.dd_left(p uuid)
returns table (total int, remaining int)
language sql stable security definer set search_path = public as $$
  select count(*)::int,
         count(*) filter (where not exists(select 1 from dd_seen x where x.daydream_id = d.id and x.user_id = auth.uid()))::int
  from daydreams d where d.park_id = p and ap_is_member(p) and d.author <> auth.uid()
$$;
grant execute on function public.dd_left(uuid) to authenticated;

-- 我抽過的朋友盲盒（重新打開用）
create or replace function public.dd_seen_list(p uuid)
returns table (id uuid, body text, created_at timestamptz, seen_at timestamptz)
language sql stable security definer set search_path = public as $$
  select d.id, d.body, d.created_at, x.created_at
  from dd_seen x join daydreams d on d.id = x.daydream_id
  where x.user_id = auth.uid() and d.park_id = p and ap_is_member(p)
  order by x.created_at desc
$$;
grant execute on function public.dd_seen_list(uuid) to authenticated;
