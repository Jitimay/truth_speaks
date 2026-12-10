begin;
insert into auth.users (id) values
 ('73000000-0000-4000-8000-000000000001'),
 ('73000000-0000-4000-8000-000000000002');
set local role authenticated;
select set_config('request.jwt.claim.sub','73000000-0000-4000-8000-000000000001',true);
select set_config('test.debate', public.save_debate('Publication immédiate','Débat visible en ligne','Dialogue')::text,true);
select public.save_comment(current_setting('test.debate')::uuid,'Commentaire visible');
select public.create_poll('Question visible ?','Dialogue',array['Oui','Non']);
select public.save_debate('Publication modifiée','Débat visible après édition','Dialogue',false,current_setting('test.debate')::uuid);
select set_config('request.jwt.claim.sub','73000000-0000-4000-8000-000000000002',true);
do $$
begin
  if not exists (select 1 from public.debate_feed() where title='Publication modifiée') then raise exception 'Debate is not visible'; end if;
  if not exists (select 1 from public.debate_comments(current_setting('test.debate')::uuid) where body='Commentaire visible') then raise exception 'Comment is not visible'; end if;
  if not exists (select 1 from public.poll_feed() where question='Question visible ?') then raise exception 'Poll is not visible'; end if;
end $$;
rollback;
