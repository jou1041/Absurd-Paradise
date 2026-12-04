-- 荒謬樂園 資料庫更新（第十二批）：荒謬賽車場・每條賽道的最佳紀錄（幽靈）
-- 需先執行過前十一批更新。可重複執行，不會刪除既有資料。
create table if not exists public.race_runs (
  park_id uuid not null references public.parks(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  track text not null check (track ~ '^[a-z]{1,12}$'),
  vehicle text not null check (vehicle ~ '^[a-z]{1,12}$'),
  ms int not null check (ms between 5000 and 600000),
  path jsonb not null default '[]'::jsonb check (pg_column_size(path) < 80000),
  created_at timestamptz not null default now(),
  primary key (park_id, user_id, track)
);
alter table public.race_runs enable row level security;
drop policy if exists rr_select on public.race_runs;
drop policy if exists rr_insert on public.race_runs;
drop policy if exists rr_update on public.race_runs;
create policy rr_select on public.race_runs for select using (ap_is_member(park_id));
create policy rr_insert on public.race_runs for insert with check (user_id = auth.uid() and ap_is_member(park_id));
create policy rr_update on public.race_runs for update using (user_id = auth.uid()) with check (user_id = auth.uid() and ap_is_member(park_id));
