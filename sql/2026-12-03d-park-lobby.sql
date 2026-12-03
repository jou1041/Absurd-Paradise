-- 荒謬樂園 資料庫更新（第十一批）：樂園大廳・短邀請碼、加入前預覽、改名、換碼、刪除與離開
-- 需先執行過前十批更新。可重複執行，不會刪除既有資料。

-- 6 碼短邀請碼（不含 0 O 1 I 這些容易看錯的字）
alter table public.parks add column if not exists code text;
create unique index if not exists parks_code_key on public.parks(code);
create or replace function public.ap_norm_code(c text) returns text language sql immutable as $$
  select upper(regexp_replace(coalesce(c,''), '[^A-Za-z0-9]', '', 'g'))
$$;
create or replace function public.park_new_code() returns text
language plpgsql volatile security definer set search_path = public as $$
declare a text := 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'; c text; i int;
begin
  loop
    c := '';
    for i in 1..6 loop c := c || substr(a, 1 + floor(random() * length(a))::int, 1); end loop;
    exit when not exists(select 1 from parks where code = c);
  end loop;
  return c;
end $$;
update public.parks set code = public.park_new_code() where code is null;

-- 樂園名稱不能是空白（既有資料不檢查）
alter table public.parks drop constraint if exists parks_name_check;
alter table public.parks add constraint parks_name_check check (char_length(btrim(name)) between 1 and 30) not valid;


-- 建立樂園：名稱必填，同時產生短碼
create or replace function public.create_park(n text) returns uuid
language plpgsql security definer set search_path = public as $$
declare p uuid;
begin
  if auth.uid() is null then raise exception 'login required'; end if;
  if char_length(btrim(coalesce(n,''))) not between 1 and 30 then raise exception '樂園名稱需要 1 到 30 個字'; end if;
  insert into parks(name, owner, code) values (btrim(n), auth.uid(), park_new_code()) returning id into p;
  insert into members(park_id, user_id) values (p, auth.uid());
  return p;
end $$;

-- 大廳：我所在的每座樂園
create or replace function public.park_cards()
returns table (id uuid, name text, is_owner boolean, code text, members int, people jsonb,
               last_name text, last_fac text, last_at timestamptz, takeouts int)
language sql stable security definer set search_path = public as $$
  select p.id, p.name, p.owner = auth.uid(), p.code,
    (select count(*)::int from members m where m.park_id = p.id),
    coalesce((select jsonb_agg(jsonb_build_object('name', x.name, 'avatar', x.avatar))
              from (select pr.name, pr.avatar from members m join profiles pr on pr.id = m.user_id
                    where m.park_id = p.id order by (m.user_id = auth.uid()) desc limit 8) x), '[]'::jsonb),
    v.name, v.fac, v.at,
    (select count(*)::int from takeouts t where t.park_id = p.id and t.to_user = auth.uid() and not t.received)
  from parks p
  join members me on me.park_id = p.id and me.user_id = auth.uid()
  left join lateral (select pr.name, vi.fac, vi.at from visits vi join profiles pr on pr.id = vi.user_id
                     where vi.park_id = p.id and vi.user_id <> auth.uid() order by vi.at desc limit 1) v on true
  order by v.at desc nulls last, p.name
$$;

-- 加入前預覽（短碼或舊的長邀請碼都可以）
create or replace function public.park_preview(c text)
returns table (id uuid, name text, members int, names text[], already boolean)
language sql stable security definer set search_path = public as $$
  select p.id, p.name,
    (select count(*)::int from members m where m.park_id = p.id),
    array(select pr.name from members m join profiles pr on pr.id = m.user_id where m.park_id = p.id limit 6),
    exists(select 1 from members m where m.park_id = p.id and m.user_id = auth.uid())
  from parks p
  where auth.uid() is not null and (p.code = ap_norm_code(c) or p.invite::text = lower(btrim(c)))
  limit 1
$$;
create or replace function public.join_by_code(c text) returns uuid
language plpgsql security definer set search_path = public as $$
declare p uuid;
begin
  if auth.uid() is null then raise exception 'login required'; end if;
  select id into p from parks where code = ap_norm_code(c) or invite::text = lower(btrim(c)) limit 1;
  if p is null then raise exception '找不到這個邀請碼'; end if;
  insert into members(park_id, user_id) values (p, auth.uid()) on conflict do nothing;
  return p;
end $$;

-- 建立者：換一組邀請碼（舊的立刻失效）、改名、刪除只剩自己的樂園
create or replace function public.park_regen_code(p uuid) returns text
language plpgsql security definer set search_path = public as $$
declare c text;
begin
  if not exists(select 1 from parks where id = p and owner = auth.uid()) then raise exception '只有建立者可以換邀請碼'; end if;
  c := park_new_code();
  update parks set code = c, invite = gen_random_uuid() where id = p;
  return c;
end $$;
create or replace function public.park_rename(p uuid, n text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists(select 1 from parks where id = p and owner = auth.uid()) then raise exception '只有建立者可以改名'; end if;
  if char_length(btrim(coalesce(n,''))) not between 1 and 30 then raise exception '樂園名稱需要 1 到 30 個字'; end if;
  update parks set name = btrim(n) where id = p;
end $$;
create or replace function public.park_delete(p uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists(select 1 from parks where id = p and owner = auth.uid()) then raise exception '只有建立者可以刪除樂園'; end if;
  if (select count(*) from members where park_id = p) > 1 then raise exception '樂園裡還有其他居民，不能刪除'; end if;
  delete from parks where id = p;
end $$;
-- 居民：離開樂園（建立者請改用刪除；有其他居民時不能離開）
create or replace function public.park_leave(p uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  if exists(select 1 from parks where id = p and owner = auth.uid()) then raise exception '你是這座樂園的建立者，不能離開'; end if;
  delete from members where park_id = p and user_id = auth.uid();
end $$;

grant execute on function public.ap_norm_code(text), public.park_cards(), public.park_preview(text), public.join_by_code(text),
  public.park_regen_code(uuid), public.park_rename(uuid, text), public.park_delete(uuid), public.park_leave(uuid), public.create_park(text) to authenticated;
revoke execute on function public.park_new_code() from public, anon, authenticated;
