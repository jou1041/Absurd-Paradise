-- 荒謬樂園 資料庫更新（第十批）：活著的地圖・朋友最近去過哪裡
-- 需先執行過前九批更新。可重複執行，不會刪除既有資料。
create table if not exists public.visits (
  park_id uuid not null references public.parks(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  fac text not null check (fac ~ '^[a-z]{1,12}$'),
  at timestamptz not null default now(),
  primary key (park_id, user_id)
);
alter table public.visits enable row level security;
drop policy if exists vi_select on public.visits;
drop policy if exists vi_insert on public.visits;
drop policy if exists vi_update on public.visits;
create policy vi_select on public.visits for select using (ap_is_member(park_id));
create policy vi_insert on public.visits for insert with check (user_id = auth.uid() and ap_is_member(park_id));
create policy vi_update on public.visits for update using (user_id = auth.uid()) with check (user_id = auth.uid() and ap_is_member(park_id));
