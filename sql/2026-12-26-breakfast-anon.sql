-- 早餐桌邊：補匿名漏洞
-- 同一天每位居民的早餐都不同，所以留言帶著早餐編號，等於告訴別人是誰寫的。
-- bc_list 不再回傳早餐編號；時間只回傳到台北的哪一天，避免拿「剛剛誰來過」對時間猜人。
-- 只換掉讀取用的函式，不動任何留言；舊留言也一起適用。可重複執行。新舊版網頁都能用。

begin;
drop function if exists public.bc_list(uuid);
create function public.bc_list(p uuid)
returns table (id uuid, body text, created_at timestamptz, mine boolean, can_remove boolean)
language sql stable security definer set search_path = public as $$
  select c.id, c.body, date_trunc('day', c.created_at, 'Asia/Taipei'), c.author = auth.uid(),
         c.author = auth.uid() or exists(select 1 from parks k where k.id = p and k.owner = auth.uid())
  from bf_comments c
  where c.park_id = p and ap_is_member(p)
  order by c.created_at desc
  limit 150
$$;
grant execute on function public.bc_list(uuid) to authenticated;
commit;

notify pgrst, 'reload schema';
