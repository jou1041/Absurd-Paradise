-- 射居民、疊居民
-- 射居民：每座樂園記住每位居民現在躺在幾公尺外、是誰射的。只留最後一次。被射的人下次打開地圖會看到一次。
-- 疊居民：每座樂園一座共用的塔。每放好一個存一次；倒了就由弄倒的人當下一座塔的地基。
-- 不記錄個人最高分，沒有排行榜。只新增資料表與函式，不動既有資料。可重複執行。

create table if not exists public.play_shots (
  park_id uuid not null references public.parks(id) on delete cascade,
  target uuid not null references public.profiles(id) on delete cascade,
  by_user uuid not null references public.profiles(id) on delete cascade,
  m int not null check (m between 0 and 99999),
  seen boolean not null default false,
  at timestamptz not null default now(),
  primary key (park_id, target)
);
create table if not exists public.play_towers (
  park_id uuid primary key references public.parks(id) on delete cascade,
  v int not null default 0,
  items jsonb not null default '[]'::jsonb,
  fell_by uuid references public.profiles(id) on delete set null,
  fell_n int,
  at timestamptz not null default now()
);
-- 不開放直接讀寫，一律透過下面的函式
alter table public.play_shots enable row level security;
alter table public.play_towers enable row level security;
revoke all on public.play_shots, public.play_towers from anon, authenticated;

create or replace function public.play_field(p uuid)
returns table (target uuid, m int)
language sql stable security definer set search_path = public as $$
  select s.target, s.m from play_shots s join members k on k.park_id = s.park_id and k.user_id = s.target
  where s.park_id = p and ap_is_member(p)
$$;

create or replace function public.play_shoot(p uuid, t uuid, m int) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not coalesce(ap_is_member(p), false) or not exists(select 1 from members k where k.park_id = p and k.user_id = t) then
    raise exception '這位居民不在這座樂園。';
  end if;
  insert into play_shots as s (park_id, target, by_user, m, seen, at)
  values (p, t, auth.uid(), least(greatest(play_shoot.m, 0), 99999), t = auth.uid(), now())
  on conflict (park_id, target) do update set by_user = excluded.by_user, m = excluded.m, seen = excluded.seen, at = excluded.at;
end
$$;

-- 有沒有人射我（還沒看過的那一次）
create or replace function public.play_news(p uuid)
returns table (by_user uuid, name text, m int)
language sql stable security definer set search_path = public as $$
  select s.by_user, f.name, s.m
  from play_shots s join members k on k.park_id = s.park_id and k.user_id = s.by_user join profiles f on f.id = s.by_user
  where s.park_id = p and s.target = auth.uid() and not s.seen and s.by_user <> auth.uid() and ap_is_member(p)
$$;

create or replace function public.play_ack(p uuid) returns void
language sql security definer set search_path = public as $$
  update play_shots set seen = true where park_id = p and target = auth.uid()
$$;

create or replace function public.play_tower_get(p uuid)
returns table (v int, items jsonb, fell_by uuid, fell_n int)
language sql stable security definer set search_path = public as $$
  select t.v, t.items, t.fell_by, t.fell_n from play_towers t where t.park_id = p and ap_is_member(p)
$$;

-- 存塔。ver 是我看到的版本，別人先存了就回傳 null，不會蓋掉別人的
create or replace function public.play_tower_put(p uuid, ver int, its jsonb, fell boolean) returns int
language plpgsql security definer set search_path = public as $$
declare r play_towers; n int;
begin
  if not coalesce(ap_is_member(p), false) then raise exception '你不是這座樂園的居民。'; end if;
  if its is null or jsonb_typeof(its) <> 'array' or octet_length(its::text) > 30000 then raise exception '這座塔怪怪的，沒有存。'; end if;
  insert into play_towers(park_id) values (p) on conflict (park_id) do nothing;
  select * into r from play_towers where park_id = p for update;
  if r.v <> ver then return null; end if;
  n := jsonb_array_length(r.items);
  if jsonb_array_length(its) <> (case when fell then 1 else n + 1 end) then raise exception '這座塔怪怪的，沒有存。'; end if;
  update play_towers set v = r.v + 1, items = its, at = now(),
    fell_by = case when fell then auth.uid() else r.fell_by end,
    fell_n = case when fell then n else r.fell_n end
  where park_id = p;
  return r.v + 1;
end
$$;

revoke all on function public.play_field(uuid), public.play_shoot(uuid, uuid, int), public.play_news(uuid), public.play_ack(uuid),
  public.play_tower_get(uuid), public.play_tower_put(uuid, int, jsonb, boolean) from public, anon;
grant execute on function public.play_field(uuid), public.play_shoot(uuid, uuid, int), public.play_news(uuid), public.play_ack(uuid),
  public.play_tower_get(uuid), public.play_tower_put(uuid, int, jsonb, boolean) to authenticated;
