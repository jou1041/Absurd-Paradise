-- 小昀的信箱：每日的信、信的回應、意見回饋箱
-- 跑完之後，再執行最下面的「設定管理者」那一行（換成小昀的帳號）

create table if not exists public.ap_admins (
  user_id uuid primary key references public.profiles(id) on delete cascade
);
alter table public.ap_admins enable row level security;

create or replace function public.ap_is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.ap_admins where user_id = auth.uid())
$$;
grant execute on function public.ap_is_admin() to authenticated;

-- 每日的信（所有樂園共用）
create table if not exists public.letters (
  id bigserial primary key,
  day date not null default (now() at time zone 'Asia/Taipei')::date,
  title text not null check (char_length(btrim(title)) between 1 and 60),
  body text not null check (char_length(btrim(body)) between 1 and 6000),
  try_fac text,
  try_label text,
  question text,
  opts text[] not null default array['我想試試看','還是不太懂','我有想法要告訴你'],
  created_at timestamptz not null default now()
);
alter table public.letters enable row level security;
drop policy if exists letters_read on public.letters;
create policy letters_read on public.letters for select to authenticated using (true);
drop policy if exists letters_admin on public.letters;
create policy letters_admin on public.letters for all to authenticated using (public.ap_is_admin()) with check (public.ap_is_admin());

-- 大家對信的回應
create table if not exists public.letter_reacts (
  letter_id bigint not null references public.letters(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  pick text check (pick is null or char_length(pick) <= 30),
  note text check (note is null or char_length(btrim(note)) between 1 and 300),
  at timestamptz not null default now(),
  primary key (letter_id, user_id)
);
alter table public.letter_reacts enable row level security;
drop policy if exists lr_own on public.letter_reacts;
create policy lr_own on public.letter_reacts for all to authenticated using (user_id = auth.uid()) with check (user_id = auth.uid());

-- 意見回饋箱
create table if not exists public.feedback (
  id bigserial primary key,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  park_id uuid references public.parks(id) on delete set null,
  fac text check (fac is null or char_length(fac) <= 30),
  kind text not null check (kind in ('stuck','confused','boring','idea','love')),
  body text check (body is null or char_length(btrim(body)) between 1 and 1000),
  device text check (device is null or char_length(device) <= 60),
  build text check (build is null or char_length(build) <= 30),
  status text not null default 'sent' check (status in ('sent','seen','replied','fixed')),
  reply text check (reply is null or char_length(btrim(reply)) between 1 and 2000),
  replied_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.feedback enable row level security;
drop policy if exists fb_insert on public.feedback;
create policy fb_insert on public.feedback for insert to authenticated with check (user_id = auth.uid() and status = 'sent' and reply is null and replied_at is null);
drop policy if exists fb_read_own on public.feedback;
create policy fb_read_own on public.feedback for select to authenticated using (user_id = auth.uid());

-- 管理頁：看得到內容，看不到是誰寫的
create or replace function public.fb_admin_list()
returns table (id bigint, park_name text, fac text, kind text, body text, device text, build text, status text, reply text, replied_at timestamptz, created_at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.ap_is_admin() then raise exception 'not admin'; end if;
  return query select f.id, p.name, f.fac, f.kind, f.body, f.device, f.build, f.status, f.reply, f.replied_at, f.created_at
    from public.feedback f left join public.parks p on p.id = f.park_id order by f.created_at desc limit 300;
end $$;
grant execute on function public.fb_admin_list() to authenticated;

create or replace function public.fb_admin_set(fid bigint, st text, rep text default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not public.ap_is_admin() then raise exception 'not admin'; end if;
  if st not in ('seen','replied','fixed') then raise exception 'bad status'; end if;
  update public.feedback set status = st,
    reply = coalesce(nullif(btrim(rep), ''), reply),
    replied_at = case when nullif(btrim(rep), '') is not null then now() else replied_at end
  where id = fid;
end $$;
grant execute on function public.fb_admin_set(bigint, text, text) to authenticated;

create or replace function public.letter_admin_reacts()
returns table (letter_id bigint, pick text, note text, at timestamptz)
language plpgsql stable security definer set search_path = public as $$
begin
  if not public.ap_is_admin() then raise exception 'not admin'; end if;
  return query select r.letter_id, r.pick, r.note, r.at from public.letter_reacts r order by r.at desc limit 1000;
end $$;
grant execute on function public.letter_admin_reacts() to authenticated;
