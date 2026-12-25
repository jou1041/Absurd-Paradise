-- 「有人把你的夢帶走了」：朋友收藏你的夢、轉到你的蛋，隔天進樂園時地圖上方會出現一句話。
-- 只告訴作者「有」或「沒有」，不回傳是誰、哪一個、幾個人、什麼時候。
-- 只算到昨天為止，避免作者拿「剛剛誰來過」去對時間猜人；當天取消收藏就不會通知。
-- 只從執行這份更新之後開始算，以前的收藏不會通知。
-- 只新增資料表與函式，不動既有資料。可重複執行。

insert into public._ap_migrations(k) values ('liked_news') on conflict (k) do nothing;

-- 每位居民在每座樂園看到哪一天為止（換手機也不會重複出現）
create table if not exists public.liked_seen (
  user_id uuid not null references public.profiles(id) on delete cascade,
  park_id uuid not null references public.parks(id) on delete cascade,
  upto timestamptz not null,
  primary key (user_id, park_id)
);
-- 不開放直接讀寫，一律透過下面兩個函式
alter table public.liked_seen enable row level security;

create or replace function public.liked_today() returns timestamptz
language sql stable set search_path = public as $$
  select date_trunc('day', now() at time zone 'Asia/Taipei') at time zone 'Asia/Taipei'
$$;

create or replace function public.liked_news(p uuid)
returns table (dream boolean, egg boolean, upto timestamptz)
language sql stable security definer set search_path = public as $$
  with r as (
    select coalesce((select s.upto from liked_seen s where s.user_id = auth.uid() and s.park_id = p),
                    (select m.at from _ap_migrations m where m.k = 'liked_news')) as lo,
           liked_today() as hi
  )
  select
    exists(select 1 from daydreams d
           join dd_collect c on c.box = 'd:' || d.id::text
           join members m on m.park_id = d.park_id and m.user_id = c.user_id
           where d.park_id = p and d.author = auth.uid() and c.user_id <> d.author
             and c.created_at >= r.lo and c.created_at < r.hi),
    exists(select 1 from fragments f join fragment_draws g on g.fragment_id = f.id
           where f.park_id = p and f.author = auth.uid() and f.shared and g.user_id <> f.author
             and g.drawn_at >= r.lo and g.drawn_at < r.hi),
    r.hi
  from r where ap_is_member(p)
$$;

-- 看過了。最多只能記到今天零點，不會漏掉今天才發生的事
create or replace function public.liked_ack(p uuid, t timestamptz) returns void
language plpgsql security definer set search_path = public as $$
begin
  if t is null or not ap_is_member(p) then return; end if;
  insert into liked_seen(user_id, park_id, upto) values (auth.uid(), p, least(t, liked_today()))
  on conflict (user_id, park_id) do update set upto = greatest(liked_seen.upto, excluded.upto);
end
$$;

revoke all on function public.liked_news(uuid), public.liked_ack(uuid, timestamptz) from public, anon;
grant execute on function public.liked_news(uuid), public.liked_ack(uuid, timestamptz) to authenticated;
