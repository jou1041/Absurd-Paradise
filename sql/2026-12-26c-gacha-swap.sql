-- 人生轉蛋機「一顆換一顆」：回答一題小事，換一個朋友對同一題的回答。
-- 匿名由資料庫把關：
--   1. 兩張表前端都讀不到，只能透過下面的函式，而函式從不回傳作者、轉到的人或時間。
--   2. 今天才放的蛋，要等到今天有三個以上的人放過，或過了午夜才轉得到，避免拿「剛剛誰來過」猜人。
--   3. 「我也是」「想聽多一點」和多說的那句話，都隔天（台北時間）才送到。
--   4. 用一顆換到以前慢慢寫的蛋時，作者不會看到是誰轉到的，次數也隔天才增加。
-- 題目的文字在 gacha.js，這裡只存第幾題。
-- 只新增資料表與函式，並更新 fr_landed、fr_mine；不動既有資料。可重複執行。

create table if not exists public.sw_eggs (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  author uuid not null references public.profiles(id) on delete cascade,
  q smallint not null check (q between 0 and 999),
  body text not null check (char_length(btrim(body)) between 1 and 60),
  day date not null default (now() at time zone 'Asia/Taipei')::date,
  spent boolean not null default false,
  more text check (char_length(btrim(more)) between 1 and 200),
  more_day date,
  created_at timestamptz not null default now()
);
create index if not exists sw_eggs_park_idx on public.sw_eggs(park_id, q);
create index if not exists sw_eggs_author_idx on public.sw_eggs(author, park_id);

