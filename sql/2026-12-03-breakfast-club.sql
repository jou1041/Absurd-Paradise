-- 荒謬樂園 資料庫更新（第八批）：荒謬早餐店・餐巾紙收藏、幫朋友帶一份早餐
-- 需先執行過前七批更新。可重複執行，不會刪除既有資料。

-- 外帶紙袋可以裝「今天的早餐」（card = 'bf'，bf = 第幾份早餐）
alter table public.takeouts add column if not exists bf int;
alter table public.takeouts drop constraint if exists takeouts_bf_check;
alter table public.takeouts add constraint takeouts_bf_check
  check (((card = 'bf') = (bf is not null)) and (bf is null or bf between 0 and 999));

-- 餐巾紙收藏：只有自己看得到
create table if not exists public.napkins (
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  idx int not null check (idx between 0 and 999),
  created_at timestamptz not null default now(),
  primary key (user_id, idx)
);
alter table public.napkins enable row level security;
drop policy if exists nk_all on public.napkins;
create policy nk_all on public.napkins for all using (user_id = auth.uid()) with check (user_id = auth.uid());
