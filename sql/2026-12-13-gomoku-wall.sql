-- 石先生的五子棋：棋盤牆（棋王擂台、手下敗將簿、對戰紀錄）
-- 只新增資料表與函式，不改動既有對局資料。可重複執行。

-- 打贏石先生的紀錄：每人每個難度一筆，保留第一次獲勝時間與最少手數
create table if not exists public.gomoku_npc_wins (
  park_id uuid not null references public.parks(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  level smallint not null check (level between 1 and 3),
  moves smallint[] not null,
  n smallint not null,
  won_at timestamptz not null default now(),
  best_at timestamptz not null default now(),
  primary key (park_id, user_id, level)
);
alter table public.gomoku_npc_wins enable row level security;
drop policy if exists gnw_select on public.gomoku_npc_wins;
create policy gnw_select on public.gomoku_npc_wins for select to authenticated using (ap_is_member(park_id));
grant select on public.gomoku_npc_wins to authenticated;

-- 不想上牆的人
create table if not exists public.gomoku_prefs (
  park_id uuid not null references public.parks(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  hidden boolean not null default false,
  primary key (park_id, user_id)
);
alter table public.gomoku_prefs enable row level security;
drop policy if exists gp_select on public.gomoku_prefs;
create policy gp_select on public.gomoku_prefs for select to authenticated using (ap_is_member(park_id));
grant select on public.gomoku_prefs to authenticated;

-- 記錄一場對石先生的勝利：伺服器檢查棋譜確實由玩家連成五子
-- 難度 1、2：玩家下黑子（單數手）；難度 3：石先生先下，玩家下白子（雙數手）
create or replace function public.gm_npc_win(p uuid, lvl int, mv smallint[]) returns void
language plpgsql security definer set search_path = public as $$
declare n int; b int[]; i int; me int; cell int; d int; dx int; dy int; x int; y int; cnt int; k int; ok boolean := false;
begin
  if not ap_is_member(p) then raise exception 'NOT_MEMBER'; end if;
  if lvl not between 1 and 3 then raise exception 'BAD_LEVEL'; end if;
  n := coalesce(array_length(mv, 1), 0);
  if n < 9 or n > 225 then raise exception 'BAD_MOVES'; end if;
  if (select count(distinct c) from unnest(mv) c) <> n or exists(select 1 from unnest(mv) c where c < 0 or c > 224) then raise exception 'BAD_MOVES'; end if;
  me := case when lvl = 3 then 2 else 1 end;
  if (case when n % 2 = 1 then 1 else 2 end) <> me then raise exception 'NOT_PLAYER_WIN'; end if;
  b := array_fill(0, array[225]);
  for i in 1..n loop b[mv[i] + 1] := case when i % 2 = 1 then 1 else 2 end; end loop;
  cell := mv[n];
  foreach d in array array[1, 2, 3, 4] loop
    dx := case d when 2 then 0 else 1 end;
    dy := case d when 1 then 0 when 4 then -1 else 1 end;
    cnt := 1;
    foreach k in array array[1, -1] loop
      x := cell % 15 + dx * k; y := cell / 15 + dy * k;
      while x between 0 and 14 and y between 0 and 14 and b[y * 15 + x + 1] = me loop
        cnt := cnt + 1; x := x + dx * k; y := y + dy * k;
      end loop;
    end loop;
    if cnt >= 5 then ok := true; end if;
  end loop;
  if not ok then raise exception 'NOT_PLAYER_WIN'; end if;
  -- 只看玩家落子數，跟先後手無關
  insert into gomoku_npc_wins(park_id, user_id, level, moves, n)
  values (p, auth.uid(), lvl, mv, (n + 1) / 2)
  on conflict (park_id, user_id, level) do update
    set moves = excluded.moves, n = excluded.n, best_at = now()
    where excluded.n < gomoku_npc_wins.n;
end $$;

-- 上牆或不上牆
create or replace function public.gm_hide(p uuid, h boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not ap_is_member(p) then raise exception 'NOT_MEMBER'; end if;
  insert into gomoku_prefs(park_id, user_id, hidden) values (p, auth.uid(), h)
  on conflict (park_id, user_id) do update set hidden = excluded.hidden;
end $$;

-- 棋盤牆資料：全樂園已結束的朋友對局（不含棋譜）、打贏石先生的紀錄、不上牆名單
create or replace function public.gm_wall(p uuid) returns json
language plpgsql security definer stable set search_path = public as $$
begin
  if not ap_is_member(p) then raise exception 'NOT_MEMBER'; end if;
  return json_build_object(
    'games', coalesce((select json_agg(json_build_object('black', black, 'white', white, 'winner', winner, 'status', status, 'at', updated_at) order by updated_at)
               from gomoku_games where park_id = p and status in ('done', 'resign', 'draw')), '[]'::json),
    'npc', coalesce((select json_agg(json_build_object('user_id', user_id, 'level', level, 'n', n, 'won_at', won_at) order by won_at)
               from gomoku_npc_wins where park_id = p), '[]'::json),
    'hidden', coalesce((select json_agg(user_id) from gomoku_prefs where park_id = p and hidden), '[]'::json)
  );
end $$;

revoke all on function public.gm_npc_win(uuid, int, smallint[]), public.gm_hide(uuid, boolean), public.gm_wall(uuid) from public;
grant execute on function public.gm_npc_win(uuid, int, smallint[]), public.gm_hide(uuid, boolean), public.gm_wall(uuid) to authenticated;
