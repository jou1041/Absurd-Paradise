-- 荒謬樂園 資料庫更新（第十三批）：賽車分段紀錄、法庭居民提案
-- 需先執行過前十二批更新。可重複執行，不會刪除既有資料。

-- 賽車：每段時間與每段最佳
alter table public.race_runs add column if not exists splits jsonb not null default '[]'::jsonb;
alter table public.race_runs add column if not exists sector_best jsonb not null default '[]'::jsonb;

-- 法庭：居民提出的案件
create table if not exists public.court_user_cases (
  id text primary key default ('u' || substr(md5(random()::text || clock_timestamp()::text), 1, 8)) check (id ~ '^u[a-z0-9]{8}$'),
  park_id uuid not null references public.parks(id) on delete cascade,
  author uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  title text not null check (char_length(btrim(title)) between 1 and 30),
  def text not null check (char_length(btrim(def)) between 1 and 300),
  p text check (p is null or char_length(btrim(p)) between 1 and 200),
  d text check (d is null or char_length(btrim(d)) between 1 and 200),
  ev text check (ev is null or char_length(btrim(ev)) between 1 and 200),
  anon boolean not null default false,
  created_at timestamptz not null default now()
);
alter table public.court_user_cases enable row level security;
drop policy if exists cu_own on public.court_user_cases;
drop policy if exists cu_insert on public.court_user_cases;
drop policy if exists cu_delete on public.court_user_cases;
create policy cu_own on public.court_user_cases for select using (author = auth.uid());
create policy cu_insert on public.court_user_cases for insert with check (author = auth.uid() and ap_is_member(park_id));
create policy cu_delete on public.court_user_cases for delete using (author = auth.uid());

-- 列出樂園裡的居民提案；匿名提案不顯示作者
create or replace function public.court_user_list(pk uuid)
returns table (id text, title text, def text, p_arg text, d_arg text, ev text, anon boolean, author_name text, is_mine boolean, created_at timestamptz)
language sql stable security definer set search_path = public as $$
  select c.id, c.title, c.def, c.p, c.d, c.ev, c.anon,
    case when c.anon then null else pr.name end,
    c.author = auth.uid(), c.created_at
  from court_user_cases c join profiles pr on pr.id = c.author
  where c.park_id = pk and ap_is_member(pk)
  order by c.created_at desc
$$;
grant execute on function public.court_user_list(uuid) to authenticated;
