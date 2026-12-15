-- 早餐店「充電布告欄」：匿名貼一句「做什麼的時候會充到電」
-- 匿名：其他居民讀不到作者（只能透過 ch_list 讀，回傳內容不含作者）；自己的可以收回，樂園主人可以移除。
-- 只新增資料表與函式。可重複執行。

create table if not exists public.charge_notes (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  author uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 40),
  created_at timestamptz not null default now()
);
create index if not exists charge_notes_park_idx on public.charge_notes(park_id, created_at desc);
alter table public.charge_notes enable row level security;
-- 不開放直接讀寫：一律透過下面的函式，避免作者被看到
revoke all on public.charge_notes from anon, authenticated;

create or replace function public.ch_list(p uuid)
returns table (id uuid, body text, created_at timestamptz, mine boolean, can_remove boolean)
language sql stable security definer set search_path = public as $$
  select c.id, c.body, c.created_at, c.author = auth.uid(),
         c.author = auth.uid() or exists(select 1 from parks k where k.id = p and k.owner = auth.uid())
  from charge_notes c
  where c.park_id = p and ap_is_member(p)
  order by c.created_at desc
  limit 120
$$;

create or replace function public.ch_post(p uuid, txt text) returns uuid
language plpgsql security definer set search_path = public as $$
declare nid uuid;
begin
  if not ap_is_member(p) then raise exception 'NOT_MEMBER'; end if;
  if char_length(btrim(coalesce(txt,''))) not between 1 and 40 then raise exception 'BAD_LENGTH'; end if;
  if (select count(*) from charge_notes where author = auth.uid() and created_at > now() - interval '1 minute') >= 3 then raise exception 'TOO_FAST'; end if;
  insert into charge_notes(park_id, author, body) values (p, auth.uid(), btrim(txt)) returning id into nid;
  return nid;
end
$$;

create or replace function public.ch_remove(nid uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from charge_notes c
  where c.id = nid
    and (c.author = auth.uid() or exists(select 1 from parks k where k.id = c.park_id and k.owner = auth.uid()));
end
$$;

grant execute on function public.ch_list(uuid) to authenticated;
grant execute on function public.ch_post(uuid, text) to authenticated;
grant execute on function public.ch_remove(uuid) to authenticated;
