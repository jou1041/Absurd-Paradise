-- 今晚話題回覆上限 150 → 1000 字
alter table public.nt_answers drop constraint if exists nt_answers_body_check;
alter table public.nt_answers add constraint nt_answers_body_check check (char_length(btrim(body)) between 1 and 1000);

create or replace function public.nt_answer(t uuid, txt text) returns void
language plpgsql security definer set search_path = public as $$
declare pk uuid;
begin
  select park_id into pk from nt_topics where id = t and starts_at <= now();
  if pk is null or not ap_is_member(pk) then raise exception 'NOT_ALLOWED'; end if;
  if char_length(btrim(coalesce(txt,''))) not between 1 and 1000 then raise exception 'BAD_LENGTH'; end if;
  insert into nt_answers(topic_id, author, body) values (t, auth.uid(), btrim(txt))
  on conflict (topic_id, author) do update set body = excluded.body, updated_at = now();
end
$$;

select pg_get_constraintdef(oid) as body_check from pg_constraint where conname = 'nt_answers_body_check';
