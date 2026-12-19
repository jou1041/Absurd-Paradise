-- 宵夜店「今晚話題」：園長每週出一題（發生了什麼／我卡住的地方／你呢？），居民匿名寫下想法，寫完才看得到別人的。
-- 題目：樂園成員都能讀；只有樂園主人能新增、修改、刪除。
-- 回答：一律透過函式讀寫，回傳不含作者；每人每題一則，可修改、可收回。
-- 只新增資料表與函式。可重複執行。

create table if not exists public.nt_topics (
  id uuid primary key default gen_random_uuid(),
  park_id uuid not null references public.parks(id) on delete cascade,
  story text not null default '' check (char_length(story) <= 600),
  stuck text not null default '' check (char_length(stuck) <= 600),
  question text not null check (char_length(btrim(question)) between 1 and 120),
  credit text not null default '' check (char_length(credit) <= 40),
  starts_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);
create index if not exists nt_topics_park_idx on public.nt_topics(park_id, starts_at desc);
alter table public.nt_topics enable row level security;
drop policy if exists ntt_select on public.nt_topics;
create policy ntt_select on public.nt_topics for select to authenticated using (ap_is_member(park_id));
drop policy if exists ntt_owner on public.nt_topics;
create policy ntt_owner on public.nt_topics for all to authenticated
  using (exists(select 1 from parks k where k.id = park_id and k.owner = auth.uid()))
  with check (exists(select 1 from parks k where k.id = park_id and k.owner = auth.uid()));
grant select, insert, update, delete on public.nt_topics to authenticated;

create table if not exists public.nt_answers (
  id uuid primary key default gen_random_uuid(),
  topic_id uuid not null references public.nt_topics(id) on delete cascade,
  author uuid not null default auth.uid() references public.profiles(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 150),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (topic_id, author)
);
alter table public.nt_answers enable row level security;
revoke all on public.nt_answers from anon, authenticated;

-- 題目清單（已經開始的），附上回答人數與「我寫了沒」
create or replace function public.nt_topics_list(p uuid)
returns table (id uuid, story text, stuck text, question text, credit text, starts_at timestamptz, n int, mine text)
language sql stable security definer set search_path = public as $$
  select t.id, t.story, t.stuck, t.question, t.credit, t.starts_at,
         (select count(*)::int from nt_answers a where a.topic_id = t.id),
         (select a.body from nt_answers a where a.topic_id = t.id and a.author = auth.uid())
  from nt_topics t
  where t.park_id = p and ap_is_member(p) and t.starts_at <= now()
  order by t.starts_at desc
  limit 60
$$;

-- 某一題的回答：自己寫過才看得到
create or replace function public.nt_answers_list(t uuid)
returns table (id uuid, body text, mine boolean)
language sql stable security definer set search_path = public as $$
  select a.id, a.body, a.author = auth.uid()
  from nt_answers a join nt_topics k on k.id = a.topic_id
  where a.topic_id = t and ap_is_member(k.park_id)
    and exists(select 1 from nt_answers m where m.topic_id = t and m.author = auth.uid())
  order by a.created_at desc
$$;

create or replace function public.nt_answer(t uuid, txt text) returns void
language plpgsql security definer set search_path = public as $$
declare pk uuid;
begin
  select park_id into pk from nt_topics where id = t and starts_at <= now();
  if pk is null or not ap_is_member(pk) then raise exception 'NOT_ALLOWED'; end if;
  if char_length(btrim(coalesce(txt,''))) not between 1 and 150 then raise exception 'BAD_LENGTH'; end if;
  insert into nt_answers(topic_id, author, body) values (t, auth.uid(), btrim(txt))
  on conflict (topic_id, author) do update set body = excluded.body, updated_at = now();
end
$$;

create or replace function public.nt_unanswer(t uuid) returns void
language sql security definer set search_path = public as $$
  delete from nt_answers where topic_id = t and author = auth.uid()
$$;

grant execute on function public.nt_topics_list(uuid) to authenticated;
grant execute on function public.nt_answers_list(uuid) to authenticated;
grant execute on function public.nt_answer(uuid, text) to authenticated;
grant execute on function public.nt_unanswer(uuid) to authenticated;
