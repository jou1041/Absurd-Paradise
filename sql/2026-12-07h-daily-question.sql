-- 人生轉蛋機：今日一題（每個樂園每天同一題；先回答，才能看朋友今天的答案）
alter table public.fragments add column if not exists qday date;
drop policy if exists fr_insert on public.fragments;
create policy fr_insert on public.fragments for insert with check (
  author = auth.uid() and ap_is_member(park_id) and (official = false or ap_is_admin()) and (qday is null or qday = fr_today()));

-- 今天已經有幾位居民回答（回答前也看得到數字）
create or replace function public.fr_q_count(p uuid) returns int
language sql stable security definer set search_path = public as $$
  select case when ap_is_member(p) then (select count(distinct author)::int from fragments where park_id = p and qday = fr_today()) else 0 end
$$;

-- 朋友今天的答案：自己回答過才看得到，作者匿名
create or replace function public.fr_q_answers(p uuid)
returns table (id uuid, category text, title text, extra text, reason text, tags text[], created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select f.id, f.category, f.title, f.extra, f.reason, f.tags, f.created_at
  from fragments f
  where f.park_id = p and f.qday = fr_today() and f.author <> auth.uid() and ap_is_member(p)
    and exists (select 1 from fragments m where m.park_id = p and m.qday = fr_today() and m.author = auth.uid())
  order by f.created_at desc
$$;
grant execute on function public.fr_q_count(uuid), public.fr_q_answers(uuid) to authenticated;
