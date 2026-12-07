-- 樂園設定：預設內容（白日夢原廠庫存、小昀放的範本扭蛋）可以打開或關掉
alter table public.parks add column if not exists opt_dd_stock boolean not null default true;
alter table public.parks add column if not exists opt_fr_official boolean not null default true;

create or replace function public.park_set_opt(p uuid, k text, v boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists(select 1 from parks where id = p and owner = auth.uid()) then raise exception '只有建立者可以修改樂園設定'; end if;
  if k = 'dd_stock' then update parks set opt_dd_stock = v where id = p;
  elsif k = 'fr_official' then update parks set opt_fr_official = v where id = p;
  else raise exception 'unknown option'; end if;
end $$;
grant execute on function public.park_set_opt(uuid, text, boolean) to authenticated;

create or replace function public.fr_official_on(p uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((select opt_fr_official from parks where id = p), true)
$$;

create or replace function public.fr_status(p uuid)
returns table (draws_left int, unseen int, mine int)
language sql stable security definer set search_path = public as $$
  select case when ap_is_member(p) then fr_allowance(p) else 0 end,
    (select count(*)::int from fragments f where f.park_id = p and ap_is_member(p) and f.author <> auth.uid()
       and (not f.official or fr_official_on(p))
       and not exists(select 1 from fragment_draws d where d.fragment_id = f.id and d.user_id = auth.uid())),
    (select count(*)::int from fragments where park_id = p and author = auth.uid())
$$;

create or replace function public.fr_draw(p uuid)
returns table (id uuid, category text, title text, extra text, reason text, tags text[], link text, revealable boolean,
  drawn_at timestamptz, collected boolean, want boolean, quick text, echoed boolean,
  reveal_status text, guess_name text, author_name text, guessed_right boolean)
language plpgsql volatile security definer set search_path = public as $$
declare fid uuid;
begin
  if not ap_is_member(p) then raise exception 'NOT_MEMBER'; end if;
  if fr_allowance(p) <= 0 then raise exception 'DAILY_LIMIT'; end if;
  select f.id into fid from fragments f
  where f.park_id = p and f.author <> auth.uid()
    and (not f.official or fr_official_on(p))
    and not exists(select 1 from fragment_draws d where d.fragment_id = f.id and d.user_id = auth.uid())
  order by (select count(*) from fragment_draws d2 join fragments f2 on f2.id = d2.fragment_id
            where d2.user_id = auth.uid() and f2.author = f.author), random()
  limit 1;
  if fid is null then return; end if;
  insert into fragment_draws(fragment_id, user_id) values (fid, auth.uid());
  return query select * from fr_draws(p, fid);
end
$$;
