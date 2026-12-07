-- 宇宙最後一家宵夜店：替朋友預留一份宵夜（沒有有效期限，不需要回覆）
create table if not exists public.night_gifts (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  from_user uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  to_user uuid not null references public.profiles(id) on delete cascade,
  snack text not null check (snack in ('milk','marsh','cocoa','toast')),
  note text check (note is null or char_length(note) <= 200),
  opened boolean not null default false,
  created_at timestamptz not null default now(),
  opened_at timestamptz
);
alter table public.night_gifts enable row level security;
drop policy if exists ng_select on public.night_gifts;
drop policy if exists ng_insert on public.night_gifts;
create policy ng_select on public.night_gifts for select using (from_user = auth.uid() or to_user = auth.uid());
create policy ng_insert on public.night_gifts for insert with check (
  from_user = auth.uid() and to_user <> auth.uid() and opened = false and opened_at is null
  and ap_is_member(park_id)
  and exists (select 1 from members m where m.park_id = night_gifts.park_id and m.user_id = night_gifts.to_user));

-- 收到的人打開它（只能改成已打開）
create or replace function public.night_gift_open(gid uuid) returns void
language sql security definer set search_path = public as $$
  update night_gifts set opened = true, opened_at = coalesce(opened_at, now())
  where id = gid and to_user = auth.uid()
$$;
grant execute on function public.night_gift_open(uuid) to authenticated;
