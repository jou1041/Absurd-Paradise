-- 荒謬樂園 資料庫更新（第五批）：荒謬人生法庭（沒有明天事務所）
-- 判決只有完成同一案件的陪審員看得到；是否顯示名字由每位玩家自己決定。
-- 需先執行過前四批更新。可重複執行，不會刪除既有資料。

create table if not exists public.court_verdicts (
  park_id uuid not null references public.parks(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  case_id text not null check (case_id ~ '^[a-z0-9]{2,10}$'),
  card text check (card is null or card in ('objP','objD','inv0','inv1')),
  initial text not null check (initial in ('guilty','innocent','more','dismiss')),
  final text not null check (final in ('guilty','innocent','more','dismiss')),
  public boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (park_id, user_id, case_id)
);
create table if not exists public.court_predictions (
  park_id uuid not null references public.parks(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  case_id text not null check (case_id ~ '^[a-z0-9]{2,10}$'),
  target uuid not null references public.profiles(id) on delete cascade,
  predicted text not null check (predicted in ('guilty','innocent','more','dismiss')),
  created_at timestamptz not null default now(),
  primary key (park_id, user_id, case_id, target),
  check (target <> user_id)
);
create table if not exists public.court_laws (
  park_id uuid not null references public.parks(id) on delete cascade,
  user_id uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  case_id text not null check (case_id ~ '^[a-z0-9]{2,10}$'),
  law text not null check (law ~ '^[a-z]{1,10}$'),
  custom text check (custom is null or char_length(custom) between 1 and 80),
  created_at timestamptz not null default now(),
  primary key (park_id, user_id, case_id),
  check ((law = 'custom') = (custom is not null))
);
alter table public.court_verdicts enable row level security;
alter table public.court_predictions enable row level security;
alter table public.court_laws enable row level security;
drop policy if exists cv_all on public.court_verdicts;
drop policy if exists cp_all on public.court_predictions;
drop policy if exists cl_all on public.court_laws;
-- 三張表都只能直接讀寫自己的資料；別人的資料一律經由下面的函式、依規則提供
create policy cv_all on public.court_verdicts for all using (user_id = auth.uid()) with check (user_id = auth.uid() and ap_is_member(park_id));
create policy cp_all on public.court_predictions for all using (user_id = auth.uid()) with check (
  user_id = auth.uid() and ap_is_member(park_id)
  and exists(select 1 from members m where m.park_id = court_predictions.park_id and m.user_id = target));
create policy cl_all on public.court_laws for all using (user_id = auth.uid()) with check (user_id = auth.uid() and ap_is_member(park_id));

-- 各案件有幾位陪審員判決過、我是否判決過
create or replace function public.court_counts(p uuid)
returns table (case_id text, jurors int, mine boolean)
language sql stable security definer set search_path = public as $$
  select v.case_id, count(*)::int, bool_or(v.user_id = auth.uid())
  from court_verdicts v where v.park_id = p and ap_is_member(p) group by v.case_id
$$;
-- 陪審團結果：自己完成這個案件後才看得到；未公開者不顯示名字
create or replace function public.court_jury(p uuid, c text)
returns table (name text, is_me boolean, initial text, final text, card text, public boolean)
language sql stable security definer set search_path = public as $$
  select case when v.public or v.user_id = auth.uid() then pr.name end, v.user_id = auth.uid(), v.initial, v.final, v.card, v.public
  from court_verdicts v join profiles pr on pr.id = v.user_id
  where v.park_id = p and v.case_id = c and ap_is_member(p)
    and exists(select 1 from court_verdicts me where me.park_id = p and me.case_id = c and me.user_id = auth.uid())
  order by v.updated_at
$$;
-- 我的預測：對方完成且選擇公開時才揭曉
create or replace function public.court_preds(p uuid, c text)
returns table (target_name text, predicted text, actual text, status text)
language sql stable security definer set search_path = public as $$
  select pr.name, cp.predicted,
    case when v.public then v.final end,
    case when v.user_id is null then 'waiting' when not v.public then 'hidden' else 'shown' end
  from court_predictions cp join profiles pr on pr.id = cp.target
  left join court_verdicts v on v.park_id = cp.park_id and v.case_id = cp.case_id and v.user_id = cp.target
  where cp.park_id = p and cp.case_id = c and cp.user_id = auth.uid() and ap_is_member(p)
$$;
-- 別人猜我會怎麼判（我完成案件後才看得到）
create or replace function public.court_about_me(p uuid, c text)
returns table (predictor_name text, predicted text)
language sql stable security definer set search_path = public as $$
  select pr.name, cp.predicted from court_predictions cp join profiles pr on pr.id = cp.user_id
  where cp.park_id = p and cp.case_id = c and cp.target = auth.uid() and ap_is_member(p)
    and exists(select 1 from court_verdicts me where me.park_id = p and me.case_id = c and me.user_id = auth.uid())
$$;
-- 樂園憲法：每個案件各條文的票數（不透露誰投了什麼）
create or replace function public.court_constitution(p uuid)
returns table (case_id text, law text, custom text, votes int)
language sql stable security definer set search_path = public as $$
  select l.case_id, l.law, l.custom, count(*)::int from court_laws l
  where l.park_id = p and ap_is_member(p) group by l.case_id, l.law, l.custom
$$;
grant execute on function public.court_counts(uuid), public.court_jury(uuid, text), public.court_preds(uuid, text),
  public.court_about_me(uuid, text), public.court_constitution(uuid) to authenticated;
