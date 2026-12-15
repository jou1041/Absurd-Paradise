-- 五子棋「我的戰績」：記錄每一局對石先生的結果（贏、輸、平手），只有自己看得到。
-- 對朋友的戰績直接從 gomoku_games 計算，不需要新表。
-- 只新增資料表與函式，不改動既有資料。可重複執行。

create table if not exists public.gomoku_npc_results (
  park_id uuid not null references public.parks(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  gid text not null check (length(gid) between 6 and 40),
  level smallint not null check (level between 1 and 3),
  result text not null check (result in ('win','lose','draw')),
  n smallint not null check (n between 0 and 225),
  at timestamptz not null default now(),
  primary key (user_id, gid)
);
alter table public.gomoku_npc_results enable row level security;
drop policy if exists gnr_select on public.gomoku_npc_results;
create policy gnr_select on public.gomoku_npc_results for select to authenticated using (user_id = auth.uid());
grant select on public.gomoku_npc_results to authenticated;

-- 記一局：同一局（gid）只會記一次
drop function if exists public.gm_npc_result(uuid, text, int, text, int);
create or replace function public.gm_npc_result(p uuid, g text, lvl int, res text, nm int) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not ap_is_member(p) then raise exception 'NOT_MEMBER'; end if;
  insert into gomoku_npc_results(park_id, user_id, gid, level, result, n)
  values (p, auth.uid(), g, lvl, res, nm)
  on conflict (user_id, gid) do nothing;
end
$$;
grant execute on function public.gm_npc_result(uuid, text, int, text, int) to authenticated;
