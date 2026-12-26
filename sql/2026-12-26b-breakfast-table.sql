-- 早餐店長桌：吃完同一份早餐，在碗旁邊留一張紙條；別人可以放一顆方糖（我懂），或回一句。
-- 匿名由資料庫把關：
--   1. 兩張表前端都讀不到，只能透過下面的函式，而函式從不回傳作者、名字或時間。
--   2. 回話只有寫紙條的人看得到。
--   3. sent 只看有沒有過午夜，不看對方讀了沒：讀了沒會洩漏寫的人什麼時候來過。
--   4. 方糖和回話隔天（台北時間）才送到，避免拿「剛剛誰在店裡」來猜人。
-- 只新增資料表與函式，不動舊的早餐桌邊留言。可重複執行。

create table if not exists public.bs_slips (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  author uuid not null references public.profiles(id) on delete cascade,
  bf smallint not null check (bf between 0 and 999),
  day date not null default (now() at time zone 'Asia/Taipei')::date,
  body text not null check (char_length(btrim(body)) between 1 and 80),
  created_at timestamptz not null default now(),
  unique (park_id, author, day)
);
create index if not exists bs_slips_table_idx on public.bs_slips(park_id, bf, day desc);

create table if not exists public.bs_echoes (
  slip_id uuid not null references public.bs_slips(id) on delete cascade,
  author uuid not null references public.profiles(id) on delete cascade,
  sugar boolean not null default false,
  body text check (char_length(btrim(body)) between 1 and 80),
  day date not null default (now() at time zone 'Asia/Taipei')::date,
  seen boolean not null default false,
  primary key (slip_id, author)
);

alter table public.bs_slips enable row level security;
alter table public.bs_echoes enable row level security;
revoke all on public.bs_slips, public.bs_echoes from public, anon, authenticated;

create or replace function public.bs_today() returns date
language sql stable as $$ select (now() at time zone 'Asia/Taipei')::date $$;

-- 桌上的紙條：同一份早餐的，今天的在前面，其餘順序打散（每個人看到的順序不同，看不出先後）。
-- 自己的只回傳今天那張。sugar、reply 是「我」放過什麼，不是別人放了多少。
create or replace function public.bs_table(p uuid, b int)
returns table (id uuid, body text, mine boolean, can_remove boolean, sugar boolean, reply text, sent boolean)
language sql stable security definer set search_path = public as $$
  select s.id, s.body, s.author = auth.uid(),
         s.author = auth.uid() or exists(select 1 from parks k where k.id = p and k.owner = auth.uid()),
         coalesce(e.sugar, false), e.body, coalesce(e.day < bs_today(), false)
  from bs_slips s
  left join bs_echoes e on e.slip_id = s.id and e.author = auth.uid()
  where s.park_id = p and s.bf = b and ap_is_member(p)
    and (s.author <> auth.uid() or s.day = bs_today())
  order by (s.day = bs_today()) desc, md5(s.id::text || auth.uid()::text)
  limit 40
$$;

create or replace function public.bs_post(p uuid, b int, txt text) returns uuid
language plpgsql security definer set search_path = public as $$
declare nid uuid;
begin
  if not coalesce(ap_is_member(p), false) then raise exception 'NOT_MEMBER'; end if;
  if b is null or b not between 0 and 999 then raise exception 'BAD_BF'; end if;
  if char_length(btrim(coalesce(txt, ''))) not between 1 and 80 then raise exception 'BAD_LENGTH'; end if;
  insert into bs_slips(park_id, author, bf, body) values (p, auth.uid(), b, btrim(txt))
  on conflict (park_id, author, day) do nothing returning id into nid;
  if nid is null then raise exception 'ONE_A_DAY'; end if;
  return nid;
end
$$;

-- 收回自己的；樂園主人可以移除不妥的。底下的方糖和回話一起消失
create or replace function public.bs_remove(s uuid) returns void
language sql security definer set search_path = public as $$
  delete from bs_slips t where t.id = s and ap_is_member(t.park_id)
    and (t.author = auth.uid() or exists(select 1 from parks k where k.id = t.park_id and k.owner = auth.uid()))
$$;

-- 放方糖（txt 留空）或回一句。每張紙條一個人最多一顆糖、一句話，當天可以補或收回，過了午夜就送出去了
create or replace function public.bs_echo(s uuid, txt text default null) returns void
language plpgsql security definer set search_path = public as $$
declare t text := nullif(btrim(coalesce(txt, '')), '');
begin
  if not exists(select 1 from bs_slips x where x.id = s and x.author <> auth.uid() and ap_is_member(x.park_id)) then raise exception 'NO_SLIP'; end if;
  if char_length(t) > 80 then raise exception 'BAD_LENGTH'; end if;
  insert into bs_echoes as e (slip_id, author, sugar, body) values (s, auth.uid(), t is null, t)
  on conflict (slip_id, author) do update
    set sugar = e.sugar or excluded.sugar, body = coalesce(e.body, excluded.body)
    where e.day = bs_today();
  if not found then raise exception 'SENT'; end if;
end
$$;

-- 當天可以把方糖和回話一起收回
create or replace function public.bs_echo_undo(s uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from bs_echoes e where e.slip_id = s and e.author = auth.uid() and e.day = bs_today();
  if not found then raise exception 'SENT'; end if;
end
$$;

-- 我寫過的紙條收到了什麼。只算到昨天；不說是誰、不說時間。fresh＝還沒看過
create or replace function public.bs_mail(p uuid)
returns table (id uuid, body text, sugars int, replies text[], fresh boolean)
language sql stable security definer set search_path = public as $$
  select s.id, s.body, count(*) filter (where e.sugar)::int,
         coalesce(array_agg(e.body order by md5(e.author::text || s.id::text)) filter (where e.body is not null), '{}'),
         bool_or(not e.seen)
  from bs_slips s join bs_echoes e on e.slip_id = s.id and e.day < bs_today()
  where s.park_id = p and s.author = auth.uid() and ap_is_member(p)
  group by s.id, s.body, s.day
  order by s.day desc
  limit 60
$$;

create or replace function public.bs_take(s uuid) returns void
language sql security definer set search_path = public as $$
  update bs_echoes e set seen = true
  where e.slip_id = s and e.day < bs_today()
    and exists(select 1 from bs_slips t where t.id = s and t.author = auth.uid())
$$;

revoke all on function public.bs_today(), public.bs_table(uuid, int), public.bs_post(uuid, int, text), public.bs_remove(uuid),
  public.bs_echo(uuid, text), public.bs_echo_undo(uuid), public.bs_mail(uuid), public.bs_take(uuid) from public, anon;
grant execute on function public.bs_table(uuid, int), public.bs_post(uuid, int, text), public.bs_remove(uuid),
  public.bs_echo(uuid, text), public.bs_echo_undo(uuid), public.bs_mail(uuid), public.bs_take(uuid) to authenticated;

notify pgrst, 'reload schema';
