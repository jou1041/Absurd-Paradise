-- 荒謬樂園 資料庫更新（第四批）：人生轉蛋機 Fragments of Life
-- 匿名由資料庫把關：推薦者是誰、回應者是誰，都不會經由前端可讀的資料外流。
-- 需先執行過前三批更新。可重複執行，不會刪除既有資料。

create or replace function public.fr_today() returns date
language sql stable as $$ select (now() at time zone 'Asia/Taipei')::date $$;

-- ========== 人生片段（投稿） ==========
create table if not exists public.fragments (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  author uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  category text not null check (category in ('music','film','read','food','habit','place','thing','exp','etc')),
  title text not null check (char_length(title) between 1 and 100),
  extra text check (extra is null or char_length(extra) <= 100),
  reason text not null check (char_length(reason) between 1 and 500),
  tags text[] not null default '{}' check (cardinality(tags) <= 8 and tags <@ array['平靜','快樂','自由','被理解','懷念','震撼','莫名其妙','重新思考人生']),
  link text check (link is null or (char_length(link) <= 300 and link ~* '^https?://')),
  revealable boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.fragments enable row level security;
drop policy if exists fr_select on public.fragments;
drop policy if exists fr_insert on public.fragments;
drop policy if exists fr_delete on public.fragments;
create policy fr_select on public.fragments for select using (author = auth.uid());
create policy fr_insert on public.fragments for insert with check (author = auth.uid() and ap_is_member(park_id));
create policy fr_delete on public.fragments for delete using (author = auth.uid());

-- ========== 抽取紀錄（只能透過 fr_draw 產生） ==========
create table if not exists public.fragment_draws (
  fragment_id uuid not null references public.fragments(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  drawn_at timestamptz not null default now(),
  collected boolean not null default false,
  want boolean not null default false,
  primary key (fragment_id, user_id)
);
alter table public.fragment_draws enable row level security;
drop policy if exists fd_select on public.fragment_draws;
drop policy if exists fd_update on public.fragment_draws;
create policy fd_select on public.fragment_draws for select using (user_id = auth.uid());
create policy fd_update on public.fragment_draws for update using (user_id = auth.uid()) with check (user_id = auth.uid());

-- ========== 匿名回應與人生回音 ==========
create table if not exists public.fragment_replies (
  id uuid primary key default gen_random_uuid(),
  fragment_id uuid not null references public.fragments(id) on delete cascade,
  from_user uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  kind text not null check (kind in ('quick','echo')),
  quick text check (quick is null or quick in ('taste','same','curious','weird')),
  feeling text check (feeling is null or feeling in ('love','understand','fun','changed','different','again')),
  message text check (message is null or char_length(message) <= 300),
  created_at timestamptz not null default now(),
  unique (fragment_id, from_user, kind)
);
alter table public.fragment_replies enable row level security;
drop policy if exists frp_select on public.fragment_replies;
drop policy if exists frp_insert on public.fragment_replies;
create policy frp_select on public.fragment_replies for select using (from_user = auth.uid());
create policy frp_insert on public.fragment_replies for insert with check (
  from_user = auth.uid()
  and exists(select 1 from fragment_draws d where d.fragment_id = fragment_replies.fragment_id and d.user_id = auth.uid())
  and ((kind = 'quick' and quick is not null) or (kind = 'echo' and feeling is not null)));

-- ========== 品味偵探：猜測＋揭曉邀請（推薦者同意才揭曉） ==========
create or replace function public.fr_revealable(target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select revealable from fragments where id = target), false)
$$;
create or replace function public.fr_park(target uuid) returns uuid
language sql stable security definer set search_path = public as $$
  select park_id from fragments where id = target
$$;
create table if not exists public.fragment_reveals (
  fragment_id uuid not null references public.fragments(id) on delete cascade,
  requester uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  guess uuid references public.profiles(id) on delete set null,
  status text not null default 'pending' check (status in ('pending','accepted','declined')),
  created_at timestamptz not null default now(),
  answered_at timestamptz,
  primary key (fragment_id, requester)
);
alter table public.fragment_reveals enable row level security;
drop policy if exists frv_select on public.fragment_reveals;
drop policy if exists frv_insert on public.fragment_reveals;
create policy frv_select on public.fragment_reveals for select using (requester = auth.uid());
-- 每顆扭蛋只能猜一次，不能反覆猜來排除答案
create policy frv_insert on public.fragment_reveals for insert with check (
  requester = auth.uid() and status = 'pending' and answered_at is null
  and fr_revealable(fragment_id)
  and exists(select 1 from fragment_draws d where d.fragment_id = fragment_reveals.fragment_id and d.user_id = auth.uid())
  and (guess is null or exists(select 1 from members m where m.park_id = fr_park(fragment_reveals.fragment_id) and m.user_id = guess)));

-- ========== 每日額度：每天 1 顆，當天每投稿 1 顆多 1 次，最多多 2 次 ==========
create or replace function public.fr_allowance(p uuid) returns int
language sql stable security definer set search_path = public as $$
  select greatest(0,
    1 + least(2, (select count(*) from fragments where park_id = p and author = auth.uid()
                  and (created_at at time zone 'Asia/Taipei')::date = fr_today()))::int
    - (select count(*) from fragment_draws d join fragments f on f.id = d.fragment_id
       where f.park_id = p and d.user_id = auth.uid() and (d.drawn_at at time zone 'Asia/Taipei')::date = fr_today())::int)
$$;
create or replace function public.fr_status(p uuid)
returns table (draws_left int, unseen int, mine int)
language sql stable security definer set search_path = public as $$
  select case when ap_is_member(p) then fr_allowance(p) else 0 end,
    (select count(*)::int from fragments f where f.park_id = p and ap_is_member(p) and f.author <> auth.uid()
       and not exists(select 1 from fragment_draws d where d.fragment_id = f.id and d.user_id = auth.uid())),
    (select count(*)::int from fragments where park_id = p and author = auth.uid())
$$;

-- 我抽過的扭蛋（不含推薦者，除非推薦者同意揭曉給我）
create or replace function public.fr_draws(p uuid, only_id uuid default null)
returns table (id uuid, category text, title text, extra text, reason text, tags text[], link text, revealable boolean,
  drawn_at timestamptz, collected boolean, want boolean, quick text, echoed boolean,
  reveal_status text, guess_name text, author_name text, guessed_right boolean)
language sql stable security definer set search_path = public as $$
  select f.id, f.category, f.title, f.extra, f.reason, f.tags, f.link, f.revealable,
    d.drawn_at, d.collected, d.want,
    (select r.quick from fragment_replies r where r.fragment_id = f.id and r.from_user = auth.uid() and r.kind = 'quick'),
    exists(select 1 from fragment_replies r where r.fragment_id = f.id and r.from_user = auth.uid() and r.kind = 'echo'),
    v.status,
    (select name from profiles where id = v.guess),
    case when v.status = 'accepted' then (select name from profiles where id = f.author) end,
    case when v.status = 'accepted' then v.guess = f.author end
  from fragment_draws d join fragments f on f.id = d.fragment_id
  left join fragment_reveals v on v.fragment_id = f.id and v.requester = auth.uid()
  where d.user_id = auth.uid() and f.park_id = p and ap_is_member(p) and (only_id is null or f.id = only_id)
  order by d.drawn_at desc
$$;

-- 轉一顆：優先沒看過的、平均分配不同推薦者的曝光；不會抽到自己的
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
  where f.park_id = p and f.author <> auth.uid()
    and not exists(select 1 from fragment_draws d where d.fragment_id = f.id and d.user_id = auth.uid())
  order by (select count(*) from fragment_draws d2 join fragments f2 on f2.id = d2.fragment_id
            where d2.user_id = auth.uid() and f2.author = f.author), random()
  limit 1;
  if fid is null then return; end if;
  insert into fragment_draws(fragment_id, user_id) values (fid, auth.uid());
  return query select * from fr_draws(p, fid);
end
$$;

-- 推薦者的收件匣：被抽次數、匿名回應、人生回音、揭曉邀請
create or replace function public.fr_mine(p uuid)
returns table (id uuid, category text, title text, extra text, reason text, tags text[], link text, revealable boolean, created_at timestamptz, draws int)
language sql stable security definer set search_path = public as $$
  select f.id, f.category, f.title, f.extra, f.reason, f.tags, f.link, f.revealable, f.created_at,
    (select count(*)::int from fragment_draws d where d.fragment_id = f.id)
  from fragments f where f.park_id = p and f.author = auth.uid() order by f.created_at desc
$$;
create or replace function public.fr_inbox(p uuid)
returns table (fragment_id uuid, kind text, quick text, feeling text, message text, requester uuid, requester_name text, guess_me boolean, status text, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select r.fragment_id, r.kind, r.quick, r.feeling, r.message, null::uuid, null::text, null::boolean, null::text, r.created_at
  from fragment_replies r join fragments f on f.id = r.fragment_id
  where f.park_id = p and f.author = auth.uid()
  union all
  select v.fragment_id, 'reveal', null, null, null, v.requester, pr.name, v.guess = f.author, v.status, v.created_at
  from fragment_reveals v join fragments f on f.id = v.fragment_id join profiles pr on pr.id = v.requester
  where f.park_id = p and f.author = auth.uid()
  order by created_at desc
$$;
create or replace function public.fr_answer(target uuid, who uuid, accept boolean) returns void
language plpgsql volatile security definer set search_path = public as $$
begin
  if not exists(select 1 from fragments where id = target and author = auth.uid()) then raise exception 'NOT_AUTHOR'; end if;
  update fragment_reveals set status = case when accept then 'accepted' else 'declined' end, answered_at = now()
  where fragment_id = target and requester = who and status = 'pending';
end
$$;

grant execute on function public.fr_today(), public.fr_revealable(uuid), public.fr_park(uuid), public.fr_allowance(uuid), public.fr_status(uuid),
  public.fr_draws(uuid, uuid), public.fr_draw(uuid), public.fr_mine(uuid), public.fr_inbox(uuid), public.fr_answer(uuid, uuid, boolean) to authenticated;
