-- 人生轉蛋機：私人／分享
-- 每顆扭蛋可以「只放進我的收藏」（私人）或「分享到轉蛋機」（朋友轉得到）。之後隨時可以切換。
-- 拿掉「今日一題」：過去的今日一題答案改成私人扭蛋，只留在作者自己的收藏裡（作者之後可以自己分享）。
-- 地圖成長：分享的扭蛋長樹，私人扭蛋開花（不會透露內容）。
-- 可重複執行。

alter table public.fragments add column if not exists shared boolean not null default true;

-- 只在第一次執行時把今日一題答案轉成私人（之後作者自己分享出去的不會被改回來）
create table if not exists public._ap_migrations (k text primary key, at timestamptz not null default now());
do $$ begin
  if not exists (select 1 from public._ap_migrations where k = 'gacha_private_qday') then
    update public.fragments set shared = false where qday is not null;
    insert into public._ap_migrations(k) values ('gacha_private_qday');
  end if;
end $$;
alter table public._ap_migrations enable row level security;

-- 不再接受新的今日一題答案
drop policy if exists fr_insert on public.fragments;
create policy fr_insert on public.fragments for insert with check (
  author = auth.uid() and ap_is_member(park_id) and (official = false or ap_is_admin()) and qday is null);

-- 多轉一次的額度：只算當天「分享到轉蛋機」的蛋
create or replace function public.fr_allowance(p uuid) returns int
language sql stable security definer set search_path = public as $$
  select greatest(0,
    1 + least(2, (select count(*) from fragments where park_id = p and author = auth.uid() and shared
                  and (created_at at time zone 'Asia/Taipei')::date = fr_today()))::int
    - (select count(*) from fragment_draws d join fragments f on f.id = d.fragment_id
       where f.park_id = p and d.user_id = auth.uid() and (d.drawn_at at time zone 'Asia/Taipei')::date = fr_today())::int)
$$;

create or replace function public.fr_status(p uuid)
returns table (draws_left int, unseen int, mine int)
language sql stable security definer set search_path = public as $$
  select case when ap_is_member(p) then fr_allowance(p) else 0 end,
    (select count(*)::int from fragments f where f.park_id = p and ap_is_member(p) and f.author <> auth.uid() and f.shared
       and (not f.official or fr_official_on(p))
       and not exists(select 1 from fragment_draws d where d.fragment_id = f.id and d.user_id = auth.uid())),
    (select count(*)::int from fragments where park_id = p and author = auth.uid())
$$;

create or replace function public.fr_draw(p uuid)
returns table (id uuid, category text, title text, extra text, reason text, tags text[], link text, revealable boolean,
  drawn_at timestamptz, collected boolean, want boolean, quick text, echoed boolean,
  reveal_status text, guess_name text, author_name text, guessed_right boolean)
language plpgsql volatile security definer set search_path = public as $$
declare fid uuid;
begin
  if not ap_is_member(p) then raise exception 'NOT_MEMBER'; end if;
  if fr_allowance(p) <= 0 then raise exception 'DAILY_LIMIT'; end if;
  select f.id into fid from fragments f
  where f.park_id = p and f.author <> auth.uid() and f.shared
    and (not f.official or fr_official_on(p))
    and not exists(select 1 from fragment_draws d where d.fragment_id = f.id and d.user_id = auth.uid())
  order by (select count(*) from fragment_draws d2 join fragments f2 on f2.id = d2.fragment_id
            where d2.user_id = auth.uid() and f2.author = f.author), random()
  limit 1;
  if fid is null then return; end if;
  insert into fragment_draws(fragment_id, user_id) values (fid, auth.uid());
  return query select * from fr_draws(p, fid);
end
$$;

-- 我放的蛋：多回傳 shared
drop function if exists public.fr_mine(uuid);
create or replace function public.fr_mine(p uuid)
returns table (id uuid, category text, title text, extra text, reason text, tags text[], link text, revealable boolean, created_at timestamptz, draws int, shared boolean)
language sql stable security definer set search_path = public as $$
  select f.id, f.category, f.title, f.extra, f.reason, f.tags, f.link, f.revealable, f.created_at,
    (select count(*)::int from fragment_draws d where d.fragment_id = f.id), f.shared
  from fragments f where f.park_id = p and f.author = auth.uid() order by f.created_at desc
$$;
grant execute on function public.fr_mine(uuid) to authenticated;

-- 地圖成長：分享的長樹、私人的開花
create or replace function public.park_growth(p uuid)
returns table (kind text, user_id uuid, name text, at timestamptz, first boolean)
language sql stable security definer set search_path = public as $$
  with src as (
    select case when f.shared then 'tree' else 'flower' end as kind, f.author as uid, f.created_at as at from fragments f where f.park_id = p
    union all select 'cloud', d.author, d.created_at from daydreams d where d.park_id = p
    union all select 'lamp', t.from_user, t.created_at from takeouts t where t.park_id = p
    union all select 'lantern', g.from_user, g.created_at from night_gifts g where g.park_id = p
    union all select 'balloon', pl.user_id, pl.updated_at from dd_plans pl where pl.park_id = p and pl.status = 'done'
  ), ranked as (
    select s.*, row_number() over (partition by s.uid, (s.at at time zone 'Asia/Taipei')::date order by s.at) as dn,
      row_number() over (partition by s.uid, s.kind order by s.at) as kn
    from src s
  )
  select r.kind, r.uid, pr.name, r.at, r.kn = 1
  from ranked r join profiles pr on pr.id = r.uid
  where ap_is_member(p) and (r.dn <= 3 or r.kn = 1)
  order by r.at
$$;