create table if not exists public.sw_draws (
  egg_id uuid not null references public.sw_eggs(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  metoo boolean not null default false,
  curious boolean not null default false,
  day date not null default (now() at time zone 'Asia/Taipei')::date,
  seen boolean not null default false,       -- 放蛋的人看過這個回應了
  more_seen boolean not null default false,  -- 想聽的人看過多說的那句了
  drawn_at timestamptz not null default now(),
  primary key (egg_id, user_id)
);
create index if not exists sw_draws_user_idx on public.sw_draws(user_id);

alter table public.sw_eggs enable row level security;
alter table public.sw_draws enable row level security;
revoke all on public.sw_eggs, public.sw_draws from public, anon, authenticated;

create or replace function public.sw_today() returns date
language sql stable as $$ select (now() at time zone 'Asia/Taipei')::date $$;

-- 內部用：我現在轉得到的蛋（別人放的、沒轉過的、不會洩漏剛剛誰來過的）
create or replace function public.sw_pool(p uuid) returns setof public.sw_eggs
language sql stable security definer set search_path = public as $$
  select e.* from sw_eggs e
  where e.park_id = p and e.author <> auth.uid() and ap_is_member(p)
    and not exists(select 1 from sw_draws d where d.egg_id = e.id and d.user_id = auth.uid())
    and (e.day < sw_today() or
         (select count(distinct t.author) from sw_eggs t where t.park_id = p and t.day = sw_today() and t.author <> auth.uid()) >= 3)
$$;

-- 內部用：以前慢慢寫的、分享出來的蛋裡，我還沒轉過的
create or replace function public.sw_old(p uuid) returns setof uuid
language sql stable security definer set search_path = public as $$
  select f.id from fragments f
  where f.park_id = p and ap_is_member(p) and f.author <> auth.uid() and f.shared
    and (not f.official or fr_official_on(p))
    and (f.created_at at time zone 'Asia/Taipei')::date < sw_today()
    and not exists(select 1 from fragment_draws d where d.fragment_id = f.id and d.user_id = auth.uid())
$$;

-- credits：還能轉幾次；ready：有沒有蛋可以轉；asks：朋友答過、我還沒答的題；done：我答過的題；news：有沒有還沒看的回應
create or replace function public.sw_state(p uuid)
returns table (credits int, ready boolean, asks int[], done int[], news boolean)
language sql stable security definer set search_path = public as $$
  select
    (select count(*)::int from sw_eggs e where e.park_id = p and e.author = auth.uid() and not e.spent),
    exists(select 1 from sw_pool(p)) or exists(select 1 from sw_old(p)),
    coalesce((select array_agg(distinct o.q::int) from sw_pool(p) o
              where not exists(select 1 from sw_eggs m where m.park_id = p and m.author = auth.uid() and m.q = o.q)), '{}'),
    coalesce((select array_agg(distinct m.q::int) from sw_eggs m where m.park_id = p and m.author = auth.uid()), '{}'),
    exists(select 1 from sw_draws d join sw_eggs e on e.id = d.egg_id
           where e.park_id = p and e.author = auth.uid() and (d.metoo or d.curious) and d.day < sw_today() and not d.seen)
    or exists(select 1 from sw_draws d join sw_eggs e on e.id = d.egg_id
           where e.park_id = p and d.user_id = auth.uid() and d.curious and e.more_day < sw_today() and not d.more_seen)
  where ap_is_member(p)
$$;

create or replace function public.sw_put(p uuid, n int, txt text) returns uuid
language plpgsql security definer set search_path = public as $$
declare nid uuid;
begin
  if not coalesce(ap_is_member(p), false) then raise exception 'NOT_MEMBER'; end if;
  if n is null or n not between 0 and 999 then raise exception 'BAD_Q'; end if;
  if char_length(btrim(coalesce(txt, ''))) not between 1 and 60 then raise exception 'BAD_LENGTH'; end if;
  if (select count(*) from sw_eggs where park_id = p and author = auth.uid() and day = sw_today()) >= 30 then raise exception 'TOO_MANY'; end if;
  insert into sw_eggs(park_id, author, q, body) values (p, auth.uid(), n, btrim(txt)) returning id into nid;
  return nid;
end
$$;

-- 用掉自己的一顆，換一顆別人的：先找同一題，再找別題，最後才是以前慢慢寫的蛋。
-- 都沒有就什麼都不回傳，自己那顆也不會用掉，之後再來換。
-- kind：egg＝同一種小蛋；old＝以前慢慢寫的蛋（id 是 fragments 的）
create or replace function public.sw_draw(p uuid)
returns table (kind text, id uuid, q int, body text)
language plpgsql security definer set search_path = public as $$
declare coin sw_eggs; got sw_eggs; old uuid;
begin
  if not coalesce(ap_is_member(p), false) then raise exception 'NOT_MEMBER'; end if;
  select e.* into coin from sw_eggs e
    where e.park_id = p and e.author = auth.uid() and not e.spent
    order by e.created_at desc limit 1 for update skip locked;
  if coin.id is null then raise exception 'NO_COIN'; end if;
  select o.* into got from sw_pool(p) o
    order by (o.q = coin.q) desc,
      (select count(*) from sw_draws d join sw_eggs x on x.id = d.egg_id where d.user_id = auth.uid() and x.author = o.author),
      random()
    limit 1;
  if got.id is not null then
    insert into sw_draws(egg_id, user_id) values (got.id, auth.uid());
    update sw_eggs e set spent = true where e.id = coin.id;
    return query select 'egg'::text, got.id, got.q::int, got.body;
    return;
  end if;
  select o into old from sw_old(p) o order by random() limit 1;
  if old is not null then
    insert into fragment_draws(fragment_id, user_id, named) values (old, auth.uid(), false);
    update sw_eggs e set spent = true where e.id = coin.id;
    return query select 'old'::text, old, null::int, null::text;
  end if;
end
$$;

-- 回應轉到的那顆。當天可以改，過了午夜就送出去了
create or replace function public.sw_react(e uuid, a boolean, b boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  update sw_draws d set metoo = coalesce(a, false), curious = coalesce(b, false), day = sw_today()
  where d.egg_id = e and d.user_id = auth.uid()
    and (d.day = sw_today() or not (d.metoo or d.curious));
  if not found then raise exception 'SENT'; end if;
end
$$;

-- 我放過的。回應只算到昨天，只有人數，沒有是誰
create or replace function public.sw_mine(p uuid)
returns table (id uuid, q int, body text, metoo int, curious int, more text, fresh boolean)
language sql stable security definer set search_path = public as $$
  select e.id, e.q::int, e.body,
    (count(*) filter (where d.metoo))::int, (count(*) filter (where d.curious))::int, e.more,
    coalesce(bool_or((d.metoo or d.curious) and not d.seen), false)
  from sw_eggs e left join sw_draws d on d.egg_id = e.id and d.day < sw_today()
  where e.park_id = p and e.author = auth.uid() and ap_is_member(p)
  group by e.id order by e.created_at desc limit 200
$$;

-- 我換到的。sent＝回應已經送出去了；more 只給按過「想聽多一點」的人，隔天才看得到
create or replace function public.sw_got(p uuid)
returns table (id uuid, q int, body text, metoo boolean, curious boolean, sent boolean, more text, fresh boolean)
language sql stable security definer set search_path = public as $$
  select e.id, e.q::int, e.body, d.metoo, d.curious, (d.metoo or d.curious) and d.day < sw_today(),
    case when d.curious and e.more_day < sw_today() then e.more end,
    d.curious and coalesce(e.more_day < sw_today(), false) and not d.more_seen
  from sw_draws d join sw_eggs e on e.id = d.egg_id
  where e.park_id = p and d.user_id = auth.uid() and ap_is_member(p)
  order by d.drawn_at desc limit 200
$$;

create or replace function public.sw_seen(p uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(ap_is_member(p), false) then return; end if;
  update sw_draws d set seen = true from sw_eggs e
    where e.id = d.egg_id and e.park_id = p and e.author = auth.uid() and d.day < sw_today() and not d.seen;
  update sw_draws d set more_seen = true from sw_eggs e
    where e.id = d.egg_id and e.park_id = p and d.user_id = auth.uid() and d.curious and e.more_day < sw_today() and not d.more_seen;
end
$$;

-- 多說一點：有人想聽（而且已經送到）才能說，說一次
create or replace function public.sw_more(e uuid, txt text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if char_length(btrim(coalesce(txt, ''))) not between 1 and 200 then raise exception 'BAD_LENGTH'; end if;
  update sw_eggs x set more = btrim(txt), more_day = sw_today()
  where x.id = e and x.author = auth.uid() and ap_is_member(x.park_id) and x.more is null
    and exists(select 1 from sw_draws d where d.egg_id = x.id and d.curious and d.day < sw_today());
  if not found then raise exception 'NO_ONE_ASKED'; end if;
end
$$;

-- 收回自己的；樂園主人可以移除自己轉到的不妥的蛋
create or replace function public.sw_remove(e uuid) returns void
language sql security definer set search_path = public as $$
  delete from sw_eggs x where x.id = e and ap_is_member(x.park_id)
    and (x.author = auth.uid() or
         (exists(select 1 from parks k where k.id = x.park_id and k.owner = auth.uid())
          and exists(select 1 from sw_draws d where d.egg_id = x.id and d.user_id = auth.uid())))
$$;

-- 慢慢寫的蛋：匿名換走的，放蛋的人隔天才看得到人數，而且只有日期
create or replace function public.fr_landed(p uuid)
returns table (fragment_id uuid, title text, user_id uuid, name text, drawn_at timestamptz)
language sql stable security definer set search_path = public as $$
  select d.fragment_id, f.title,
         case when d.named then d.user_id end,
         case when d.named then pr.name end,
         case when d.named then d.drawn_at else (d.drawn_at at time zone 'Asia/Taipei')::date::timestamp at time zone 'Asia/Taipei' end as at
  from fragment_draws d
  join fragments f on f.id = d.fragment_id
  left join profiles pr on pr.id = d.user_id
  where f.park_id = p and f.author = auth.uid()
    and (d.named or (d.drawn_at at time zone 'Asia/Taipei')::date < sw_today())
  order by at desc
  limit 500
$$;

create or replace function public.fr_mine(p uuid)
returns table (id uuid, category text, title text, extra text, reason text, tags text[], link text, revealable boolean, created_at timestamptz, draws int, shared boolean)
language sql stable security definer set search_path = public as $$
  select f.id, f.category, f.title, f.extra, f.reason, f.tags, f.link, f.revealable, f.created_at,
    (select count(*)::int from fragment_draws d where d.fragment_id = f.id
       and (d.named or (d.drawn_at at time zone 'Asia/Taipei')::date < sw_today())), f.shared
  from fragments f where f.park_id = p and f.author = auth.uid() order by f.created_at desc
$$;

revoke all on function public.sw_today(), public.sw_pool(uuid), public.sw_old(uuid), public.sw_state(uuid), public.sw_put(uuid, int, text),
  public.sw_draw(uuid), public.sw_react(uuid, boolean, boolean), public.sw_mine(uuid), public.sw_got(uuid), public.sw_seen(uuid),
  public.sw_more(uuid, text), public.sw_remove(uuid) from public, anon, authenticated;
grant execute on function public.sw_state(uuid), public.sw_put(uuid, int, text), public.sw_draw(uuid), public.sw_react(uuid, boolean, boolean),
  public.sw_mine(uuid), public.sw_got(uuid), public.sw_seen(uuid), public.sw_more(uuid, text), public.sw_remove(uuid) to authenticated;

notify pgrst, 'reload schema';
