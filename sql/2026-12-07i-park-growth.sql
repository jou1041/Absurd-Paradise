-- 一起打造樂園：每一次分享都會在地圖上長出東西（每人每天最多 3 個，每種的第一次是特別款）
create or replace function public.park_growth(p uuid)
returns table (kind text, user_id uuid, name text, at timestamptz, first boolean)
language sql stable security definer set search_path = public as $$
  with src as (
    select case when f.qday is not null then 'flower' else 'tree' end as kind, f.author as uid, f.created_at as at from fragments f where f.park_id = p
    union all select 'cloud', d.author, d.created_at from daydreams d where d.park_id = p
    union all select 'lamp', t.from_user, t.created_at from takeouts t where t.park_id = p
    union all select 'lantern', g.from_user, g.created_at from night_gifts g where g.park_id = p
    union all select 'balloon', pl.user_id, pl.updated_at from dd_plans pl where pl.park_id = p and pl.status = 'done'
  ), ranked as (
    select s.*, row_number() over (partition by s.uid, (s.at at time zone 'Asia/Taipei')::date order by s.at) as dn,
      row_number() over (partition by s.uid, s.kind order by s.at) as kn
    from src s
  )
  select r.kind, r.uid, pr.name, r.at, r.kn = 1
  from ranked r join profiles pr on pr.id = r.uid
  where ap_is_member(p) and (r.dn <= 3 or r.kn = 1)
  order by r.at
$$;
grant execute on function public.park_growth(uuid) to authenticated;
