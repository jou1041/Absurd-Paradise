-- 早餐店「早餐桌邊」：吃完自己的早餐，匿名留一句話；每則留言標記是哪一份早餐（bf = 特餐編號，從 0 開始）
-- 匿名：只能透過 bc_list 讀，回傳不含作者；自己的可以收回，樂園主人可以移除。
-- 只新增資料表與函式。可重複執行。

create table if not exists public.bf_comments (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  author uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  bf smallint not null check (bf between 0 and 999),
  body text not null check (char_length(btrim(body)) between 1 and 80),
  created_at timestamptz not null default now()
);
create index if not exists bf_comments_park_idx on public.bf_comments(park_id, created_at desc);
alter table public.bf_comments enable row level security;
revoke all on public.bf_comments from anon, authenticated;

create or replace function public.bc_list(p uuid)
returns table (id uuid, bf smallint, body text, created_at timestamptz, mine boolean, can_remove boolean)
language sql stable security definer set search_path = public as $$
  select c.id, c.bf, c.body, c.created_at, c.author = auth.uid(),
         c.author = auth.uid() or exists(select 1 from parks k where k.id = p and k.owner = auth.uid())
  from bf_comments c
  where c.park_id = p and ap_is_member(p)
  order by c.created_at desc
  limit 150
$$;

create or replace function public.bc_post(p uuid, b int, txt text) returns uuid
language plpgsql security definer set search_path = public as $$
declare nid uuid;
begin
  if not ap_is_member(p) then raise exception 'NOT_MEMBER'; end if;
  if b not between 0 and 999 then raise exception 'BAD_BF'; end if;
  if char_length(btrim(coalesce(txt,''))) not between 1 and 80 then raise exception 'BAD_LENGTH'; end if;
  if (select count(*) from bf_comments where author = auth.uid() and created_at > now() - interval '1 minute') >= 3 then raise exception 'TOO_FAST'; end if;
  insert into bf_comments(park_id, author, bf, body) values (p, auth.uid(), b, btrim(txt)) returning id into nid;
  return nid;
end
$$;

create or replace function public.bc_remove(nid uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from bf_comments c
  where c.id = nid
    and (c.author = auth.uid() or exists(select 1 from parks k where k.id = c.park_id and k.owner = auth.uid()));
end
$$;

grant execute on function public.bc_list(uuid) to authenticated;
grant execute on function public.bc_post(uuid, int, text) to authenticated;
grant execute on function public.bc_remove(uuid) to authenticated;
