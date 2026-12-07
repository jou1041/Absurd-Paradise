-- 白日夢販賣機：收藏和「算我一份」分開
-- 收藏 = 記得這個夢；算我一份 = 寫下實踐計畫，可以匿名邀請做這個夢的人一起

-- 收藏也可以收朋友投稿的夢（d:<id>）
do $$ declare c record; begin
  for c in select conname from pg_constraint where conrelid = 'public.dd_collect'::regclass and contype = 'c' loop
    execute format('alter table public.dd_collect drop constraint %I', c.conname);
  end loop;
end $$;
alter table public.dd_collect add constraint dd_collect_box_check check (box ~ '^(n[0-9]{1,3}|d:[0-9a-f-]{36})$');

-- 夢想實踐計畫（只有自己看得到）
create table if not exists public.dd_plans (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  park_id uuid references public.parks(id) on delete set null,
  box text check (box is null or box ~ '^n[0-9]{1,3}$'),
  daydream_id uuid references public.daydreams(id) on delete set null,
  title text not null check (char_length(btrim(title)) between 1 and 300),
  step text check (step is null or char_length(step) <= 200),
  when_ text not null default 'someday' check (when_ in ('week','month','year','someday')),
  with_ text not null default 'self' check (with_ in ('self','friend','author')),
  friend uuid references public.profiles(id) on delete set null,
  role text check (role is null or char_length(role) <= 30),
  status text not null default 'doing' check (status in ('doing','done','dropped')),
  note text check (note is null or char_length(note) <= 300),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
alter table public.dd_plans enable row level security;
drop policy if exists dp_own on public.dd_plans;
create policy dp_own on public.dd_plans for all using (user_id = auth.uid()) with check (user_id = auth.uid());

-- 匿名邀請做這個夢的人
create table if not exists public.dd_invites (
  plan_id uuid primary key references public.dd_plans(id) on delete cascade,
  daydream_id uuid not null references public.daydreams(id) on delete cascade,
  from_user uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending','yes','self')),
  reply text check (reply is null or char_length(btrim(reply)) between 1 and 200),
  created_at timestamptz not null default now(),
  answered_at timestamptz
);
alter table public.dd_invites enable row level security;
drop policy if exists di_select on public.dd_invites;
drop policy if exists di_insert on public.dd_invites;
drop policy if exists di_delete on public.dd_invites;
create policy di_select on public.dd_invites for select using (from_user = auth.uid());
create policy di_insert on public.dd_invites for insert with check (
  from_user = auth.uid() and status = 'pending' and reply is null and answered_at is null
  and exists (select 1 from dd_plans p where p.id = plan_id and p.user_id = auth.uid())
  and ap_is_member(dd_park(daydream_id)) and not dd_is_mine(daydream_id)
  and exists (select 1 from dd_seen x where x.daydream_id = dd_invites.daydream_id and x.user_id = auth.uid()));
create policy di_delete on public.dd_invites for delete using (from_user = auth.uid() and status = 'pending');

-- 做夢的人看到：有人想一起實現（答應之前看不到是誰）
create or replace function public.dd_inv_inbox(p uuid)
returns table (plan_id uuid, body text, step text, when_ text, status text, reply text, name text, avatar jsonb, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select i.plan_id, d.body, pl.step, pl.when_, i.status, i.reply,
    case when i.status = 'yes' then pr.name end, case when i.status = 'yes' then pr.avatar end, i.created_at
  from dd_invites i join daydreams d on d.id = i.daydream_id join dd_plans pl on pl.id = i.plan_id join profiles pr on pr.id = i.from_user
  where d.park_id = p and d.author = auth.uid()
  order by i.created_at desc
$$;

create or replace function public.dd_inv_answer(pid uuid, ok boolean, msg text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists (select 1 from dd_invites i join daydreams d on d.id = i.daydream_id where i.plan_id = pid and d.author = auth.uid()) then
    raise exception 'not your daydream';
  end if;
  update dd_invites set status = case when ok then 'yes' else 'self' end,
    reply = case when ok then nullif(btrim(left(msg, 200)), '') end, answered_at = now()
  where plan_id = pid and status = 'pending';
end $$;

-- 寄出邀請的人看到：答應之後才知道做夢的人是誰
create or replace function public.dd_inv_mine(p uuid)
returns table (plan_id uuid, status text, reply text, name text, avatar jsonb)
language sql stable security definer set search_path = public as $$
  select i.plan_id, i.status, i.reply,
    case when i.status = 'yes' then pr.name end, case when i.status = 'yes' then pr.avatar end
  from dd_invites i join daydreams d on d.id = i.daydream_id join profiles pr on pr.id = d.author
  where d.park_id = p and i.from_user = auth.uid()
$$;
grant execute on function public.dd_inv_inbox(uuid), public.dd_inv_answer(uuid, boolean, text), public.dd_inv_mine(uuid) to authenticated;
