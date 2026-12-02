-- 荒謬樂園 資料庫更新（第三批）：白日夢匿名盲盒
-- 白日夢的作者只有自己看得到。其他居民只能透過「抽盲盒」拿到內容，拿不到作者是誰。
-- 需先執行過前兩批更新。可重複執行，不會刪除任何白日夢。

create or replace function public.dd_park(target uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select park_id from daydreams where id = target
$$;
create or replace function public.dd_is_mine(target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from daydreams where id = target and author = auth.uid())
$$;

-- 白日夢本身：只有作者能直接讀取（別人的連作者欄位都拿不到）
drop policy if exists dd_select on public.daydreams;
create policy dd_select on public.daydreams for select using (author = auth.uid());

-- 入股：同樂園居民看得到股東名冊；不能入股自己的夢（不用透露作者也能檢查）
drop policy if exists ds_select on public.daydream_shares;
drop policy if exists ds_insert on public.daydream_shares;
create policy ds_select on public.daydream_shares for select using (ap_is_member(dd_park(daydream_id)));
create policy ds_insert on public.daydream_shares for insert
  with check (user_id = auth.uid() and ap_is_member(dd_park(daydream_id)) and not dd_is_mine(daydream_id));

-- 抽一個盲盒：隨機回傳一顆別人的白日夢，不含作者
create or replace function public.dd_draw(p uuid, skip uuid default null)
returns table (id uuid, body text, created_at timestamptz, shares jsonb, my_role text)
language sql volatile security definer set search_path = public as $$
  select d.id, d.body, d.created_at,
    coalesce((select jsonb_agg(jsonb_build_object('role', s.role, 'name', pr.name) order by s.created_at)
              from daydream_shares s join profiles pr on pr.id = s.user_id where s.daydream_id = d.id), '[]'::jsonb),
    (select s.role from daydream_shares s where s.daydream_id = d.id and s.user_id = auth.uid())
  from daydreams d
  where d.park_id = p and ap_is_member(p) and d.author <> auth.uid() and (skip is null or d.id <> skip)
  order by random() limit 1
$$;
-- 重新打開某一顆已抽到的盲盒（例如入股之後）
create or replace function public.dd_get(target uuid)
returns table (id uuid, body text, created_at timestamptz, shares jsonb, my_role text)
language sql stable security definer set search_path = public as $$
  select d.id, d.body, d.created_at,
    coalesce((select jsonb_agg(jsonb_build_object('role', s.role, 'name', pr.name) order by s.created_at)
              from daydream_shares s join profiles pr on pr.id = s.user_id where s.daydream_id = d.id), '[]'::jsonb),
    (select s.role from daydream_shares s where s.daydream_id = d.id and s.user_id = auth.uid())
  from daydreams d
  where d.id = target and ap_is_member(d.park_id) and d.author <> auth.uid()
$$;
-- 機器裡有幾個別人的盲盒
create or replace function public.dd_count(p uuid) returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from daydreams where park_id = p and ap_is_member(p) and author <> auth.uid()
$$;
grant execute on function public.dd_park(uuid), public.dd_is_mine(uuid), public.dd_draw(uuid, uuid), public.dd_get(uuid), public.dd_count(uuid) to authenticated;
