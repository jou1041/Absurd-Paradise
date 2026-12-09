-- 人生轉蛋機：蛋落地了
-- 放蛋的人看得到「誰抽到了我的蛋」；抽蛋的人依然不知道蛋是誰放的。
-- 只公開這個功能上線之後的抽取（抽蛋畫面會先告知）；之前的抽取只算人數、不顯示名字。
-- 可重複執行。
drop function if exists public.fr_landed(uuid);
alter table public.fragment_draws add column if not exists named boolean not null default false;
alter table public.fragment_draws alter column named set default true;

create or replace function public.fr_landed(p uuid)
returns table (fragment_id uuid, title text, user_id uuid, name text, drawn_at timestamptz)
language sql stable security definer set search_path = public as $$
  select d.fragment_id, f.title,
         case when d.named then d.user_id end,
         case when d.named then pr.name end,
         d.drawn_at
  from fragment_draws d
  join fragments f on f.id = d.fragment_id
  left join profiles pr on pr.id = d.user_id
  where f.park_id = p and f.author = auth.uid()
  order by d.drawn_at desc
  limit 500
$$;
revoke all on function public.fr_landed(uuid) from public;
grant execute on function public.fr_landed(uuid) to authenticated;
