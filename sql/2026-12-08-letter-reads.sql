-- 小昀的信：已讀紀錄跟著帳號走（換裝置、重新登入都不會再跳出讀過的信）
-- 可重複執行。
create table if not exists public.letter_reads (
  letter_id bigint not null references public.letters(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  at timestamptz not null default now(),
  primary key (letter_id, user_id)
);
alter table public.letter_reads enable row level security;
drop policy if exists lrd_own on public.letter_reads;
create policy lrd_own on public.letter_reads for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
grant select, insert, delete on public.letter_reads to authenticated;
