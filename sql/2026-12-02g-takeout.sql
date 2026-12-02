-- 荒謬樂園 資料庫更新（第七批）：早餐店・外帶早餐「你可能沒發現」
-- 只有寄件人和收件人看得到；收件人只能把它標記為「收下了」。
-- 需先執行過前六批更新。可重複執行，不會刪除既有資料。

create table if not exists public.takeouts (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  from_user uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  to_user uuid not null references public.profiles(id) on delete cascade,
  card text not null check (card ~ '^[a-z]{1,10}$'),
  custom text check (custom is null or char_length(custom) between 1 and 80),
  story text check (story is null or char_length(story) between 1 and 200),
  received boolean not null default false,
  created_at timestamptz not null default now(),
  check (from_user <> to_user),
  check ((card = 'custom') = (custom is not null))
);
alter table public.takeouts enable row level security;
drop policy if exists tk_select on public.takeouts;
drop policy if exists tk_insert on public.takeouts;
drop policy if exists tk_update on public.takeouts;
drop policy if exists tk_delete on public.takeouts;
create policy tk_select on public.takeouts for select using (ap_is_member(park_id) and auth.uid() in (from_user, to_user));
create policy tk_insert on public.takeouts for insert with check (
  from_user = auth.uid() and ap_is_member(park_id) and received = false
  and exists(select 1 from members m where m.park_id = takeouts.park_id and m.user_id = to_user));
create policy tk_update on public.takeouts for update using (to_user = auth.uid()) with check (to_user = auth.uid());
create policy tk_delete on public.takeouts for delete using (auth.uid() in (from_user, to_user));
revoke update on public.takeouts from authenticated;
grant update (received) on public.takeouts to authenticated;
