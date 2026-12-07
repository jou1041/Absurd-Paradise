-- 人生轉蛋機：小昀放的範本扭蛋（標示「小昀放的」）
alter table public.fragments add column if not exists official boolean not null default false;
drop policy if exists fr_insert on public.fragments;
create policy fr_insert on public.fragments for insert with check (author = auth.uid() and ap_is_member(park_id) and (official = false or ap_is_admin()));
create or replace function public.fr_official(p uuid) returns setof uuid
language sql stable security definer set search_path = public as $$
  select id from fragments where park_id = p and official and ap_is_member(p)
$$;
grant execute on function public.fr_official(uuid) to authenticated;
