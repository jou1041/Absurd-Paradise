-- 人生轉蛋機：所有情緒都可以放進來
do $$ declare c record; begin
  for c in select conname from pg_constraint where conrelid = 'public.fragments'::regclass and contype = 'c' and pg_get_constraintdef(oid) like '%tags%' loop
    execute format('alter table public.fragments drop constraint %I', c.conname);
  end loop;
  for c in select conname from pg_constraint where conrelid = 'public.fragment_replies'::regclass and contype = 'c' and (pg_get_constraintdef(oid) like '%taste%' or pg_get_constraintdef(oid) like '%understand%') loop
    execute format('alter table public.fragment_replies drop constraint %I', c.conname);
  end loop;
end $$;
alter table public.fragments add constraint fragments_tags_check check (cardinality(tags) <= 8 and tags <@ array['快樂','難過','平靜','生氣','自由','孤單','被理解','心疼','懷念','釋懷','震撼','莫名其妙','重新思考人生','說不出來']);
alter table public.fragment_replies add constraint fragment_replies_quick_check check (quick is null or quick in ('taste','same','curious','weird','get','hug','thanks','metoo'));
alter table public.fragment_replies add constraint fragment_replies_feeling_check check (feeling is null or feeling in ('love','understand','fun','changed','different','again','hold'));
