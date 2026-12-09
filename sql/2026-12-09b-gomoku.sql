-- 石先生的五子棋館：跟樂園裡的朋友輪流下五子棋（不用同時在線）
-- 落子、勝負都在伺服器判定。可重複執行。
create table if not exists public.gomoku_games (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  black uuid not null references public.profiles(id) on delete cascade,
  white uuid not null references public.profiles(id) on delete cascade,
  moves smallint[] not null default '{}',
  status text not null default 'play' check (status in ('play','done','resign','draw')),
  winner uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists gomoku_games_park on public.gomoku_games(park_id, updated_at desc);
alter table public.gomoku_games enable row level security;
drop policy if exists gm_select on public.gomoku_games;
create policy gm_select on public.gomoku_games for select to authenticated using (auth.uid() in (black, white));
grant select on public.gomoku_games to authenticated;

-- 開一局：邀請的人下黑子（先手）
create or replace function public.gm_new(p uuid, opp uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare gid uuid;
begin
  if not ap_is_member(p) then raise exception 'NOT_MEMBER'; end if;
  if opp = auth.uid() or not exists(select 1 from members where park_id = p and user_id = opp) then raise exception 'BAD_OPPONENT'; end if;
  if (select count(*) from gomoku_games where park_id = p and status = 'play' and auth.uid() in (black, white)) >= 10 then raise exception 'TOO_MANY'; end if;
  insert into gomoku_games(park_id, black, white) values (p, auth.uid(), opp) returning id into gid;
  return gid;
end $$;

-- 落子：檢查輪到誰、位置是否空著，並判斷五連
create or replace function public.gm_move(g uuid, cell int) returns public.gomoku_games
language plpgsql security definer set search_path = public as $$
declare r gomoku_games; n int; me int; b int[]; i int; d int; dx int; dy int; x int; y int; cnt int; k int;
begin
  select * into r from gomoku_games where id = g for update;
  if r.id is null or auth.uid() not in (r.black, r.white) then raise exception 'NOT_PLAYER'; end if;
  if r.status <> 'play' then raise exception 'GAME_OVER'; end if;
  n := coalesce(array_length(r.moves, 1), 0);
  if (n % 2 = 0 and auth.uid() <> r.black) or (n % 2 = 1 and auth.uid() <> r.white) then raise exception 'NOT_YOUR_TURN'; end if;
  if cell < 0 or cell > 224 or cell = any(r.moves) then raise exception 'BAD_CELL'; end if;
  b := array_fill(0, array[225]);
  for i in 1..n loop b[r.moves[i] + 1] := case when i % 2 = 1 then 1 else 2 end; end loop;
  me := case when n % 2 = 0 then 1 else 2 end;
  b[cell + 1] := me;
  r.moves := r.moves || cell::smallint;
  foreach d in array array[1, 2, 3, 4] loop
    dx := case d when 1 then 1 when 2 then 0 when 3 then 1 else 1 end;
    dy := case d when 1 then 0 when 2 then 1 when 3 then 1 else -1 end;
    cnt := 1;
    foreach k in array array[1, -1] loop
      x := cell % 15 + dx * k; y := cell / 15 + dy * k;
      while x between 0 and 14 and y between 0 and 14 and b[y * 15 + x + 1] = me loop
        cnt := cnt + 1; x := x + dx * k; y := y + dy * k;
      end loop;
    end loop;
    if cnt >= 5 then r.status := 'done'; r.winner := auth.uid(); end if;
  end loop;
  if r.status = 'play' and n + 1 >= 225 then r.status := 'draw'; end if;
  update gomoku_games set moves = r.moves, status = r.status, winner = r.winner, updated_at = now() where id = g;
  return r;
end $$;

create or replace function public.gm_resign(g uuid) returns void
language plpgsql security definer set search_path = public as $$
declare r gomoku_games;
begin
  select * into r from gomoku_games where id = g for update;
  if r.id is null or auth.uid() not in (r.black, r.white) then raise exception 'NOT_PLAYER'; end if;
  if r.status <> 'play' then return; end if;
  update gomoku_games set status = 'resign', winner = case when auth.uid() = r.black then r.white else r.black end, updated_at = now() where id = g;
end $$;

revoke all on function public.gm_new(uuid, uuid), public.gm_move(uuid, int), public.gm_resign(uuid) from public;
grant execute on function public.gm_new(uuid, uuid), public.gm_move(uuid, int), public.gm_resign(uuid) to authenticated;
