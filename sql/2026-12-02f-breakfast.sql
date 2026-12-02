-- 荒謬樂園 資料庫更新（第六批）：早餐店・未來拿鐵（取代平行宇宙電台）
-- 拿鐵預設私人；公開後同樂園朋友可以「加一匙糖」或「我也想在那裡」，但不能修改原本的想像。
-- 需先執行過前五批更新。可重複執行，不會刪除既有資料。

create table if not exists public.lattes (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  maker uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  owner uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  imagination text not null check (char_length(imagination) between 1 and 500),
  name text not null check (char_length(name) between 1 and 40),
  flavor text not null check (char_length(flavor) between 1 and 80),
  message text not null check (char_length(message) between 1 and 600),
  cup text not null check (cup ~ '^[a-z]{1,10}$'),
  art text not null check (art ~ '^[a-z]{1,10}$'),
  public boolean not null default false,
  created_at timestamptz not null default now()
);
create or replace function public.latte_owner(target uuid) returns uuid
language sql stable security definer set search_path = public as $$ select owner from lattes where id = target $$;
create or replace function public.latte_visible(target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from lattes where id = target and (owner = auth.uid() or maker = auth.uid() or (public and ap_is_member(park_id))))
$$;
create or replace function public.latte_open(target uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from lattes where id = target and public and ap_is_member(park_id) and owner <> auth.uid())
$$;
alter table public.lattes enable row level security;
drop policy if exists la_select on public.lattes;
drop policy if exists la_insert on public.lattes;
drop policy if exists la_update on public.lattes;
drop policy if exists la_delete on public.lattes;
create policy la_select on public.lattes for select using (owner = auth.uid() or maker = auth.uid() or (public and ap_is_member(park_id)));
create policy la_insert on public.lattes for insert with check (
  maker = auth.uid() and ap_is_member(park_id) and public = false
  and exists(select 1 from members m where m.park_id = lattes.park_id and m.user_id = owner));
-- 只有拿鐵的主人能決定公不公開；內容一旦做好就不能被改
create policy la_update on public.lattes for update using (owner = auth.uid()) with check (owner = auth.uid());
create policy la_delete on public.lattes for delete using (owner = auth.uid());
revoke update on public.lattes from authenticated;
grant update (public) on public.lattes to authenticated;

create table if not exists public.latte_sugars (
  id uuid primary key default gen_random_uuid(),
  latte_id uuid not null references public.lattes(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  text text not null check (char_length(text) between 1 and 120),
  created_at timestamptz not null default now()
);
create table if not exists public.latte_joins (
  latte_id uuid not null references public.lattes(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (latte_id, user_id)
);
alter table public.latte_sugars enable row level security;
alter table public.latte_joins enable row level security;
drop policy if exists ls_select on public.latte_sugars;
drop policy if exists ls_insert on public.latte_sugars;
drop policy if exists ls_delete on public.latte_sugars;
create policy ls_select on public.latte_sugars for select using (latte_visible(latte_id));
create policy ls_insert on public.latte_sugars for insert with check (user_id = auth.uid() and latte_open(latte_id));
-- 加糖的人可以收回；拿鐵主人也可以把不喜歡的糖拿掉
create policy ls_delete on public.latte_sugars for delete using (user_id = auth.uid() or latte_owner(latte_id) = auth.uid());
drop policy if exists lj_select on public.latte_joins;
drop policy if exists lj_insert on public.latte_joins;
drop policy if exists lj_delete on public.latte_joins;
create policy lj_select on public.latte_joins for select using (latte_visible(latte_id));
create policy lj_insert on public.latte_joins for insert with check (user_id = auth.uid() and latte_open(latte_id));
create policy lj_delete on public.latte_joins for delete using (user_id = auth.uid());
grant execute on function public.latte_owner(uuid), public.latte_visible(uuid), public.latte_open(uuid) to authenticated;
