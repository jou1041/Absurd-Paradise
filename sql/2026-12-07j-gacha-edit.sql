-- 人生轉蛋機：可以編輯自己放的扭蛋
-- 只能改內容（名稱、補充、理由、感覺、連結、保密方式、類別）；樂園、作者、建立時間、今日一題的日期都鎖住。
-- 可重複執行。
drop policy if exists fr_update on public.fragments;
create policy fr_update on public.fragments for update
  using (author = auth.uid()) with check (author = auth.uid());

create or replace function public.fr_lock_cols() returns trigger
language plpgsql set search_path = public as $$
begin
  new.id := old.id;
  new.park_id := old.park_id;
  new.author := old.author;
  new.created_at := old.created_at;
  new.qday := old.qday;
  if not public.ap_is_admin() then new.official := old.official; end if;
  return new;
end $$;
drop trigger if exists fr_lock on public.fragments;
create trigger fr_lock before update on public.fragments
  for each row execute function public.fr_lock_cols();

grant update on public.fragments to authenticated;
