-- 推播通知：記住每位居民允許通知的裝置
-- 可重複執行。
create table if not exists public.push_subs (
  endpoint text primary key,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  p256dh text not null,
  auth text not null,
  ua text,
  created_at timestamptz not null default now()
);
alter table public.push_subs enable row level security;
drop policy if exists ps_own on public.push_subs;
create policy ps_own on public.push_subs for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, update, delete on public.push_subs to authenticated;
-- 每份宵夜只推播一次
alter table public.night_gifts add column if not exists pushed_at timestamptz;
